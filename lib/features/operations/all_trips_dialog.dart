import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import 'edit_trip_dialog.dart';

const List<String> _kWeekdayNames = [
  '',
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

/// ترتيب أيام الأسبوع السعودي (الأحد أولاً) لأرقام ISO: الاثنين=1 ... الأحد=7.
const List<int> _kWeekOrder = [7, 1, 2, 3, 4, 5, 6];

/// نافذة «عرض الرحلات»: جميع المسارات المسجلة لجهة المدير مجمّعة باسم المسار
/// (نظرة عامة لكل مسار: الفترة، الأيام، الوقت، السائق، الحافلة)، ويمكن توسيع
/// المسار لعرض رحلاته وتعديل أو حذف أي رحلة لم تبدأ بعد.
Future<void> showAllTripsDialog(BuildContext context, ManagerRepository repository) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AllTripsDialog(repository: repository),
  );
}

/// مجموعة رحلات مسار واحد (نفس المسار والاتجاه).
class _RouteGroup {
  _RouteGroup({required this.key, required this.trips});

  final String key;
  final List<TodayTrip> trips;

  TodayTrip get first => trips.first;

  String get title {
    final direction = statusLabel(kTripDirectionLabel, first.direction, fallback: 'رحلة');
    final name = first.routeName.isNotEmpty ? first.routeName : first.vehicleName;
    return '$direction — $name';
  }

  List<String> _unique(Iterable<String> values) {
    final seen = <String>{};
    final out = <String>[];
    for (final value in values) {
      final v = value.trim();
      if (v.isNotEmpty && seen.add(v)) out.add(v);
    }
    return out;
  }

  DateTime? get startDate {
    DateTime? result;
    for (final t in trips) {
      final d = DateTime.tryParse(t.tripDate);
      if (d == null) continue;
      if (result == null || d.isBefore(result)) result = d;
    }
    return result;
  }

  DateTime? get endDate {
    DateTime? result;
    for (final t in trips) {
      final d = DateTime.tryParse(t.tripDate);
      if (d == null) continue;
      if (result == null || d.isAfter(result)) result = d;
    }
    return result;
  }

  String get periodLabel {
    final start = startDate;
    final end = endDate;
    if (start == null) return '—';
    final startText = formatDate(trips.first.tripDate.isEmpty ? null : _iso(start));
    if (end == null || _sameDay(start, end)) return 'من $startText';
    return 'من $startText إلى ${formatDate(_iso(end))}';
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _iso(DateTime d) =>
      '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';

  String get weekdaysLabel {
    final days = <int>{};
    for (final t in trips) {
      final d = DateTime.tryParse(t.tripDate);
      if (d != null) days.add(d.weekday);
    }
    final ordered = [
      for (final iso in _kWeekOrder)
        if (days.contains(iso)) _kWeekdayNames[iso],
    ];
    return ordered.isEmpty ? '—' : ordered.join('، ');
  }

  String get timesLabel {
    final times = _unique(trips.map((t) => formatTime(t.startTime)))..sort();
    return times.isEmpty ? '—' : times.join('، ');
  }

  String get driversLabel {
    final names = _unique(trips.map((t) => t.driverName));
    return names.isEmpty ? '—' : names.join('، ');
  }

  String get vehiclesLabel {
    final names = _unique(trips.map((t) {
      if (t.vehicleName.isEmpty) return '';
      return t.plateNumber.isEmpty ? t.vehicleName : '${t.vehicleName} (${t.plateNumber})';
    }));
    return names.isEmpty ? '—' : names.join('، ');
  }

  String get groupsLabel => _unique(trips.map((t) => t.groupName)).join('، ');

  int get subscribersCount {
    var max = 0;
    for (final t in trips) {
      if (t.subscribersCount > max) max = t.subscribersCount;
    }
    return max;
  }

  int get capacity {
    var max = 0;
    for (final t in trips) {
      if (t.capacity > max) max = t.capacity;
    }
    return max;
  }
}

class _AllTripsDialog extends StatefulWidget {
  const _AllTripsDialog({required this.repository});

  final ManagerRepository repository;

  @override
  State<_AllTripsDialog> createState() => _AllTripsDialogState();
}

class _AllTripsDialogState extends State<_AllTripsDialog> {
  late Future<List<TodayTrip>> _future;
  final Set<String> _expanded = {};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.allTrips();
  }

  void _reload() {
    setState(() {
      _error = null;
      _future = widget.repository.allTrips();
    });
  }

  Future<void> _edit(TodayTrip trip) async {
    if (_busy) return;
    final result = await showEditTripDialog(context, widget.repository, trip);
    if (!mounted || result == null) return;
    setState(() {
      _error = null;
      _future = widget.repository.allTrips();
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message)));
  }

  Future<void> _editAll(_RouteGroup group) async {
    if (_busy) return;
    final eligible = group.trips.where((t) => t.canEdit).toList();
    if (eligible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا توجد رحلات قابلة للتعديل — الرحلات التي بدأت أو اكتملت أو أُلغيت لا يمكن تعديلها.'),
        ),
      );
      return;
    }
    final routeId = group.first.routeId;
    if (routeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذّر تحديد المسار المطلوب للتعديل.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    final result = await showBulkEditTripsDialog(
      context,
      widget.repository,
      eligible.first,
      routeId: routeId,
      fromDirection: eligible.first.direction,
      trips: eligible,
    );
    if (!mounted || result == null) return;
    setState(() {
      _error = null;
      _future = widget.repository.allTrips();
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message)));
  }

  Future<void> _deleteAll(_RouteGroup group) async {
    if (_busy) return;
    final deletable = group.trips.where((t) => t.canDelete).toList();
    if (deletable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا توجد رحلات قابلة للحذف — الرحلات التي بدأت أو اكتملت لا يمكن حذفها.'),
        ),
      );
      return;
    }
    final routeId = group.first.routeId;
    if (routeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذّر تحديد المسار المطلوب للحذف.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    final direction = statusLabel(kTripDirectionLabel, group.first.direction, fallback: 'رحلة');
    final title = group.first.routeName.isNotEmpty ? group.first.routeName : group.first.vehicleName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف جميع أيام المسار'),
        content: Text(
          'هل تريد حذف جميع الرحلات القابلة للحذف (${deletable.length} رحلة) لمسار «$direction — $title»؟\n'
          'سيتم حذف كل رحلة لم تبدأ بعد مع بيانات المشتركين المرتبطين بها، ولن تُحذف الرحلات التي بدأت أو اكتملت أو المرتبطة بشكاوى. لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('حذف الجميع'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.repository.bulkDeleteTrips(
        routeId: routeId,
        direction: group.first.direction,
      );
      if (!mounted) return;
      final deleted = (res['deleted_count'] as num?)?.toInt() ?? 0;
      final skipped = (res['skipped_count'] as num?)?.toInt() ?? 0;
      final message = skipped > 0
          ? 'تم حذف $deleted رحلة، ولم يتم حذف $skipped رحلة (بدأت أو مرتبطة بشكاوى).'
          : 'تم حذف $deleted رحلة بنجاح.';
      setState(() {
        _busy = false;
        _future = widget.repository.allTrips();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _delete(TodayTrip trip) async {
    if (_busy) return;
    final direction = statusLabel(kTripDirectionLabel, trip.direction, fallback: 'رحلة');
    final title = trip.routeName.isNotEmpty ? trip.routeName : trip.vehicleName;
    final dateLabel = formatDate(trip.tripDate);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الرحلة'),
        content: Text(
          'هل تريد حذف رحلة «$direction — $title» يوم $dateLabel الساعة ${formatTime(trip.startTime)}؟\n'
          'سيتم حذف هذه الرحلة فقط وبيانات المشتركين المرتبطين بها، ولا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.deleteTrip(trip.id);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _future = widget.repository.allTrips();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف الرحلة بنجاح.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(e);
      });
    }
  }

  void _toggle(String key) {
    setState(() {
      if (!_expanded.add(key)) _expanded.remove(key);
    });
  }

  List<_RouteGroup> _groupTrips(List<TodayTrip> trips) {
    final map = <String, List<TodayTrip>>{};
    for (final trip in trips) {
      final routeKey = trip.routeId.isNotEmpty ? trip.routeId : trip.routeName;
      final key = '$routeKey|${trip.direction}';
      map.putIfAbsent(key, () => []).add(trip);
    }
    final groups = <_RouteGroup>[];
    map.forEach((key, list) {
      final sorted = [...list]..sort((a, b) {
          final dateCmp = a.tripDate.compareTo(b.tripDate);
          if (dateCmp != 0) return dateCmp;
          return a.startTime.compareTo(b.startTime);
        });
      groups.add(_RouteGroup(key: key, trips: sorted));
    });
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.92;
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 760,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.route_rounded,
                        color: AppColors.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'عرض الرحلات',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'المسارات المسجلة لجهتك — اضغط على المسار لعرض رحلاته وتعديلها أو حذفها',
                            style: TextStyle(
                              color: AppColors.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'تحديث',
                      onPressed: _busy ? null : _reload,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.errorSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: AppColors.error,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: AppColors.error,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Flexible(
                child: FutureBuilder<List<TodayTrip>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LoadingView();
                    }
                    if (snapshot.hasError) {
                      return ErrorView(
                        message: 'تعذّر تحميل الرحلات — تحقق من الاتصال وحاول مجدداً',
                        onRetry: _reload,
                      );
                    }
                    final trips = snapshot.data ?? const <TodayTrip>[];
                    if (trips.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: EmptyState(
                          title: 'لا توجد رحلات مسجلة',
                          description: 'أضف رحلة جديدة لتظهر هنا ويمكنك تعديلها أو حذفها.',
                          icon: Icons.directions_bus_outlined,
                        ),
                      );
                    }
                    return _buildList(_groupTrips(trips));
                  },
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'يمكنك تعديل أو حذف رحلة واحدة، أو «تعديل جميع الأيام» و«حذف جميع الأيام» لكل مسار.',
                        style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      child: const Text('إغلاق'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(List<_RouteGroup> groups) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      shrinkWrap: true,
      children: [
        for (final group in groups)
          _RouteGroupCard(
            group: group,
            expanded: _expanded.contains(group.key),
            busy: _busy,
            onToggle: () => _toggle(group.key),
            onEdit: _edit,
            onDelete: _delete,
            onEditAll: () => _editAll(group),
            onDeleteAll: () => _deleteAll(group),
          ),
      ],
    );
  }
}

class _RouteGroupCard extends StatelessWidget {
  const _RouteGroupCard({
    required this.group,
    required this.expanded,
    required this.busy,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    required this.onEditAll,
    required this.onDeleteAll,
  });

  final _RouteGroup group;
  final bool expanded;
  final bool busy;
  final VoidCallback onToggle;
  final ValueChanged<TodayTrip> onEdit;
  final ValueChanged<TodayTrip> onDelete;
  final VoidCallback onEditAll;
  final VoidCallback onDeleteAll;

  @override
  Widget build(BuildContext context) {
    final count = group.trips.length;
    final subscribers = group.subscribersCount;
    final capacityText = group.capacity > 0 ? ' / ${group.capacity}' : '';
    final groupsLabel = group.groupsLabel;
    final editableCount = group.trips.where((t) => t.canEdit || t.canDelete).length;
    final canEditAll = group.trips.any((t) => t.canEdit);
    final canDeleteAll = group.trips.any((t) => t.canDelete);
    final editableTripsCount = group.trips.where((t) => t.canEdit).length;
    final deletableTripsCount = group.trips.where((t) => t.canDelete).length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.outlineVariant),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.directions_bus_filled_rounded,
                        color: AppColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                group.title,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primarySoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '$count رحلة',
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _MetaLine(
                            icon: Icons.date_range_rounded,
                            text: '${group.periodLabel} • ${group.weekdaysLabel} • الوقت: ${group.timesLabel}',
                          ),
                          const SizedBox(height: 3),
                          _MetaLine(
                            icon: Icons.badge_outlined,
                            text: 'السائق: ${group.driversLabel} • الحافلة: ${group.vehiclesLabel}',
                          ),
                          const SizedBox(height: 3),
                          _MetaLine(
                            icon: Icons.groups_outlined,
                            text: [
                              if (groupsLabel.isNotEmpty) 'المجموعة: $groupsLabel',
                              'المشتركون: $subscribers$capacityText',
                            ].join(' • '),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                          color: AppColors.onSurfaceVariant,
                        ),
                        Text(
                          expanded
                              ? 'إخفاء'
                              : (editableCount > 0 ? 'عرض وتعديل' : 'عرض الرحلات'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (canEditAll || canDeleteAll) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: Row(
                  children: [
                    if (canEditAll)
                      TextButton.icon(
                        onPressed: busy ? null : onEditAll,
                        icon: const Icon(Icons.edit_calendar_rounded, size: 17),
                        label: Text(
                          count > 1
                              ? 'تعديل جميع الأيام ($editableTripsCount)'
                              : 'تعديل الرحلة',
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (canDeleteAll)
                      TextButton.icon(
                        onPressed: busy ? null : onDeleteAll,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                        label: Text(
                          count > 1
                              ? 'حذف جميع الأيام ($deletableTripsCount)'
                              : 'حذف الرحلة',
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.error,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (expanded) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
                child: Column(
                  children: [
                    for (final trip in group.trips)
                      _TripRow(
                        trip: trip,
                        busy: busy,
                        onEdit: () => onEdit(trip),
                        onDelete: () => onDelete(trip),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 14, color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.onSurfaceVariant,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({
    required this.trip,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
  });

  final TodayTrip trip;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  static String _weekdayName(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return '';
    final index = parsed.weekday;
    return (index >= 1 && index <= 7) ? _kWeekdayNames[index] : '';
  }

  @override
  Widget build(BuildContext context) {
    final weekday = _weekdayName(trip.tripDate);
    final dateText = formatDate(trip.tripDate);
    final dateLabel = weekday.isEmpty ? dateText : '$weekday $dateText';
    final hasActions = trip.canEdit || trip.canDelete;
    final extras = <String>[
      if (trip.driverName.isNotEmpty) 'السائق: ${trip.driverName}',
      if (trip.vehicleName.isNotEmpty) 'الحافلة: ${trip.vehicleName}',
      if (trip.startedLate) 'متأخرة',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.outlineVariant),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        dateLabel,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        formatTime(trip.startTime),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      StatusChip(
                        label: statusLabel(kTripStatusLabel, trip.status),
                        tone: tripTone(trip.status),
                      ),
                    ],
                  ),
                  if (extras.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      extras.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (hasActions) ...[
              const SizedBox(width: 4),
              if (trip.canEdit)
                IconButton(
                  tooltip: 'تعديل الرحلة',
                  onPressed: busy ? null : onEdit,
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(36, 36),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 19),
                ),
              if (trip.canDelete)
                IconButton(
                  tooltip: 'حذف الرحلة',
                  onPressed: busy ? null : onDelete,
                  visualDensity: VisualDensity.compact,
                  color: AppColors.error,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(36, 36),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
