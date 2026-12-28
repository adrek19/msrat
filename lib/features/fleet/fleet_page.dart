import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';

const Map<String, String> _kApprovalLabel = {
  'registered': 'مسجلة',
  'available': 'متاحة',
  'contract_requested': 'مطلوب عقد',
  'under_review': 'قيد المراجعة',
  'approved': 'معتمدة',
  'contracted': 'متعاقد عليها',
  'suspended': 'موقوفة',
  'documents_expired': 'مستندات منتهية',
};

const Map<String, String> _kDriverScopeLabel = {
  'institution': 'سائق جهة',
  'marketplace': 'سائق مستقل',
};

const List<String> _kVehicleStatuses = ['active', 'maintenance', 'inactive', 'retired'];

StatusTone _approvalTone(String status) {
  switch (status) {
    case 'approved':
    case 'contracted':
      return StatusTone.success;
    case 'under_review':
    case 'contract_requested':
      return StatusTone.warning;
    case 'suspended':
    case 'documents_expired':
      return StatusTone.error;
    default:
      return StatusTone.neutral;
  }
}

/// الأسطول: عرض حافلات الجهة وسائقيها مع التفاصيل والصور وإمكانية تحديث الحالة.
class FleetPage extends StatefulWidget {
  const FleetPage({super.key, required this.context_, required this.repository});

  final ManagerContext context_;
  final ManagerRepository repository;

  @override
  State<FleetPage> createState() => _FleetPageState();
}

class _FleetPageState extends State<FleetPage> {
  late Future<FleetData> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.fetchFleet(widget.context_.entityId);
  }

  void _retry() {
    setState(_load);
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {
      // يظهر الخطأ داخل AsyncView.
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openVehicle(VehicleRow vehicle) async {
    final changed = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VehicleSheet(vehicle: vehicle, repository: widget.repository),
    );
    if (!mounted || changed == null) return;
    _showMessage(changed == 'deleted' ? 'تم حذف الحافلة بنجاح.' : 'تم تحديث حالة الحافلة بنجاح.');
    _retry();
  }

  Future<void> _openDriver(DriverRow driver) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DriverSheet(driver: driver, repository: widget.repository),
    );
    if (!mounted || changed != true) return;
    _showMessage('تم تحديث حالة السائق بنجاح.');
    _retry();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<FleetData>(
      future: _future,
      onRetry: _retry,
      builder: (context, data) {
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PageHeading(
                        title: 'الأسطول',
                        subtitle: 'حافلات الجهة وسائقوها — التفاصيل والصور وتحديث الحالة',
                        actions: [
                          IconButton(
                            tooltip: 'تحديث',
                            onPressed: _retry,
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const NoticeBanner(
                        text:
                            'اضغط على أي حافلة أو سائق لعرض التفاصيل والصور وتحديث الحالة. إضافة الحافلات والسائقين وربطهم بالجهة تتم من لوحة التحكم الأم.',
                      ),
                      const SizedBox(height: 14),
                      SectionCard(
                        title: 'الحافلات (${data.vehicles.length})',
                        hint: 'اضغط على أي حافلة لعرض تفاصيلها وصورها وتغيير حالتها',
                        child: data.vehicles.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                                child: EmptyState(
                                  title: 'لا توجد حافلات',
                                  description: 'حافلات جهتك المضافة في اللوحة الأم ستظهر هنا.',
                                  icon: Icons.garage_outlined,
                                ),
                              )
                            : Column(
                                children: [
                                  for (var i = 0; i < data.vehicles.length; i++) ...[
                                    if (i > 0) const Divider(),
                                    _VehicleCard(
                                      vehicle: data.vehicles[i],
                                      onTap: () => _openVehicle(data.vehicles[i]),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                      const SizedBox(height: 14),
                      SectionCard(
                        title: 'السائقون (${data.drivers.length})',
                        hint: 'اضغط على أي سائق لعرض معلوماته وصورته وتفعيله أو إيقافه',
                        child: data.drivers.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                                child: EmptyState(
                                  title: 'لا يوجد سائقون',
                                  description: 'سائقو جهتك المرتبطون بها في اللوحة الأم سيظهرون هنا.',
                                  icon: Icons.badge_outlined,
                                ),
                              )
                            : Column(
                                children: [
                                  for (var i = 0; i < data.drivers.length; i++) ...[
                                    if (i > 0) const Divider(),
                                    _DriverCard(
                                      driver: data.drivers[i],
                                      onTap: () => _openDriver(data.drivers[i]),
                                    ),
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
    );
  }
}

// ── بطاقات القائمة ────────────────────────────────────────────────────────────

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.vehicle, required this.onTap});

  final VehicleRow vehicle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final typeLabel = vehicle.vehicleType == null
        ? null
        : statusLabel(kVehicleTypeLabel, vehicle.vehicleType, fallback: vehicle.vehicleType!);
    final details = <String>[
      'اللوحة: ${vehicle.plateNumber}',
      if (typeLabel != null) typeLabel,
      'السعة: ${vehicle.capacity}',
      if (vehicle.model != null && vehicle.model!.isNotEmpty) vehicle.model!,
      if (vehicle.year != null) '${vehicle.year}',
    ];
    final cover = vehicle.coverImageUrl;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: SizedBox(
                  width: 54,
                  height: 54,
                  child: cover != null
                      ? Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const _VehicleFallbackIcon(),
                        )
                      : const _VehicleFallbackIcon(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle.name,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      details.join(' • '),
                      style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
                    ),
                    if (vehicle.images.isNotEmpty || vehicle.upcomingTrips > 0) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 10,
                        runSpacing: 3,
                        children: [
                          if (vehicle.images.isNotEmpty)
                            _Meta(
                              icon: Icons.photo_library_outlined,
                              text: '${vehicle.images.length} صورة',
                            ),
                          if (vehicle.upcomingTrips > 0)
                            _Meta(
                              icon: Icons.event_repeat_rounded,
                              text: '${vehicle.upcomingTrips} رحلة قادمة',
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  StatusChip(
                    label: statusLabel(kVehicleStatusLabel, vehicle.status),
                    tone: vehicleTone(vehicle.status),
                  ),
                  if (vehicle.approvalStatus != 'approved' &&
                      vehicle.approvalStatus != 'contracted') ...[
                    const SizedBox(height: 4),
                    StatusChip(
                      label: statusLabel(_kApprovalLabel, vehicle.approvalStatus),
                      tone: _approvalTone(vehicle.approvalStatus),
                    ),
                  ],
                ],
              ),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_left_rounded, color: AppColors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _VehicleFallbackIcon extends StatelessWidget {
  const _VehicleFallbackIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.primarySoft,
      child: const Icon(Icons.directions_bus_filled_rounded, color: AppColors.primary),
    );
  }
}

class _DriverCard extends StatelessWidget {
  const _DriverCard({required this.driver, required this.onTap});

  final DriverRow driver;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scopeLabel = _kDriverScopeLabel[driver.scope] ?? '';
    final details = <String>[
      if (driver.phone.isNotEmpty) driver.phone,
      if (driver.driverNumber != null && driver.driverNumber!.isNotEmpty)
        'رقم السائق: ${driver.driverNumber}',
      if (scopeLabel.isNotEmpty) scopeLabel,
    ];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Row(
            children: [
              _DriverAvatar(avatarUrl: driver.avatarUrl, name: driver.fullName, radius: 25),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      driver.fullName,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        details.join(' • '),
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
                      ),
                    ],
                    if (driver.upcomingTrips > 0) ...[
                      const SizedBox(height: 4),
                      _Meta(
                        icon: Icons.event_repeat_rounded,
                        text: '${driver.upcomingTrips} رحلة قادمة',
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                label: driver.isActive ? 'نشط' : 'موقوف',
                tone: driver.isActive ? StatusTone.success : StatusTone.error,
              ),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_left_rounded, color: AppColors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _DriverAvatar extends StatelessWidget {
  const _DriverAvatar({required this.avatarUrl, required this.name, required this.radius});

  final String? avatarUrl;
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '؟' : name.trim()[0];
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.accentSoft,
      child: Text(
        initial,
        style: TextStyle(
          color: AppColors.accent,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.72,
        ),
      ),
    );
    final url = avatarUrl;
    if (url == null || url.isEmpty) return fallback;
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    const c = AppColors.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: c),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(color: c, fontSize: 12)),
      ],
    );
  }
}

// ── ورقة تفاصيل الحافلة ───────────────────────────────────────────────────────

class _VehicleSheet extends StatefulWidget {
  const _VehicleSheet({required this.vehicle, required this.repository});

  final VehicleRow vehicle;
  final ManagerRepository repository;

  @override
  State<_VehicleSheet> createState() => _VehicleSheetState();
}

class _VehicleSheetState extends State<_VehicleSheet> {
  final PageController _pageCtrl = PageController();
  late String _selectedStatus;
  int _page = 0;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.vehicle.status;
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.updateVehicleStatus(widget.vehicle.id, _selectedStatus);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _delete() async {
    final v = widget.vehicle;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الحافلة'),
        content: Text(
          'سيتم حذف الحافلة (${v.name} — ${v.plateNumber}) نهائياً مع صورها ومستنداتها. لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف نهائياً'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.deleteVehicle(widget.vehicle.id);
      if (!mounted) return;
      Navigator.of(context).pop('deleted');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = friendlyError(e);
      });
    }
  }

  void _openImage(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                child: Center(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Center(
                      child: Text(
                        'تعذّر عرض الصورة',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    final images = v.images.where((e) => e.url != null && e.url!.isNotEmpty).toList();
    final typeLabel = v.vehicleType == null
        ? null
        : statusLabel(kVehicleTypeLabel, v.vehicleType, fallback: v.vehicleType!);
    final changed = _selectedStatus != v.status;
    final blocksDeactivation = v.upcomingTrips > 0 && _selectedStatus != 'active';

    return _SheetShell(
      header: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.directions_bus_filled_rounded, color: AppColors.primary, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v.name,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  'اللوحة: ${v.plateNumber}',
                  style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
                ),
              ],
            ),
          ),
          StatusChip(
            label: statusLabel(kVehicleStatusLabel, v.status),
            tone: vehicleTone(v.status),
          ),
          IconButton(
            tooltip: 'إغلاق',
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── صور الحافلة ──
          _SectionTitle('صور الحافلة (${images.length})'),
          if (images.isEmpty)
            Container(
              height: 150,
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.outlineVariant),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.image_not_supported_outlined, size: 38, color: AppColors.onSurfaceVariant),
                  SizedBox(height: 8),
                  Text(
                    'لا توجد صور لهذه الحافلة',
                    style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13),
                  ),
                ],
              ),
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 230,
                child: PageView.builder(
                  controller: _pageCtrl,
                  itemCount: images.length,
                  onPageChanged: (index) => setState(() => _page = index),
                  itemBuilder: (context, index) {
                    final url = images[index].url!;
                    return GestureDetector(
                      onTap: () => _openImage(url),
                      child: Image.network(
                        url,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          return const Center(child: CircularProgressIndicator());
                        },
                        errorBuilder: (_, __, ___) => Container(
                          color: AppColors.background,
                          child: const Center(
                            child: Icon(Icons.broken_image_outlined, size: 42, color: AppColors.onSurfaceVariant),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  tooltip: 'السابقة',
                  onPressed: _page > 0
                      ? () => _pageCtrl.previousPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                Expanded(
                  child: Text(
                    'صورة ${_page + 1} من ${images.length} — اضغط على الصورة لعرضها بالحجم الكامل',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
                  ),
                ),
                IconButton(
                  tooltip: 'التالية',
                  onPressed: _page < images.length - 1
                      ? () => _pageCtrl.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut)
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          // ── معلومات الحافلة ──
          const _SectionTitle('معلومات الحافلة'),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.outlineVariant),
            ),
            child: Column(
              children: [
                InfoRow(label: 'الاسم', value: v.name),
                InfoRow(label: 'اللوحة', value: v.plateNumber, ltr: true),
                if (typeLabel != null) InfoRow(label: 'النوع', value: typeLabel),
                if (v.color.isNotEmpty) InfoRow(label: 'اللون', value: v.color),
                InfoRow(label: 'السعة', value: '${v.capacity} مقعداً'),
                if (v.manufacturer.isNotEmpty) InfoRow(label: 'الشركة المصنعة', value: v.manufacturer),
                if (v.model != null && v.model!.isNotEmpty) InfoRow(label: 'الموديل', value: v.model!),
                if (v.year != null) InfoRow(label: 'سنة الصنع', value: '${v.year}'),
                InfoRow(
                  label: 'حالة الاعتماد',
                  value: statusLabel(_kApprovalLabel, v.approvalStatus, fallback: v.approvalStatus),
                ),
                if (v.chassisNumber.isNotEmpty)
                  InfoRow(label: 'رقم الهيكل', value: v.chassisNumber, ltr: true),
                if (v.notes.isNotEmpty) InfoRow(label: 'ملاحظات', value: v.notes),
                InfoRow(label: 'الرحلات القادمة', value: '${v.upcomingTrips}'),
                InfoRow(label: 'تاريخ الإضافة', value: formatDate(v.createdAt)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // ── تغيير الحالة ──
          const _SectionTitle('تغيير حالة الحافلة'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final status in _kVehicleStatuses)
                ChoiceChip(
                  label: Text(statusLabel(kVehicleStatusLabel, status)),
                  selected: _selectedStatus == status,
                  onSelected: _submitting
                      ? null
                      : (_) => setState(() {
                            _selectedStatus = status;
                            _error = null;
                          }),
                  selectedColor: AppColors.primary,
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    color: _selectedStatus == status ? Colors.white : AppColors.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
          if (blocksDeactivation) ...[
            const SizedBox(height: 10),
            _NoticeBox(
              text:
                  'لدى هذه الحافلة ${v.upcomingTrips} رحلة مجدولة قادمة. لا يمكن تغيير حالتها إلى غير نشطة قبل إلغاء الرحلات أو إعادة جدولتها.',
              tone: StatusTone.warning,
              icon: Icons.warning_amber_rounded,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            _ErrorBox(_error!),
          ],
        ],
      ),
      footer: Row(
        children: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('إغلاق'),
          ),
          TextButton.icon(
            onPressed: _submitting ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            icon: const Icon(Icons.delete_outline_rounded, size: 19),
            label: const Text('حذف'),
          ),
          const Spacer(),
          FilledButton.icon(
            onPressed: changed && !_submitting ? _save : null,
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Icon(Icons.save_outlined, size: 19),
            label: Text(_submitting ? 'جارٍ الحفظ...' : 'حفظ الحالة'),
          ),
        ],
      ),
    );
  }
}

// ── ورقة تفاصيل السائق ────────────────────────────────────────────────────────

class _DriverSheet extends StatefulWidget {
  const _DriverSheet({required this.driver, required this.repository});

  final DriverRow driver;
  final ManagerRepository repository;

  @override
  State<_DriverSheet> createState() => _DriverSheetState();
}

class _DriverSheetState extends State<_DriverSheet> {
  bool _submitting = false;
  String? _error;

  Future<void> _toggle(bool activate) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(activate ? 'تفعيل السائق' : 'إيقاف السائق'),
        content: Text(
          activate
              ? 'هل تريد إعادة تفعيل حساب «${widget.driver.fullName}»؟ سيتمكن من استلام الرحلات مرة أخرى.'
              : 'هل تريد إيقاف حساب «${widget.driver.fullName}»؟ لن يتمكن من الدخول أو استلام الرحلات حتى تتم إعادة تفعيله.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: activate ? null : FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(activate ? 'تفعيل' : 'إيقاف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.setDriverActive(widget.driver.id, activate);
      if (!mounted) return;
      Navigator.of(context).pop(true);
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
    final d = widget.driver;
    final scopeLabel = _kDriverScopeLabel[d.scope] ?? '';
    final blocked = d.isActive && d.upcomingTrips > 0;

    return _SheetShell(
      header: Row(
        children: [
          _DriverAvatar(avatarUrl: d.avatarUrl, name: d.fullName, radius: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.fullName,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  d.driverNumber != null && d.driverNumber!.isNotEmpty
                      ? 'رقم السائق: ${d.driverNumber}'
                      : 'سائق',
                  style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
                ),
              ],
            ),
          ),
          StatusChip(
            label: d.isActive ? 'نشط' : 'موقوف',
            tone: d.isActive ? StatusTone.success : StatusTone.error,
          ),
          IconButton(
            tooltip: 'إغلاق',
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (d.avatarUrl != null && d.avatarUrl!.isNotEmpty) ...[
            Center(
              child: GestureDetector(
                onTap: () => _openImage(context, d.avatarUrl!),
                child: _DriverAvatar(avatarUrl: d.avatarUrl, name: d.fullName, radius: 52),
              ),
            ),
            const SizedBox(height: 8),
            const Center(
              child: Text(
                'اضغط على الصورة لعرضها بالحجم الكامل',
                style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11.5),
              ),
            ),
            const SizedBox(height: 16),
          ],
          const _SectionTitle('معلومات السائق'),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.outlineVariant),
            ),
            child: Column(
              children: [
                InfoRow(label: 'الاسم', value: d.fullName),
                InfoRow(label: 'رقم الجوال', value: d.phone.isEmpty ? '—' : d.phone, ltr: true),
                if (d.driverNumber != null && d.driverNumber!.isNotEmpty)
                  InfoRow(label: 'رقم السائق', value: d.driverNumber!, ltr: true),
                if (d.licenseNumber.isNotEmpty)
                  InfoRow(label: 'رقم الرخصة', value: d.licenseNumber, ltr: true),
                if (scopeLabel.isNotEmpty) InfoRow(label: 'نوع السائق', value: scopeLabel),
                InfoRow(label: 'الحالة', value: d.isActive ? 'نشط' : 'موقوف'),
                InfoRow(label: 'الرحلات القادمة', value: '${d.upcomingTrips}'),
                InfoRow(label: 'تاريخ الإضافة', value: formatDate(d.createdAt)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (blocked) ...[
            _NoticeBox(
              text:
                  'لدى السائق ${d.upcomingTrips} رحلة مجدولة قادمة. لا يمكن إيقافه قبل إلغاء الرحلات أو إعادة جدولتها.',
              tone: StatusTone.warning,
              icon: Icons.warning_amber_rounded,
            ),
            const SizedBox(height: 10),
          ],
          if (!d.isActive) ...[
            const _NoticeBox(
              text: 'حساب السائق موقوف حالياً — يمكنك إعادة تفعيله ليعود للعمل واستلام الرحلات.',
              tone: StatusTone.info,
              icon: Icons.info_outline_rounded,
            ),
            const SizedBox(height: 10),
          ],
          if (_error != null) _ErrorBox(_error!),
        ],
      ),
      footer: Row(
        children: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('إغلاق'),
          ),
          const Spacer(),
          if (d.isActive)
            OutlinedButton.icon(
              onPressed: blocked || _submitting ? null : () => _toggle(false),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
              ),
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.error),
                    )
                  : const Icon(Icons.pause_circle_outline_rounded, size: 19),
              label: Text(_submitting ? 'جارٍ التنفيذ...' : 'إيقاف السائق'),
            )
          else
            FilledButton.icon(
              onPressed: _submitting ? null : () => _toggle(true),
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  : const Icon(Icons.play_circle_outline_rounded, size: 19),
              label: Text(_submitting ? 'جارٍ التنفيذ...' : 'تفعيل السائق'),
            ),
        ],
      ),
    );
  }

  void _openImage(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                child: Center(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Center(
                      child: Text(
                        'تعذّر عرض الصورة',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── عناصر مشتركة للأوراق ──────────────────────────────────────────────────────

class _SheetShell extends StatelessWidget {
  const _SheetShell({required this.header, required this.content, required this.footer});

  final Widget header;
  final Widget content;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.92;
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 720, maxHeight: maxHeight),
        child: Material(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  color: AppColors.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 12),
                child: header,
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: content,
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: footer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
    );
  }
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({
    required this.text,
    this.tone = StatusTone.info,
    this.icon = Icons.info_outline_rounded,
  });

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

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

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
