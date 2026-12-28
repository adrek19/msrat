import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import 'group_dialogs.dart';

/// نتيجة إنشاء الجدول: رسالة النجاح + تاريخ أول رحلة (لعرضها مباشرة في الشاشة).
class AddTripResult {
  const AddTripResult({required this.message, required this.firstDate});

  final String message;
  final String firstDate;
}

/// معالج إنشاء رحلة جديدة من 5 خطوات منبثقة:
/// 1) اختيار المجموعة  2) المسار والموعد  3) السائق والحافلة
/// 4) ترتيب الطلاب  5) المراجعة والتأكيد.
Future<AddTripResult?> showAddTripWizard(BuildContext context, ManagerRepository repository) {
  return showDialog<AddTripResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AddTripWizardDialog(repository: repository),
  );
}

const List<String> _kStepTitles = [
  'اختيار المجموعة',
  'المسار والموعد',
  'السائق والحافلة',
  'ترتيب الطلاب',
  'المراجعة والتأكيد',
];

const List<String> _kStepShort = [
  'المجموعة',
  'المسار والموعد',
  'السائق والحافلة',
  'الترتيب',
  'التأكيد',
];

const int _kLastStep = 4;

/// أيام الأسبوع بترتيب الأسبوع السعودي (الأحد أولاً) مع أرقام ISO: الاثنين=1 ... الأحد=7.
const List<(int, String)> _kWeekDays = [
  (7, 'الأحد'),
  (1, 'الاثنين'),
  (2, 'الثلاثاء'),
  (3, 'الأربعاء'),
  (4, 'الخميس'),
  (5, 'الجمعة'),
  (6, 'السبت'),
];

class _AddTripWizardDialog extends StatefulWidget {
  const _AddTripWizardDialog({required this.repository});

  final ManagerRepository repository;

  @override
  State<_AddTripWizardDialog> createState() => _AddTripWizardDialogState();
}

class _AddTripWizardDialogState extends State<_AddTripWizardDialog> {
  late Future<TripOptions> _optionsFuture;
  int _step = 0;

  // ── الخطوة 1: اختيار المجموعات (واحدة أو أكثر تُضم إلى المسار نفسه) ─────────
  List<PassengerGroup> _groups = const [];

  // ── الخطوة 2: المسار والموعد ───────────────────────────────────────────────
  final TextEditingController _routeNameCtrl = TextEditingController();
  final TextEditingController _destinationCtrl = TextEditingController();
  String _direction = 'go'; // go | return
  late DateTime _startDate;
  late DateTime _endDate;
  final Set<int> _weekdays = {7, 1, 2, 3, 4}; // الأحد إلى الخميس
  TimeOfDay _time = const TimeOfDay(hour: 7, minute: 0);

  // ── الخطوة 3: السائق والحافلة ──────────────────────────────────────────────
  TripDriverOption? _driver;
  TripVehicleOption? _vehicle;

  // ── الخطوة 4: ترتيب الطلاب (يدوي بالكامل — لا ترتيب افتراضي) ─────────────────
  /// معرّفات اشتراكات الطلاب بترتيب المحطات الذي حدده المدير يدوياً.
  List<String> _memberOrder = [];

  // ── الحالة العامة ──────────────────────────────────────────────────────────
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final today = _todayDate;
    _startDate = today;
    _endDate = today.add(const Duration(days: 30));
    _optionsFuture = widget.repository.tripOptions();
  }

  @override
  void dispose() {
    _routeNameCtrl.dispose();
    _destinationCtrl.dispose();
    super.dispose();
  }

  DateTime get _todayDate => _normalizeDay(DateTime.tryParse(riyadhToday()) ?? DateTime.now());

  /// بداية التفعيل الفعلية للرحلات: اليوم إن كان تاريخ البداية المختار في الماضي،
  /// وإلا تاريخ البداية المختار. الرحلات لا تُنشأ لتواريخ قبل اليوم.
  DateTime get _effectiveStartDate {
    final today = _todayDate;
    return _startDate.isBefore(today) ? today : _startDate;
  }

  static DateTime _normalizeDay(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _fmtDate(DateTime d) =>
      '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';

  static String _fmtTime(TimeOfDay t) => '${twoDigits(t.hour)}:${twoDigits(t.minute)}';

  static String _dateLabel(DateTime d) => formatDate(_fmtDate(d));

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// الأعضاء المؤهلون (بدون تكرار) عبر كل المجموعات المختارة للاتجاه المحدد.
  /// رحلة العودة تستبعد اشتراكات «ذهاب فقط».
  Set<String> _eligibleIds(String direction) => {
        for (final g in _groups)
          for (final m in g.eligibleMembers(direction)) m.id,
      };

  int get _membersCount => _eligibleIds(_direction).length;

  bool get _isStudentsGroup => _groups.isNotEmpty && _groups.first.isStudents;

  /// الطلاب المؤهلون للاتجاه الحالي (بدون تكرار) بترتيب المجموعات ثم الأعضاء.
  List<PassengerGroupMember> get _eligibleMembersList {
    final seen = <String>{};
    final result = <PassengerGroupMember>[];
    for (final g in _groups) {
      for (final m in g.eligibleMembers(_direction)) {
        if (seen.add(m.id)) result.add(m);
      }
    }
    return result;
  }

  /// الطلاب بترتيب المدير اليدوي: المحفوظ في `_memberOrder` أولاً،
  /// ثم أي طالب مؤهل جديد يُلحق في الآخر (أبجدياً كما ترجعه الدالة).
  List<PassengerGroupMember> get _orderedMembers {
    final eligible = _eligibleMembersList;
    final byId = {for (final m in eligible) m.id: m};
    final result = <PassengerGroupMember>[];
    final used = <String>{};
    for (final id in _memberOrder) {
      final m = byId[id];
      if (m != null && used.add(id)) result.add(m);
    }
    for (final m in eligible) {
      if (used.add(m.id)) result.add(m);
    }
    return result;
  }

  /// مزامنة `_memberOrder` مع الأعضاء المؤهلين الحاليين مع الحفاظ على
  /// الترتيب اليدوي للطلاب الباقين وإلحاق الجدد في الآخر.
  void _syncMemberOrder() {
    _memberOrder = [for (final m in _orderedMembers) m.id];
  }

  /// يُستدعى من `onReorderItem` الذي يعدّل `newIndex` مسبقاً بعد إزالة العنصر.
  void _reorderMembers(int oldIndex, int newIndex) {
    final ids = [for (final m in _orderedMembers) m.id];
    if (oldIndex < 0 || oldIndex >= ids.length) return;
    final target = newIndex.clamp(0, ids.length - 1);
    if (target == oldIndex) return;
    setState(() {
      final moved = ids.removeAt(oldIndex);
      ids.insert(target, moved);
      _memberOrder = ids;
      _error = null;
    });
  }

  void _moveMember(int index, int delta) {
    final ids = [for (final m in _orderedMembers) m.id];
    final target = index + delta;
    if (index < 0 || index >= ids.length || target < 0 || target >= ids.length) return;
    setState(() {
      final moved = ids.removeAt(index);
      ids.insert(target, moved);
      _memberOrder = ids;
      _error = null;
    });
  }

  Future<void> _openMemberLocation(PassengerGroupMember member) async {
    final url = member.mapUrl;
    if (url == null) return;
    final uri = Uri.tryParse(url);
    var opened = false;
    if (uri != null) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        opened = false;
      }
    }
    if (opened || !mounted) return;
    // فشل الفتح الخارجي: ننسخ الرابط ونعلم المدير حتى لا تضيع الفائدة.
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تعذّر فتح الموقع — تم نسخ رابط الموقع للحافظة.')),
    );
  }

  /// الطلاب المستبعدون من رحلة الاتجاه المختار (بدون تكرار): «ذهاب فقط» للعودة، و«عودة فقط» للذهاب.
  List<PassengerGroupMember> get _excludedMembers {
    final seen = <String>{};
    final result = <PassengerGroupMember>[];
    for (final g in _groups) {
      for (final m in g.excludedMembers(_direction)) {
        if (seen.add(m.id)) result.add(m);
      }
    }
    return result;
  }

  int get _excludedOnReturn => _excludedMembers.length;

  /// اسم الاشتراك المستبعد من الاتجاه المختار.
  String get _excludedTypeLabel => _direction == 'return' ? 'ذهاب فقط' : 'عودة فقط';

  String get _excludedDirLabel => _direction == 'return' ? 'العودة' : 'الذهاب';

  int get _activeMembersTotal =>
      {for (final g in _groups) for (final m in g.activeMembers) m.id}.length;

  /// كل المجموعات المختارة تقبل رحلة بهذا الاتجاه (ولا توجد رحلة بنفس الاتجاه لأي منها).
  bool _groupsCanAdd(String direction) =>
      _groups.isNotEmpty &&
      _groups.every((g) => !g.directionTaken(direction)) &&
      _eligibleIds(direction).isNotEmpty;

  /// سبب تعذّر الاتجاه مع اسم أول مجموعة تمنعه (null إذا كان متاحاً).
  String? _directionBlockReason(String direction) {
    for (final g in _groups) {
      final reason = g.directionUnavailableReason(direction);
      if (reason != null) return '«${g.groupName}»: $reason';
    }
    return null;
  }

  String get _groupNamesLabel => _groups.map((g) => g.groupName).join('، ');

  Future<void> _pickGroup() async {
    final picked = await showGroupPickerDialog(
      context,
      widget.repository,
      selectedGroupIds: _groups.map((g) => g.id).toList(),
    );
    if (picked == null || !mounted) return;
    _applyGroups(picked);
  }

  void _applyGroups(List<PassengerGroup> groups) {
    setState(() {
      _groups = groups;
      _error = null;
      if (_routeNameCtrl.text.trim().isEmpty && groups.isNotEmpty) {
        _routeNameCtrl.text = groups.first.groupName;
      }
      if (!_groupsCanAdd(_direction)) {
        if (_groupsCanAdd('go')) {
          _direction = 'go';
        } else if (_groupsCanAdd('return')) {
          _direction = 'return';
        }
      }
      _syncMemberOrder();
    });
  }

  List<DateTime> _scheduleDates() {
    final result = <DateTime>[];
    // الرحلات الفعلية تبدأ من اليوم (أو من تاريخ البداية إن كان مستقبلياً) — لا تواريخ ماضية.
    final start = _normalizeDay(_effectiveStartDate);
    final end = _normalizeDay(_endDate);
    if (end.isBefore(start) || _weekdays.isEmpty) return result;
    var d = start;
    while (!d.isAfter(end)) {
      if (_weekdays.contains(d.weekday)) result.add(d);
      d = d.add(const Duration(days: 1));
    }
    return result;
  }

  String _selectedWeekdayNames() {
    final names = <String>[];
    for (final (iso, label) in _kWeekDays) {
      if (_weekdays.contains(iso)) names.add(label);
    }
    return names.join('، ');
  }

  void _reloadOptions() {
    setState(() {
      _optionsFuture = widget.repository.tripOptions();
    });
  }

  void _setStartDate(DateTime picked) {
    final today = _todayDate;
    final value = _normalizeDay(picked);
    // تاريخ البداية يُحفظ كما اختاره المدير (حتى لو كان في الماضي)؛
    // نافذة التفعيل الفعلية تبدأ من اليوم إن كان التاريخ المختار سابقاً.
    final effectiveStart = value.isBefore(today) ? today : value;
    final maxEnd = effectiveStart.add(const Duration(days: 90));
    setState(() {
      _startDate = value;
      if (_endDate.isBefore(value)) {
        var newEnd = value.add(const Duration(days: 30));
        if (newEnd.isBefore(today)) newEnd = today.add(const Duration(days: 30));
        if (newEnd.isAfter(maxEnd)) newEnd = maxEnd;
        _endDate = newEnd;
      } else if (_endDate.isAfter(maxEnd)) {
        _endDate = maxEnd;
      }
    });
  }

  Future<void> _pickStartDate() async {
    final today = _todayDate;
    // لا قيد على تاريخ البداية: يمكن اختيار أي شهر (الماضي أو المستقبل).
    final firstDate = DateTime(today.year - 5, 1, 1);
    final lastDate = DateTime(today.year + 5, 12, 31);
    var initial = _startDate;
    if (initial.isBefore(firstDate)) initial = firstDate;
    if (initial.isAfter(lastDate)) initial = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      locale: const Locale('ar'),
    );
    if (picked != null && mounted) _setStartDate(picked);
  }

  Future<void> _pickEndDate() async {
    // تاريخ النهاية لا يسبق بداية التفعيل الفعلية (اليوم أو تاريخ البداية المستقبلي)
    // وبفارق لا يتجاوز 90 يوماً.
    final effectiveStart = _effectiveStartDate;
    final first = effectiveStart;
    final last = effectiveStart.add(const Duration(days: 90));
    var initial = _endDate;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      locale: const Locale('ar'),
    );
    if (picked != null && mounted) {
      setState(() => _endDate = _normalizeDay(picked));
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (ctx, child) {
        final mq = MediaQuery.of(ctx);
        return MediaQuery(
          data: mq.copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _time = picked);
    }
  }

  bool _canProceed() {
    switch (_step) {
      case 0:
        return _groups.isNotEmpty && (_groupsCanAdd('go') || _groupsCanAdd('return'));
      case 1:
        if (_groups.isEmpty || !_groupsCanAdd(_direction)) return false;
        final routeName = _routeNameCtrl.text.trim();
        if (routeName.length < 2 || routeName.length > 100) return false;
        if (_destinationCtrl.text.trim().length > 100) return false;
        if (_weekdays.isEmpty) return false;
        if (_membersCount < 1) return false;
        final today = _todayDate;
        if (_endDate.isBefore(_startDate)) return false;
        if (_endDate.isBefore(today)) return false;
        if (_endDate.difference(_effectiveStartDate).inDays > 90) return false;
        final count = _scheduleDates().length;
        return count >= 1 && count <= 60;
      case 2:
        final vehicle = _vehicle;
        return _driver != null && vehicle != null && vehicle.capacity >= _membersCount;
      default:
        return true;
    }
  }

  void _next() {
    if (!_canProceed() || _step >= _kLastStep) return;
    if (_step == 0 && _routeNameCtrl.text.trim().isEmpty) {
      _routeNameCtrl.text = _groups.isEmpty ? '' : _groups.first.groupName;
    }
    setState(() {
      _step++;
      _error = null;
      if (_step == 3) _syncMemberOrder();
    });
  }

  void _back() {
    if (_submitting || _step == 0) return;
    setState(() {
      _step--;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final driver = _driver;
    final vehicle = _vehicle;
    final groups = _groups;
    if (driver == null || vehicle == null || groups.isEmpty) return;
    final dates = _scheduleDates();
    final routeName = _routeNameCtrl.text.trim();

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final res = await widget.repository.createTripSchedule(
        groupIds: [for (final g in groups) g.id],
        routeName: routeName,
        direction: _direction,
        destinationName: _destinationCtrl.text.trim(),
        startDate: _fmtDate(_startDate),
        endDate: _fmtDate(_endDate),
        weekdays: _weekdays.toList()..sort(),
        startTime: _fmtTime(_time),
        driverId: driver.id,
        vehicleId: vehicle.id,
        orderedSubscriptionIds: _isStudentsGroup
            ? [for (final m in _orderedMembers) m.id]
            : null,
      );
      if (!mounted) return;
      final created = res['trips_created'] ?? dates.length;
      final excluded = (res['excluded_go_only'] as num?)?.toInt() ?? 0;
      final excludedReturnOnly = (res['excluded_return_only'] as num?)?.toInt() ?? 0;
      final excludedCount = _direction == 'return' ? excluded : excludedReturnOnly;
      final first = dates.isNotEmpty ? dates.first : _startDate;
      final excludedText = excludedCount > 0
          ? ' — استُبعد $excludedCount من الطلاب «$_excludedTypeLabel» من رحلة $_excludedDirLabel'
          : '';
      final message =
          'تم إنشاء $created رحلة لمسار «$routeName»$excludedText — أول رحلة ${_dateLabel(first)} الساعة ${_fmtTime(_time)}.';
      Navigator.of(context).pop(AddTripResult(message: message, firstDate: _fmtDate(first)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.92;
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 600,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: FutureBuilder<TripOptions>(
            future: _optionsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return _shell(
                  stepTitle: 'جارٍ تحميل الخيارات...',
                  showStepper: false,
                  content: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  footer: const Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'جارٍ التحميل...',
                        style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13),
                      ),
                    ],
                  ),
                );
              }
              if (snapshot.hasError) {
                return _shell(
                  stepTitle: 'تعذّر تحميل البيانات',
                  showStepper: false,
                  content: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.cloud_off_rounded,
                          size: 44,
                          color: AppColors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          friendlyError(snapshot.error!),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.onSurfaceVariant,
                            fontSize: 13.5,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: _reloadOptions,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                  footer: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('إغلاق'),
                      ),
                    ],
                  ),
                );
              }

              final options = snapshot.data!;
              return _shell(
                stepTitle: _kStepTitles[_step],
                content: _stepContent(options),
                footer: _footer(),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _shell({
    required String stepTitle,
    required Widget content,
    required Widget footer,
    bool showStepper = true,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.add_road_rounded, color: AppColors.primary, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'إضافة رحلة جديدة',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      showStepper
                          ? 'الخطوة ${_step + 1} من ${_kStepShort.length} — $stepTitle'
                          : stepTitle,
                      style: const TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'إغلاق',
                onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        if (showStepper) _stepper(),
        const Divider(height: 1),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: content,
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          child: footer,
        ),
      ],
    );
  }

  Widget _stepper() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      child: Row(
        children: [
          for (var i = 0; i < _kStepShort.length; i++)
            Expanded(
              child: Column(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == _step
                          ? AppColors.primary
                          : (i < _step ? AppColors.success : AppColors.neutralSoft),
                      shape: BoxShape.circle,
                    ),
                    child: i < _step
                        ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              color: i == _step ? Colors.white : AppColors.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _kStepShort[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: i == _step ? FontWeight.w800 : FontWeight.w500,
                      color: i == _step ? AppColors.onSurface : AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepContent(TripOptions options) {
    switch (_step) {
      case 0:
        return _stepSelectGroup();
      case 1:
        return _stepRouteAndSchedule();
      case 2:
        return _stepDriverAndVehicle(options);
      case 3:
        return _stepOrdering();
      default:
        return _stepReview();
    }
  }

  Widget _chip(String label, bool selected, VoidCallback? onTap) {
    final enabled = onTap != null;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: enabled ? (_) => onTap() : null,
      selectedColor: AppColors.primary,
      disabledColor: AppColors.neutralSoft,
      showCheckmark: false,
      labelStyle: TextStyle(
        color: selected
            ? Colors.white
            : (enabled ? AppColors.onSurface : AppColors.onSurfaceVariant.withValues(alpha: 0.55)),
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
    );
  }

  // ── الخطوة 1: اختيار المجموعة ───────────────────────────────────────────────

  Widget _stepSelectGroup() {
    final canAny = _groupsCanAdd('go') || _groupsCanAdd('return');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel(
          title: 'المجموعات',
          hint: 'اختر مجموعة أو أكثر من النافذة المنبثقة (من نوع واحد) — كل مجموعة تقبل رحلتين كحد أقصى: ذهاب وعودة',
        ),
        if (_groups.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.outlineVariant),
            ),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.groups_rounded, color: AppColors.primary, size: 28),
                ),
                const SizedBox(height: 10),
                const Text(
                  'لم يتم اختيار مجموعة بعد',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Text(
                  'اضغط «اختيار مجموعة» لعرض المجموعات القائمة واختيار واحدة منها، أو أنشئ مجموعة جديدة من داخل النافذة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: AppColors.onSurfaceVariant, height: 1.5),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _pickGroup,
                  icon: const Icon(Icons.groups_rounded, size: 19),
                  label: const Text('اختيار مجموعة'),
                ),
              ],
            ),
          ),
        ] else ...[
          for (final group in _groups) ...[
            _selectedGroupCard(group),
            const SizedBox(height: 8),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: _pickGroup,
              icon: const Icon(Icons.swap_horiz_rounded, size: 19),
              label: const Text('تعديل المجموعات'),
            ),
          ),
          const SizedBox(height: 12),
          if (!canAny)
            _WizardNotice(
              text: _directionBlockReason('go') ??
                  _directionBlockReason('return') ??
                  'لا يمكن إضافة رحلة لهذه المجموعات',
              icon: Icons.block_rounded,
              tone: StatusTone.error,
            )
          else
            _WizardNotice(
              text: _selectionSummaryText(),
              icon: Icons.check_circle_outline_rounded,
              tone: StatusTone.success,
            ),
        ],
        const SizedBox(height: 12),
        const _WizardNotice(
          text: 'كل مجموعة تقبل رحلتين كحد أقصى: رحلة ذهاب واحدة ورحلة عودة واحدة. اختر المجموعة أولاً ثم حدّد الاتجاه في الخطوة التالية.',
          icon: Icons.info_outline_rounded,
        ),
      ],
    );
  }

  String _selectionSummaryText() {
    final canGo = _groupsCanAdd('go');
    final canReturn = _groupsCanAdd('return');
    final String availability;
    if (canGo && canReturn) {
      availability = 'تقبل المجموعات المختارة رحلة ذهاب ورحلة عودة';
    } else if (canGo) {
      availability = 'رحلة العودة مضافة لبعض المجموعات — يمكن إضافة رحلة الذهاب فقط';
    } else {
      availability = 'رحلة الذهاب مضافة لبعض المجموعات — يمكن إضافة رحلة العودة فقط';
    }
    return '$availability • المجموعات: ${_groups.length} • الأعضاء النشطون: $_activeMembersTotal '
        '• المؤهلون للذهاب: ${_eligibleIds('go').length} • للعودة: ${_eligibleIds('return').length}.';
  }

  Widget _selectedGroupCard(PassengerGroup group) {
    final typeLabel = statusLabel(kGroupTypeLabel, group.type, fallback: group.type);
    final routes = group.routes;

    Widget pill(String text, Color fg, Color bg) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
          child: Text(
            text,
            style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary, width: 1.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: group.isStudents ? AppColors.primarySoft : AppColors.accentSoft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              group.isStudents ? Icons.school_rounded : Icons.badge_rounded,
              color: group.isStudents ? AppColors.primary : AppColors.accent,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      group.groupName,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    pill(
                      typeLabel,
                      group.isStudents ? AppColors.primary : AppColors.accent,
                      group.isStudents ? AppColors.primarySoft : AppColors.accentSoft,
                    ),
                    pill(
                      group.hasGoRoute ? 'ذهاب ✓' : 'ذهاب —',
                      group.hasGoRoute ? AppColors.primary : AppColors.onSurfaceVariant,
                      group.hasGoRoute ? AppColors.primarySoft : AppColors.neutralSoft,
                    ),
                    pill(
                      group.hasReturnRoute ? 'عودة ✓' : 'عودة —',
                      group.hasReturnRoute ? AppColors.accent : AppColors.onSurfaceVariant,
                      group.hasReturnRoute ? AppColors.accentSoft : AppColors.neutralSoft,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    'الأعضاء النشطون: ${group.activeMembersCount} من ${group.members.length}',
                    if (group.excludedOnReturnCount > 0) '«ذهاب فقط»: ${group.excludedOnReturnCount}',
                  ].join(' • '),
                  style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant, height: 1.4),
                ),
                const SizedBox(height: 3),
                Text(
                  routes.isEmpty
                      ? 'المسارات: لم تُضف رحلات لهذه المجموعة بعد'
                      : 'المسارات: ${routes.map((r) => '${statusLabel(kTripDirectionLabel, r.direction, fallback: r.direction)} — ${r.name} (${r.stopsCount} محطة، ${r.tripsCount} رحلة)').join(' • ')}',
                  style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 22),
        ],
      ),
    );
  }

  // ── الخطوة 2: المسار والموعد ───────────────────────────────────────────────

  Widget _stepRouteAndSchedule() {
    final today = _todayDate;
    final tomorrow = today.add(const Duration(days: 1));
    final dates = _scheduleDates();
    final count = dates.length;
    final effectiveStart = _effectiveStartDate;
    final startInPast = _startDate.isBefore(today);
    final rangeOk = !_endDate.isBefore(_startDate) &&
        !_endDate.isBefore(today) &&
        _endDate.difference(effectiveStart).inDays <= 90;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel(
          title: 'بيانات المسار',
          hint: 'سيُنشأ مسار جديد مرتبط بالمجموعة المختارة',
        ),
        TextField(
          controller: _routeNameCtrl,
          onChanged: (_) => setState(() {}),
          maxLength: 100,
          decoration: const InputDecoration(
            labelText: 'اسم المسار',
            hintText: 'مثال: مسار مدرسة النور — صباحي',
            prefixIcon: Icon(Icons.route_rounded),
            counterText: '',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _destinationCtrl,
          maxLength: 100,
          decoration: const InputDecoration(
            labelText: 'الوجهة (اختياري)',
            hintText: 'مثال: مدرسة النور',
            prefixIcon: Icon(Icons.place_outlined),
            counterText: '',
          ),
        ),
        const SizedBox(height: 10),
        const Text('اتجاه الرحلة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            _chip(
              'ذهاب',
              _direction == 'go',
              _groupsCanAdd('go')
                  ? () => setState(() {
                        _direction = 'go';
                        _error = null;
                        _syncMemberOrder();
                      })
                  : null,
            ),
            _chip(
              'عودة',
              _direction == 'return',
              _groupsCanAdd('return')
                  ? () => setState(() {
                        _direction = 'return';
                        _error = null;
                        _syncMemberOrder();
                      })
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!_groupsCanAdd(_direction))
          _WizardNotice(
            text: _directionBlockReason(_direction) ??
                'اختر مجموعة أولاً ثم اتجاه الرحلة.',
            icon: Icons.block_rounded,
            tone: StatusTone.error,
          )
        else if (_membersCount == 0)
          _WizardNotice(
            text: _direction == 'return'
                ? 'لا يوجد طلاب مؤهلون لرحلة العودة — جميع الأعضاء النشطين باشتراك «ذهاب فقط».'
                : 'لا يوجد طلاب مؤهلون لرحلة الذهاب — جميع الأعضاء النشطين باشتراك «عودة فقط».',
            icon: Icons.block_rounded,
            tone: StatusTone.error,
          )
        else ...[
          _WizardNotice(
            text: 'الأعضاء المؤهلون لرحلة ${_direction == 'return' ? 'العودة' : 'الذهاب'}: '
                '$_membersCount من أصل $_activeMembersTotal نشط.',
            icon: Icons.groups_outlined,
            tone: StatusTone.info,
          ),
          if (_excludedMembers.isNotEmpty) ...[
            const SizedBox(height: 8),
            _ExcludedMembersBox(
              title: _direction == 'return'
                  ? 'مستبعدون من رحلة العودة (اشتراك «ذهاب فقط») — ${_excludedMembers.length}'
                  : 'مستبعدون من رحلة الذهاب (اشتراك «عودة فقط») — ${_excludedMembers.length}',
              members: _excludedMembers,
            ),
          ],
        ],
        const SizedBox(height: 16),
        const _SectionLabel(
          title: 'فترة الجدولة',
          hint: 'متى تبدأ الرحلات، وما الأيام النشطة، ومتى تنتهي',
        ),
        const _FieldLabel('تاريخ البداية'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _chip('اليوم', _sameDay(_startDate, today), () => _setStartDate(today)),
            _chip('غداً', _sameDay(_startDate, tomorrow), () => _setStartDate(tomorrow)),
            OutlinedButton.icon(
              onPressed: _pickStartDate,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text('تاريخ آخر: ${_dateLabel(_startDate)}'),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'يمكنك اختيار أي تاريخ بداية (حتى من شهور سابقة)؛ لا تُنشأ رحلات لتواريخ قبل اليوم — يبدأ التفعيل الفعلي من اليوم.',
            style: TextStyle(fontSize: 11.5, color: AppColors.onSurfaceVariant, height: 1.4),
          ),
        ),
        const SizedBox(height: 12),
        const _FieldLabel('تاريخ النهاية'),
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _pickEndDate,
            icon: const Icon(Icons.event_available_outlined, size: 18),
            label: Text('ينتهي في: ${_dateLabel(_endDate)}'),
          ),
        ),
        const SizedBox(height: 12),
        const _FieldLabel('أيام النشاط'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (iso, label) in _kWeekDays)
              _chip(label, _weekdays.contains(iso), () {
                setState(() {
                  if (_weekdays.contains(iso)) {
                    _weekdays.remove(iso);
                  } else {
                    _weekdays.add(iso);
                  }
                });
              }),
          ],
        ),
        const SizedBox(height: 12),
        const _FieldLabel('وقت الانطلاق'),
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _pickTime,
            icon: const Icon(Icons.schedule_rounded, size: 18),
            label: Text('الوقت: ${_fmtTime(_time)}'),
          ),
        ),
        const SizedBox(height: 14),
        if (!rangeOk)
          const _WizardNotice(
            text:
                'تأكد أن تاريخ النهاية بعد تاريخ البداية، وألا يتجاوز تاريخ النهاية 90 يوماً من بداية التفعيل الفعلية (اليوم أو تاريخ البداية إن كان مستقبلياً).',
            icon: Icons.warning_amber_rounded,
            tone: StatusTone.error,
          )
        else if (_weekdays.isEmpty)
          const _WizardNotice(
            text: 'اختر يوماً واحداً على الأقل من أيام النشاط.',
            icon: Icons.warning_amber_rounded,
            tone: StatusTone.warning,
          )
        else if (count == 0)
          const _WizardNotice(
            text: 'لا توجد أيام مطابقة لأيام النشاط ضمن الفترة المختارة.',
            icon: Icons.warning_amber_rounded,
            tone: StatusTone.warning,
          )
        else if (count > 60)
          _WizardNotice(
            text: 'عدد الرحلات الناتج ($count) يتجاوز الحد المسموح (60) — قلّل الفترة أو أيام النشاط.',
            icon: Icons.warning_amber_rounded,
            tone: StatusTone.error,
          )
        else
          _WizardNotice(
            text:
                'سيتم إنشاء $count رحلة فعلياً من ${_dateLabel(dates.first)} إلى ${_dateLabel(dates.last)} على أيام: ${_selectedWeekdayNames()}.',
            icon: Icons.event_repeat_rounded,
            tone: StatusTone.success,
          ),
        if (rangeOk && startInPast && _weekdays.isNotEmpty && count >= 1 && count <= 60) ...[
          const SizedBox(height: 8),
          _WizardNotice(
            text:
                'تاريخ البداية المختار (${_dateLabel(_startDate)}) قبل اليوم — لن تُنشأ رحلات للأيام الماضية؛ أول رحلة ستكون ${_dateLabel(dates.first)}.',
            icon: Icons.info_outline_rounded,
            tone: StatusTone.info,
          ),
        ],
      ],
    );
  }

  // ── الخطوة 3: السائق والحافلة ──────────────────────────────────────────────

  Widget _stepDriverAndVehicle(TripOptions options) {
    final members = _membersCount;
    final vehicle = _vehicle;
    final capOk = vehicle != null && vehicle.capacity >= members;
    final excludedOnReturn = _excludedOnReturn;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TripContextCard(
          groupName: _groups.isEmpty ? '—' : _groupNamesLabel,
          routeName: _routeNameCtrl.text.trim(),
          startDate: _dateLabel(_startDate),
          endDate: _dateLabel(_endDate),
          timeLabel: _fmtTime(_time),
          direction: _direction,
          members: members,
        ),
        if (excludedOnReturn > 0) ...[
          const SizedBox(height: 10),
          _WizardNotice(
            text:
                'رحلة $_excludedDirLabel تستبعد $excludedOnReturn من الطلاب «$_excludedTypeLabel» — سعة الحافلة تُقارن بعدد الأعضاء المؤهلين ($members).',
            icon: Icons.person_remove_alt_1_rounded,
            tone: StatusTone.warning,
          ),
        ],
        const SizedBox(height: 14),
        const _SectionLabel(title: 'السائق', hint: 'سائقو جهتك النشطون'),
        if (options.drivers.isEmpty)
          const _InlineEmpty(
            icon: Icons.badge_outlined,
            title: 'لا يوجد سائقون مرتبطون بجهتك',
            description: 'ربط السائقين بالجهة يتم من لوحة التحكم الأم، ثم يظهرون هنا للاختيار.',
          )
        else
          ...options.drivers.map(
            (driver) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _DriverTile(
                driver: driver,
                selected: _driver?.id == driver.id,
                onTap: () => setState(() {
                  _driver = driver;
                  _error = null;
                }),
              ),
            ),
          ),
        const SizedBox(height: 14),
        const _SectionLabel(title: 'الحافلة', hint: 'حافلات جهتك النشطة'),
        if (options.vehicles.isEmpty)
          const _InlineEmpty(
            icon: Icons.garage_outlined,
            title: 'لا توجد حافلات مرتبطة بجهتك',
            description: 'ربط الحافلات بالجهة يتم من لوحة التحكم الأم، ثم تظهر هنا للاختيار.',
          )
        else
          ...options.vehicles.map((v) {
            final enough = v.capacity >= members;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _VehicleTile(
                vehicle: v,
                selected: vehicle?.id == v.id,
                enabled: enough,
                stopsCount: members,
                onTap: enough
                    ? () => setState(() {
                          _vehicle = v;
                          _error = null;
                        })
                    : null,
              ),
            );
          }),
        if (vehicle != null) ...[
          const SizedBox(height: 4),
          _WizardNotice(
            text: capOk
                ? 'السعة مناسبة: $members عضواً من أصل ${vehicle.capacity} مقعداً.'
                : 'سعة الحافلة (${vehicle.capacity}) أقل من عدد أعضاء المجموعة ($members).',
            icon: capOk ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
            tone: capOk ? StatusTone.success : StatusTone.error,
          ),
        ],
      ],
    );
  }

  // ── الخطوة 4: ترتيب الطلاب (يدوي) ──────────────────────────────────────────

  Widget _stepOrdering() {
    if (!_isStudentsGroup) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionLabel(
            title: 'ترتيب المحطات',
            hint: 'تسلسل نقاط التجميع للرحلة',
          ),
          _WizardNotice(
            text:
                'ترتيب المحطات لا ينطبق على مجموعات الموظفين — جميع الموظفين في نقطة تجمع واحدة في تطبيق السائق، ولن يتأثر ترتيبهم بهذه الخطوة.',
            icon: Icons.groups_rounded,
          ),
        ],
      );
    }

    final members = _orderedMembers;
    if (members.isEmpty) {
      return const _WizardNotice(
        text: 'لا يوجد طلاب مؤهلون لرحلة الاتجاه المختار لترتيبهم.',
        icon: Icons.info_outline_rounded,
      );
    }

    const rowPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 6);

    Widget headerCell(String text, {int? flex, double? width}) {
      final child = Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: AppColors.onSurfaceVariant,
        ),
      );
      if (width != null) return SizedBox(width: width, child: child);
      return Expanded(flex: flex ?? 1, child: child);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel(
          title: 'ترتيب الطلاب',
          hint:
              'رتّب الطلاب يدوياً حسب تسلسل التجميع — سيظهر هذا الترتيب للسائق كمحطات: محطة 1، محطة 2...',
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Container(
                color: AppColors.neutralSoft.withValues(alpha: 0.45),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                child: Row(
                  children: [
                    const SizedBox(width: 22),
                    const SizedBox(width: 6),
                    headerCell('#', width: 26),
                    const SizedBox(width: 8),
                    headerCell('الطالب', flex: 4),
                    const SizedBox(width: 8),
                    headerCell('ولي الأمر', flex: 3),
                    const SizedBox(width: 8),
                    headerCell('موقع المنزل', flex: 3),
                    const SizedBox(width: 6),
                    headerCell('الموقع', width: 40),
                    const SizedBox(width: 4),
                    const SizedBox(width: 54),
                  ],
                ),
              ),
              const Divider(height: 1),
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: members.length,
                onReorderItem: _reorderMembers,
                proxyDecorator: (child, index, animation) {
                  return Material(
                    color: AppColors.surface,
                    elevation: 4,
                    borderRadius: BorderRadius.circular(12),
                    child: child,
                  );
                },
                itemBuilder: (context, index) {
                  final member = members[index];
                  return Container(
                    key: ValueKey('member-order-${member.id}'),
                    padding: rowPadding,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      border: index == members.length - 1
                          ? null
                          : const Border(
                              bottom: BorderSide(color: AppColors.outlineVariant),
                            ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 22,
                          child: ReorderableDragStartListener(
                            index: index,
                            child: const Tooltip(
                              message: 'اسحب لإعادة الترتيب',
                              child: Icon(
                                Icons.drag_indicator_rounded,
                                size: 20,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 26,
                          child: Center(
                            child: Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.primary.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 4,
                          child: Text(
                            member.displayName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: Text(
                            member.guardianDisplayName.isEmpty ? '—' : member.guardianDisplayName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: Text(
                            member.neighborhoodName.isEmpty ? '—' : member.neighborhoodName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 40,
                          child: Center(
                            child: IconButton(
                              tooltip: member.hasMapLocation
                                  ? 'فتح موقع المنزل'
                                  : 'لا يوجد موقع مسجل',
                              onPressed: member.hasMapLocation
                                  ? () => _openMemberLocation(member)
                                  : null,
                              icon: Icon(
                                Icons.location_on_rounded,
                                size: 22,
                                color: member.hasMapLocation
                                    ? AppColors.primary
                                    : AppColors.onSurfaceVariant.withValues(alpha: 0.4),
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 54,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _OrderArrowButton(
                                icon: Icons.keyboard_arrow_up_rounded,
                                tooltip: 'تحريك للأعلى',
                                onTap: index == 0 ? null : () => _moveMember(index, -1),
                              ),
                              _OrderArrowButton(
                                icon: Icons.keyboard_arrow_down_rounded,
                                tooltip: 'تحريك للأسفل',
                                onTap: index == members.length - 1
                                    ? null
                                    : () => _moveMember(index, 1),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _WizardNotice(
          text:
              'عدد الطلاب المرتبين: ${members.length} — هذا الترتيب يحدد تسلسل المحطات في رحلة التجميع (محطة 1، محطة 2...). اسحب الصف أو استخدم الأسهم لتغيير الترتيب.',
          icon: Icons.format_list_numbered_rounded,
        ),
      ],
    );
  }

  // ── الخطوة 5: المراجعة والتأكيد ────────────────────────────────────────────

  Widget _stepReview() {
    final driver = _driver;
    final vehicle = _vehicle;
    final groups = _groups;
    if (driver == null || vehicle == null || groups.isEmpty) return const SizedBox.shrink();
    final groupLabel = _groupNamesLabel;
    final dates = _scheduleDates();
    final driverInfo = [
      driver.name,
      if (driver.driverNumber.isNotEmpty) driver.driverNumber,
      if (driver.phone.isNotEmpty) driver.phone,
    ].join(' • ');
    final destination = _destinationCtrl.text.trim();
    final excludedOnReturn = _excludedOnReturn;
    final groupTypeLabel = statusLabel(kGroupTypeLabel, groups.first.type, fallback: groups.first.type);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: Column(
            children: [
              InfoRow(label: groups.length > 1 ? 'المجموعات' : 'المجموعة', value: groupLabel),
              InfoRow(
                label: 'نوع المجموعة',
                value: groupTypeLabel,
              ),
              InfoRow(label: 'الأعضاء المؤهلون', value: '$_membersCount عضواً'),
              if (groups.first.isStudents)
                InfoRow(
                  label: 'ترتيب الطلاب',
                  value: '${_orderedMembers.length} طالباً حسب الترتيب المحدد',
                ),
              if (excludedOnReturn > 0)
                InfoRow(label: 'مستبعدون من $_excludedDirLabel', value: '$excludedOnReturn طالباً «$_excludedTypeLabel»'),
              InfoRow(label: 'المسار', value: _routeNameCtrl.text.trim()),
              if (destination.isNotEmpty) InfoRow(label: 'الوجهة', value: destination),
              InfoRow(
                label: 'الاتجاه',
                value: statusLabel(kTripDirectionLabel, _direction, fallback: _direction),
              ),
              InfoRow(label: 'تاريخ البداية', value: _dateLabel(_startDate)),
              if (dates.isNotEmpty && !_sameDay(dates.first, _startDate))
                InfoRow(label: 'أول رحلة فعلية', value: _dateLabel(dates.first)),
              InfoRow(label: 'تاريخ النهاية', value: _dateLabel(_endDate)),
              InfoRow(label: 'أيام النشاط', value: _selectedWeekdayNames()),
              InfoRow(label: 'وقت الانطلاق', value: _fmtTime(_time)),
              InfoRow(label: 'عدد الرحلات', value: '${dates.length} رحلة'),
              InfoRow(label: 'السائق', value: driverInfo),
              InfoRow(label: 'الحافلة', value: '${vehicle.name} (${vehicle.plateNumber})'),
              InfoRow(label: 'السعة', value: '${vehicle.capacity} مقعداً'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _WizardNotice(
          text: excludedOnReturn > 0
              ? 'سيتم إنشاء المسار و${dates.length} رحلة بحالة «لم تبدأ» للمجموعات «$groupLabel»، مع استبعاد $excludedOnReturn من الطلاب «$_excludedTypeLabel» من رحلة $_excludedDirLabel دون حذفهم من المجموعة، وإشعار السائق تلقائياً. يمكن متابعة الرحلات من قائمة رحلات اليوم.'
              : 'سيتم إنشاء المسار و${dates.length} رحلة بحالة «لم تبدأ» للمجموعات «$groupLabel»، وإشعار السائق تلقائياً. يمكن متابعة الرحلات من قائمة رحلات اليوم.',
          icon: Icons.info_outline_rounded,
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _WizardErrorBox(_error!),
        ],
      ],
    );
  }

  // ── أزرار التنقل ───────────────────────────────────────────────────────────

  Widget _footer() {
    final canNext = _canProceed() && !_submitting;
    final isLast = _step == _kLastStep;

    return Row(
      children: [
        if (_step == 0)
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          )
        else
          OutlinedButton.icon(
            onPressed: _submitting ? null : _back,
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
            label: const Text('السابق'),
          ),
        const Spacer(),
        if (!isLast)
          FilledButton.icon(
            onPressed: canNext ? _next : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
            label: const Text('التالي'),
          )
        else
          FilledButton.icon(
            onPressed: canNext ? _submit : null,
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Icon(Icons.check_circle_outline_rounded, size: 19),
            label: Text(_submitting ? 'جارٍ إنشاء الرحلات...' : 'إنشاء الرحلات'),
          ),
      ],
    );
  }
}

// ── عناصر واجهة مساعدة ────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                hint!,
                style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

/// زر سهم صغير لتحريك صف في جدول ترتيب الطلاب.
class _OrderArrowButton extends StatelessWidget {
  const _OrderArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      visualDensity: VisualDensity.compact,
      color: AppColors.onSurfaceVariant,
      disabledColor: AppColors.onSurfaceVariant.withValues(alpha: 0.28),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700));
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.icon, required this.title, required this.description});

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(icon, size: 34, color: AppColors.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _WizardNotice extends StatelessWidget {
  const _WizardNotice({
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.tone = StatusTone.info,
  });

  final String text;
  final IconData icon;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    late final Color fg;
    late final Color bg;
    switch (tone) {
      case StatusTone.success:
        fg = AppColors.success;
        bg = AppColors.successSoft;
      case StatusTone.warning:
        fg = AppColors.warning;
        bg = AppColors.warningSoft;
      case StatusTone.error:
        fg = AppColors.error;
        bg = AppColors.errorSoft;
      case StatusTone.neutral:
        fg = AppColors.neutral;
        bg = AppColors.neutralSoft;
      case StatusTone.info:
        fg = AppColors.primary;
        bg = AppColors.primarySoft;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: fg, fontSize: 12.5, height: 1.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _WizardErrorBox extends StatelessWidget {
  const _WizardErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.errorSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.error, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.selected,
    required this.child,
    this.onTap,
    this.enabled = true,
  });

  final bool selected;
  final Widget child;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: selected ? AppColors.primarySoft : AppColors.background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.outlineVariant,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(child: child),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  size: 21,
                  color: selected ? AppColors.primary : AppColors.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: c),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(color: c, fontSize: 12)),
      ],
    );
  }
}

class _DriverTile extends StatelessWidget {
  const _DriverTile({required this.driver, required this.selected, required this.onTap});

  final TripDriverOption driver;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final initial = driver.name.trim().isEmpty ? '؟' : driver.name.trim()[0];
    final scopeLabel = switch (driver.scope) {
      'institution' => 'سائق جهة',
      'marketplace' => 'سائق مستقل',
      _ => '',
    };
    return _OptionCard(
      selected: selected,
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.accentSoft,
            child: Text(
              initial,
              style: const TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  driver.name,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  children: [
                    if (driver.driverNumber.isNotEmpty)
                      _Meta(icon: Icons.badge_outlined, text: driver.driverNumber),
                    if (driver.phone.isNotEmpty)
                      _Meta(icon: Icons.phone_outlined, text: driver.phone),
                    if (scopeLabel.isNotEmpty)
                      _Meta(icon: Icons.workspace_premium_outlined, text: scopeLabel),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VehicleTile extends StatelessWidget {
  const _VehicleTile({
    required this.vehicle,
    required this.selected,
    required this.enabled,
    required this.stopsCount,
    required this.onTap,
  });

  final TripVehicleOption vehicle;
  final bool selected;
  final bool enabled;
  final int stopsCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final typeLabel = statusLabel(kVehicleTypeLabel, vehicle.vehicleType, fallback: vehicle.vehicleType);
    return _OptionCard(
      selected: selected,
      enabled: enabled,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.directions_bus_filled_rounded, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vehicle.name,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  children: [
                    _Meta(icon: Icons.pin_outlined, text: 'لوحة ${vehicle.plateNumber}'),
                    if (typeLabel.isNotEmpty)
                      _Meta(icon: Icons.directions_bus_outlined, text: typeLabel),
                    _Meta(icon: Icons.event_seat_outlined, text: 'السعة ${vehicle.capacity}'),
                    if (!vehicle.isApproved)
                      const _Meta(
                        icon: Icons.verified_outlined,
                        text: 'غير معتمدة',
                        color: AppColors.warning,
                      ),
                    if (!enabled)
                      _Meta(
                        icon: Icons.warning_amber_rounded,
                        text: 'السعة أقل من $stopsCount عضواً',
                        color: AppColors.error,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TripContextCard extends StatelessWidget {
  const _TripContextCard({
    required this.groupName,
    required this.routeName,
    required this.startDate,
    required this.endDate,
    required this.timeLabel,
    required this.direction,
    required this.members,
  });

  final String groupName;
  final String routeName;
  final String startDate;
  final String endDate;
  final String timeLabel;
  final String direction;
  final int members;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Row(
        children: [
          const Icon(Icons.route_rounded, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  routeName,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '$groupName • $members عضواً',
                  style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(
                  '$startDate ← $endDate • $timeLabel • ${statusLabel(kTripDirectionLabel, direction, fallback: direction)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// قائمة أسماء الطلاب المستبعدين من الاتجاه المختار، مع اسم ولي الأمر لكل طالب.
class _ExcludedMembersBox extends StatelessWidget {
  const _ExcludedMembersBox({required this.title, required this.members});

  final String title;
  final List<PassengerGroupMember> members;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (final m in members)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(Icons.person_remove_alt_1_outlined,
                      size: 16, color: AppColors.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      m.displayName,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (m.guardianDisplayName.isNotEmpty)
                    Flexible(
                      child: Text(
                        'ولي الأمر: ${m.guardianDisplayName}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
