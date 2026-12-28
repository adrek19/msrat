import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';

/// نتيجة تعديل الرحلة: رسالة النجاح + تاريخ الرحلة بعد التعديل.
class EditTripResult {
  const EditTripResult({required this.message, required this.date});

  final String message;
  final String date;
}

/// نافذة تعديل رحلة مجدولة: التاريخ، وقت الانطلاق، الاتجاه، السائق، الحافلة.
Future<EditTripResult?> showEditTripDialog(
  BuildContext context,
  ManagerRepository repository,
  TodayTrip trip,
) {
  return showDialog<EditTripResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _EditTripDialog(repository: repository, trip: trip),
  );
}

/// نافذة تعديل جميع أيام (رحلات) مسار محدد: وقت الانطلاق، الاتجاه، السائق، الحافلة
/// مع بقاء تاريخ كل رحلة كما هو.
Future<EditTripResult?> showBulkEditTripsDialog(
  BuildContext context,
  ManagerRepository repository,
  TodayTrip representative, {
  required String routeId,
  required String fromDirection,
  required List<TodayTrip> trips,
}) {
  return showDialog<EditTripResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _EditTripDialog(
      repository: repository,
      trip: representative,
      bulkRouteId: routeId,
      bulkFromDirection: fromDirection,
      bulkTrips: trips,
    ),
  );
}

class _EditTripDialog extends StatefulWidget {
  const _EditTripDialog({
    required this.repository,
    required this.trip,
    this.bulkRouteId,
    this.bulkFromDirection,
    this.bulkTrips,
  });

  final ManagerRepository repository;
  final TodayTrip trip;
  final String? bulkRouteId;
  final String? bulkFromDirection;
  final List<TodayTrip>? bulkTrips;

  @override
  State<_EditTripDialog> createState() => _EditTripDialogState();
}

class _EditTripDialogState extends State<_EditTripDialog> {
  late Future<TripOptions> _optionsFuture;
  late DateTime _date;
  late TimeOfDay _time;
  late String _direction;
  String? _driverId;
  String? _vehicleId;
  bool _submitting = false;
  String? _error;

  TodayTrip get _trip => widget.trip;

  bool get _bulk => widget.bulkRouteId != null;

  int get _targetCount => _bulk ? (widget.bulkTrips?.length ?? 0) : 1;

  int get _maxSubscribers {
    if (!_bulk) return _trip.subscribersCount;
    var max = 0;
    for (final t in widget.bulkTrips ?? const <TodayTrip>[]) {
      if (t.subscribersCount > max) max = t.subscribersCount;
    }
    return max;
  }

  @override
  void initState() {
    super.initState();
    final today = _todayDate;
    final parsed = DateTime.tryParse(_trip.tripDate);
    _date = parsed == null ? today : _normalizeDay(parsed);
    if (_date.isBefore(today)) _date = today;
    _time = _parseTime(_trip.startTime);
    _direction = _trip.direction == 'return' ? 'return' : 'go';
    if (!_trip.directionAllowed(_direction)) {
      _direction = _trip.routeDirection == 'return' ? 'return' : 'go';
    }
    _driverId = _trip.driverId.isEmpty ? null : _trip.driverId;
    _vehicleId = _trip.vehicleId.isEmpty ? null : _trip.vehicleId;
    _optionsFuture = widget.repository.tripOptions();
  }

  DateTime get _todayDate => _normalizeDay(DateTime.tryParse(riyadhToday()) ?? DateTime.now());

  static DateTime _normalizeDay(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _fmtDate(DateTime d) =>
      '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';

  static String _fmtTime(TimeOfDay t) => '${twoDigits(t.hour)}:${twoDigits(t.minute)}';

  static String _dateLabel(DateTime d) => formatDate(_fmtDate(d));

  static TimeOfDay _parseTime(String raw) {
    final parts = raw.split(':');
    final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 7 : 7;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }

  void _reloadOptions() {
    setState(() {
      _optionsFuture = widget.repository.tripOptions();
    });
  }

  Future<void> _pickDate() async {
    final today = _todayDate;
    final last = today.add(const Duration(days: 90));
    var initial = _date.isBefore(today) ? today : _date;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: last,
      locale: const Locale('ar'),
    );
    if (picked != null && mounted) {
      setState(() {
        _date = _normalizeDay(picked);
        _error = null;
      });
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
      setState(() {
        _time = picked;
        _error = null;
      });
    }
  }

  List<TripDriverOption> _drivers(TripOptions options) {
    final list = [...options.drivers];
    final currentId = _trip.driverId;
    if (currentId.isNotEmpty && !list.any((d) => d.id == currentId)) {
      list.insert(
        0,
        TripDriverOption(
          id: currentId,
          name: _trip.driverName.isEmpty ? 'السائق الحالي' : _trip.driverName,
          phone: _trip.driverPhone,
          driverNumber: '',
          scope: '',
        ),
      );
    }
    return list;
  }

  List<TripVehicleOption> _vehicles(TripOptions options) {
    final list = [...options.vehicles];
    final currentId = _trip.vehicleId;
    if (currentId.isNotEmpty && !list.any((v) => v.id == currentId)) {
      list.insert(
        0,
        TripVehicleOption(
          id: currentId,
          name: _trip.vehicleName.isEmpty ? 'الحافلة الحالية' : _trip.vehicleName,
          plateNumber: _trip.plateNumber,
          vehicleType: '',
          capacity: _trip.capacity,
          status: 'active',
          approvalStatus: 'registered',
        ),
      );
    }
    return list;
  }

  bool _canSave() {
    if (_driverId == null || _vehicleId == null) return false;
    if (!_bulk && _date.isBefore(_todayDate)) return false;
    return true;
  }

  Future<void> _submit(TripOptions options) async {
    final driverId = _driverId;
    final vehicleId = _vehicleId;
    if (!_canSave() || driverId == null || vehicleId == null) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final Map<String, dynamic> res;
      if (_bulk) {
        res = await widget.repository.bulkUpdateTrips(
          routeId: widget.bulkRouteId!,
          fromDirection: widget.bulkFromDirection!,
          direction: _direction,
          startTime: _fmtTime(_time),
          driverId: driverId,
          vehicleId: vehicleId,
        );
      } else {
        res = await widget.repository.updateTrip(
          tripId: _trip.id,
          date: _fmtDate(_date),
          startTime: _fmtTime(_time),
          direction: _direction,
          driverId: driverId,
          vehicleId: vehicleId,
        );
      }
      if (!mounted) return;
      final unchanged = res['unchanged'] == true;
      String message;
      if (_bulk) {
        final updated = (res['updated_count'] as num?)?.toInt() ?? 0;
        final skipped = (res['skipped_count'] as num?)?.toInt() ?? 0;
        if (unchanged || updated == 0) {
          message = 'لم يتم تغيير أي بيانات على رحلات المسار.';
        } else {
          message = 'تم تحديث $updated رحلة على المسار الساعة ${_fmtTime(_time)}.';
          if (skipped > 0) {
            message = '$message (تم تخطي $skipped رحلة بدأت أو ملغاة).';
          }
        }
      } else {
        message = unchanged
            ? 'لم يتم تغيير أي بيانات على الرحلة.'
            : 'تم تحديث الرحلة بنجاح — ${_dateLabel(_date)} الساعة ${_fmtTime(_time)}.';
      }
      Navigator.of(context).pop(EditTripResult(
        message: message,
        date: _bulk ? _trip.tripDate : _fmtDate(_date),
      ));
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
        width: 560,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: FutureBuilder<TripOptions>(
            future: _optionsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return _shell(
                  routeTitle: _trip.routeName.isEmpty ? 'الرحلة' : _trip.routeName,
                  content: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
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
              if (snapshot.hasError) {
                return _shell(
                  routeTitle: _trip.routeName.isEmpty ? 'الرحلة' : _trip.routeName,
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
                routeTitle: _trip.routeName.isEmpty ? 'الرحلة' : _trip.routeName,
                content: _content(options),
                footer: _footer(options),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _shell({
    required String routeTitle,
    required Widget content,
    required Widget footer,
  }) {
    final groupName = _trip.groupName.trim();
    final title = _bulk ? 'تعديل جميع أيام المسار' : 'تعديل الرحلة';
    final subtitle = _bulk
        ? '$routeTitle — $_targetCount رحلة قابلة للتعديل'
        : (groupName.isNotEmpty && groupName != routeTitle
            ? '$routeTitle — $groupName'
            : routeTitle);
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
                child: const Icon(
                  Icons.edit_calendar_rounded,
                  color: AppColors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

  Widget _content(TripOptions options) {
    final drivers = _drivers(options);
    final vehicles = _vehicles(options);
    TripVehicleOption? selectedVehicle;
    for (final v in vehicles) {
      if (v.id == _vehicleId) {
        selectedVehicle = v;
        break;
      }
    }
    final subscribers = _maxSubscribers;
    final capacityOk =
        selectedVehicle == null || selectedVehicle.capacity >= subscribers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: Column(
            children: [
              InfoRow(label: 'المسار', value: _trip.routeName.isEmpty ? '—' : _trip.routeName),
              if (_trip.groupName.isNotEmpty) InfoRow(label: 'المجموعة', value: _trip.groupName),
              if (_bulk)
                InfoRow(label: 'عدد الرحلات المشمولة', value: '$_targetCount رحلة')
              else
                InfoRow(label: 'عدد المشتركين', value: '$subscribers مشتركاً'),
              if (_bulk) InfoRow(label: 'أقصى عدد مشتركين', value: '$subscribers مشتركاً'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_bulk)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: _Notice(
              text: 'يبقى تاريخ كل رحلة كما هو — سيتم تطبيق وقت الانطلاق والاتجاه والسائق والحافلة على جميع الأيام.',
              tone: StatusTone.info,
              icon: Icons.event_repeat_rounded,
            ),
          )
        else ...[
          const _FieldLabel('تاريخ الرحلة'),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: _submitting ? null : _pickDate,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(_dateLabel(_date)),
            ),
          ),
          const SizedBox(height: 12),
        ],
        const _FieldLabel('وقت الانطلاق'),
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _submitting ? null : _pickTime,
            icon: const Icon(Icons.schedule_rounded, size: 18),
            label: Text(_fmtTime(_time)),
          ),
        ),
        const SizedBox(height: 12),
        const _FieldLabel('اتجاه الرحلة'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            _directionChip('go', 'ذهاب'),
            _directionChip('return', 'عودة'),
          ],
        ),
        if (!_trip.directionAllowed('go') || !_trip.directionAllowed('return'))
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'اتجاه هذه الرحلة ثابت حسب اتجاه المسار.',
              style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 14),
        const _FieldLabel('السائق'),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _driverId,
          isExpanded: true,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.badge_outlined),
          ),
          hint: const Text('اختر السائق'),
          items: [
            for (final driver in drivers)
              DropdownMenuItem(
                value: driver.id,
                child: Text(
                  [
                    driver.name,
                    if (driver.driverNumber.isNotEmpty) driver.driverNumber,
                    if (driver.phone.isNotEmpty) driver.phone,
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _submitting
              ? null
              : (value) => setState(() {
                    _driverId = value;
                    _error = null;
                  }),
        ),
        const SizedBox(height: 14),
        const _FieldLabel('الحافلة'),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _vehicleId,
          isExpanded: true,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.directions_bus_outlined),
          ),
          hint: const Text('اختر الحافلة'),
          items: [
            for (final vehicle in vehicles)
              DropdownMenuItem(
                value: vehicle.id,
                child: Text(
                  '${vehicle.name} • ${vehicle.plateNumber} • ${vehicle.capacity} مقعداً',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _submitting
              ? null
              : (value) => setState(() {
                    _vehicleId = value;
                    _error = null;
                  }),
        ),
        if (!capacityOk) ...[
          const SizedBox(height: 8),
          _Notice(
            text: _bulk
                ? 'سعة الحافلة المختارة أقل من عدد المشتركين في إحدى الرحلات ($subscribers).'
                : 'سعة الحافلة المختارة أقل من عدد المشتركين في الرحلة ($subscribers).',
            tone: StatusTone.error,
            icon: Icons.warning_amber_rounded,
          ),
        ],
        const SizedBox(height: 12),
        _Notice(
          text: _bulk
              ? 'سيتم إشعار السائق عند حفظ التعديلات. الرحلات التي بدأت أو اكتملت أو أُلغيت لا يمكن تعديلها.'
              : 'سيتم إشعار السائق عند حفظ التعديلات. الرحلات التي بدأت أو اكتملت لا يمكن تعديلها.',
          tone: StatusTone.info,
          icon: Icons.info_outline_rounded,
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          _Notice(text: _error!, tone: StatusTone.error, icon: Icons.error_outline_rounded),
        ],
      ],
    );
  }

  Widget _directionChip(String value, String label) {
    final allowed = _trip.directionAllowed(value);
    final selected = _direction == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (!allowed || _submitting)
          ? null
          : (_) => setState(() {
                _direction = value;
                _error = null;
              }),
      selectedColor: AppColors.primary,
      showCheckmark: false,
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.onSurface,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
    );
  }

  Widget _footer(TripOptions options) {
    final vehicles = _vehicles(options);
    var capacityOk = true;
    for (final v in vehicles) {
      if (v.id == _vehicleId) {
        capacityOk = v.capacity >= _maxSubscribers;
        break;
      }
    }
    final canSave = _canSave() && capacityOk && !_submitting;
    return Row(
      children: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        const Spacer(),
        FilledButton.icon(
          onPressed: canSave ? () => _submit(options) : null,
          icon: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                )
              : const Icon(Icons.save_outlined, size: 19),
          label: Text(
            _submitting
                ? 'جارٍ حفظ التعديلات...'
                : (_bulk ? 'حفظ التعديلات للجميع' : 'حفظ التعديلات'),
          ),
        ),
      ],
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

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.tone, required this.icon});

  final String text;
  final StatusTone tone;
  final IconData icon;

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
