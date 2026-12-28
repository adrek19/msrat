import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/trip_tile.dart';
import 'add_trip_wizard.dart';
import 'all_trips_dialog.dart';
import 'group_dialogs.dart';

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

/// التشغيل: لوحة الرحلات مع اختيار اليوم وعرض رحلاته، وإضافة جدول رحلة جديد
/// عبر معالج من 4 خطوات. (قسم الشكاوى سيُضاف لاحقاً في شاشة مستقلة.)
class OperationsPage extends StatefulWidget {
  const OperationsPage({super.key, required this.repository});

  final ManagerRepository repository;

  @override
  State<OperationsPage> createState() => _OperationsPageState();
}

class _OperationsPageState extends State<OperationsPage> {
  late DateTime _today;
  late DateTime _selectedDate;
  late Future<List<TodayTrip>> _future;

  @override
  void initState() {
    super.initState();
    _today = _normalizeDay(DateTime.tryParse(riyadhToday()) ?? DateTime.now());
    _selectedDate = _today;
    _load();
  }

  static DateTime _normalizeDay(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _fmtDate(DateTime d) =>
      '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool get _isToday => _sameDay(_selectedDate, _today);

  void _load() {
    _future = widget.repository.tripsForDate(_fmtDate(_selectedDate));
  }

  void _retry() {
    setState(_load);
  }

  void _selectDate(DateTime date) {
    final value = _normalizeDay(date);
    if (_sameDay(value, _selectedDate)) return;
    setState(() {
      _selectedDate = value;
      _load();
    });
  }

  Future<void> _pickAnyDate() async {
    final today = _normalizeDay(DateTime.tryParse(riyadhToday()) ?? DateTime.now());
    final initial = _selectedDate.isBefore(today) ? today : _selectedDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
      locale: const Locale('ar'),
    );
    if (picked != null && mounted) _selectDate(picked);
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {
      // يظهر الخطأ داخل AsyncView.
    }
  }

  Future<void> _addTrip() async {
    final result = await showAddTripWizard(context, widget.repository);
    if (!mounted || result == null) return;
    final first = DateTime.tryParse(result.firstDate);
    setState(() {
      if (first != null) _selectedDate = _normalizeDay(first);
      _load();
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message)));
  }

  Future<void> _addGroup() async {
    final result = await showAddGroupDialog(context, widget.repository);
    if (!mounted || result == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message)));
  }

  Future<void> _showGroups() async {
    await showViewGroupsDialog(context, widget.repository);
  }

  Future<void> _showAllTrips() async {
    await showAllTripsDialog(context, widget.repository);
    if (!mounted) return;
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final hPad = compact ? 14.0 : 20.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, compact ? 14 : 20, hPad, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeading(
                    title: 'التشغيل',
                    subtitle: 'رحلات عملائك — اختر اليوم لعرض رحلاته',
                    actions: [
                      IconButton(
                        tooltip: 'تحديث',
                        onPressed: _retry,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                      OutlinedButton.icon(
                        onPressed: _addGroup,
                        icon: const Icon(Icons.group_add_rounded, size: 20),
                        label: const Text('إضافة مجموعة جديدة'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _showGroups,
                        icon: const Icon(Icons.groups_rounded, size: 20),
                        label: const Text('عرض المجموعات'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _showAllTrips,
                        icon: const Icon(Icons.list_alt_rounded, size: 20),
                        label: const Text('عرض الرحلات'),
                      ),
                      FilledButton.icon(
                        onPressed: _addTrip,
                        icon: const Icon(Icons.add_rounded, size: 20),
                        label: const Text('إضافة رحلة'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _DateStrip(
                    today: _today,
                    selected: _selectedDate,
                    onSelect: _selectDate,
                    onPickDate: _pickAnyDate,
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: AsyncView<List<TodayTrip>>(
            future: _future,
            onRetry: _retry,
            builder: (context, trips) {
              final dateLabel = formatDate(_fmtDate(_selectedDate));
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 28),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1180),
                        child: trips.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.only(top: 18),
                                child: Column(
                                  children: [
                                    EmptyState(
                                      title: _isToday
                                          ? 'لا توجد رحلات اليوم'
                                          : 'لا توجد رحلات في $dateLabel',
                                      description: _isToday
                                          ? 'قد تبدأ رحلاتك المجدولة في أيام أخرى — تنقّل بين الأيام من الأعلى أو أضف رحلة جديدة.'
                                          : 'لا توجد رحلات مجدولة في هذا التاريخ. جرّب يوماً آخر أو أضف رحلة جديدة.',
                                      icon: Icons.directions_bus_outlined,
                                    ),
                                    FilledButton.icon(
                                      onPressed: _addTrip,
                                      icon: const Icon(Icons.add_rounded, size: 20),
                                      label: const Text('إضافة رحلة'),
                                    ),
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _TripStats(trips: trips, isToday: _isToday),
                                  const SizedBox(height: 14),
                                  SectionCard(
                                    title: _isToday
                                        ? 'رحلات اليوم (${trips.length})'
                                        : 'رحلات $dateLabel (${trips.length})',
                                    hint: _isToday
                                        ? 'تاريخ اليوم: ${riyadhToday()}'
                                        : 'اليوم المختار: $dateLabel',
                                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
                                    child: Column(
                                      children: [
                                        for (var i = 0; i < trips.length; i++) ...[
                                          if (i > 0) const Divider(),
                                          TripTile(trip: trips[i]),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DateStrip extends StatelessWidget {
  const _DateStrip({
    required this.today,
    required this.selected,
    required this.onSelect,
    required this.onPickDate,
  });

  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onPickDate;

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final dates = <DateTime>[
      for (var i = 0; i < 7; i++) today.add(Duration(days: i)),
    ];
    if (selected.isAfter(today) && !dates.any((d) => _sameDay(d, selected))) {
      dates.add(selected);
    }
    final tomorrow = today.add(const Duration(days: 1));

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final date in dates) ...[
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: _DateChip(
                label: _sameDay(date, today)
                    ? 'اليوم'
                    : (_sameDay(date, tomorrow) ? 'غداً' : _kWeekdayNames[date.weekday]),
                dateText: '${date.day}/${date.month}',
                selected: _sameDay(date, selected),
                onTap: () => onSelect(date),
              ),
            ),
          ],
          IconButton(
            tooltip: 'اختيار تاريخ آخر',
            onPressed: onPickDate,
            icon: const Icon(Icons.calendar_month_rounded),
          ),
        ],
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({
    required this.label,
    required this.dateText,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String dateText;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.primary,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      label: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.onSurface,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            dateText,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: selected ? Colors.white70 : AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TripStats extends StatelessWidget {
  const _TripStats({required this.trips, required this.isToday});

  final List<TodayTrip> trips;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final late = trips.where((t) => t.startedLate).length;
    final completed = trips.where((t) => t.status == 'completed').length;
    return ResponsiveGrid(
      minItemWidth: 210,
      children: [
        StatCard(
          label: isToday ? 'رحلات اليوم' : 'رحلات اليوم المختار',
          value: '${trips.length}',
          sub: 'مجدولة في هذا اليوم',
          icon: Icons.directions_bus_filled_rounded,
          tone: AppColors.primary,
        ),
        StatCard(
          label: 'الرحلات المتأخرة',
          value: '$late',
          sub: late > 0 ? 'تحتاج متابعة' : 'لا رحلات متأخرة',
          icon: Icons.warning_amber_rounded,
          tone: late > 0 ? AppColors.warning : AppColors.success,
        ),
        StatCard(
          label: 'المكتملة',
          value: '$completed',
          sub: 'من أصل ${trips.length}',
          icon: Icons.task_alt_rounded,
          tone: AppColors.success,
        ),
      ],
    );
  }
}
