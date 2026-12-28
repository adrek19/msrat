import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/trip_tile.dart';

/// الرئيسية: شعار الجهة واسمها، 7 مؤشرات، آخر النشاط، ورحلات اليوم.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.context_, required this.repository});

  final ManagerContext context_;
  final ManagerRepository repository;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<HomeData> _future;
  late Future<EntityInfo?> _entityFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.fetchHome(widget.context_.entityId);
    _entityFuture = widget.repository.fetchEntityInfo(widget.context_.entityId);
  }

  void _reload() {
    setState(() {
      _load();
    });
  }

  Future<void> _refresh() async {
    _reload();
    try {
      await _future;
    } catch (_) {
      // الخطأ يُعرض داخل AsyncView.
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctx = widget.context_;
    final greeting = ctx.managerName.isEmpty ? '' : 'أهلاً، ${ctx.managerName} — ';

    return AsyncView<HomeData>(
      future: _future,
      onRetry: _reload,
      builder: (context, data) {
        final stats = data.stats;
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
                        title: 'الرئيسية',
                        subtitle: '$greeting${ctx.entityName}',
                      ),
                      const SizedBox(height: 10),
                      FutureBuilder<EntityInfo?>(
                        future: _entityFuture,
                        builder: (context, snap) {
                          final info = snap.data;
                          if (info == null) return const SizedBox.shrink();
                          return _EntityBanner(info: info, repository: widget.repository);
                        },
                      ),
                      const SizedBox(height: 14),
                      ResponsiveGrid(
                        children: [
                          StatCard(
                            label: 'عملائي',
                            value: '${stats.clients}',
                            sub: 'أولياء أمور ومؤسسات جهتك',
                            icon: Icons.people_alt_rounded,
                            tone: AppColors.info,
                          ),
                          StatCard(
                            label: 'الاشتراكات النشطة',
                            value: '${stats.activeSubscriptions}',
                            sub: 'اشتراكات عملاء جهتك',
                            icon: Icons.verified_rounded,
                            tone: AppColors.success,
                          ),
                          StatCard(
                            label: 'رحلات اليوم',
                            value: '${stats.tripsToday}',
                            sub: stats.lateTrips > 0
                                ? 'المتأخرة منها: ${stats.lateTrips}'
                                : 'لا رحلات متأخرة',
                            icon: Icons.directions_bus_filled_rounded,
                            tone: stats.lateTrips > 0 ? AppColors.warning : AppColors.accent,
                          ),
                          StatCard(
                            label: 'فواتير غير مدفوعة',
                            value: '${stats.unpaidInvoices}',
                            sub: formatMoney(stats.unpaidInvoicesTotal),
                            icon: Icons.receipt_long_rounded,
                            tone: AppColors.error,
                          ),
                          StatCard(
                            label: 'فواتير متأخرة',
                            value: '${stats.overdueInvoices}',
                            sub: stats.overdueInvoices > 0 ? 'تجاوزت تاريخ الاستحقاق' : 'لا يوجد تأخير',
                            icon: Icons.schedule_rounded,
                            tone: stats.overdueInvoices > 0 ? AppColors.error : AppColors.success,
                          ),
                          StatCard(
                            label: 'اشتراكات تحت المراجعة',
                            value: '${stats.pendingSubscriptionRequests}',
                            sub: 'بانتظار اعتماد اللوحة الأم',
                            icon: Icons.hourglass_top_rounded,
                            tone: AppColors.warning,
                          ),
                          StatCard(
                            label: 'شكاوى مفتوحة',
                            value: '${stats.openComplaints}',
                            sub: stats.openComplaints > 0 ? 'بحاجة للرد' : 'لا شكاوى مفتوحة',
                            icon: Icons.report_problem_rounded,
                            tone: stats.openComplaints > 0 ? AppColors.error : AppColors.success,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SectionCard(
                        title: 'رحلات اليوم',
                        hint: 'رحلات عملاء جهتك المجدولة اليوم (${riyadhToday()})',
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
                        child: data.trips.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 18),
                                child: EmptyState(
                                  title: 'لا توجد رحلات اليوم',
                                  description: 'ستظهر هنا رحلات عملاء جهتك فور جدولتها في اللوحة الأم.',
                                  icon: Icons.directions_bus_outlined,
                                ),
                              )
                            : Column(
                                children: [
                                  for (var i = 0; i < data.trips.length; i++) ...[
                                    if (i > 0) const Divider(),
                                    TripTile(trip: data.trips[i]),
                                  ],
                                ],
                              ),
                      ),
                      const SizedBox(height: 14),
                      SectionCard(
                        title: 'آخر النشاط',
                        hint: 'آخر الإشعارات المرسلة لعملاء جهتك وسائقيها',
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
                        child: data.recentActivity.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 18),
                                child: EmptyState(
                                  title: 'لا يوجد نشاط حديث',
                                  icon: Icons.notifications_none_rounded,
                                ),
                              )
                            : Column(
                                children: [
                                  for (var i = 0; i < data.recentActivity.length; i++) ...[
                                    if (i > 0) const Divider(height: 18),
                                    _ActivityTile(item: data.recentActivity[i]),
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

/// شريط علوي يعرض شعار الجهة واسمها التجاري إن وُجدا (من إعدادات المؤسسة).
class _EntityBanner extends StatelessWidget {
  const _EntityBanner({required this.info, required this.repository});

  final EntityInfo info;
  final ManagerRepository repository;

  @override
  Widget build(BuildContext context) {
    if (info.logoPath == null && (info.brandNameAr == null || info.brandNameAr!.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Row(
        children: [
          if (info.logoPath != null)
            FutureBuilder(
              future: repository.downloadEntityAsset(info.logoPath),
              builder: (context, snap) {
                final bytes = snap.data;
                if (bytes == null) return const SizedBox(width: 36, height: 36);
                return ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(bytes, width: 36, height: 36, fit: BoxFit.contain),
                );
              },
            ),
          if (info.logoPath != null) const SizedBox(width: 10),
          Text(
            info.displayName,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
          ),
        ],
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.item});

  final ActivityItem item;

  IconData get _icon {
    switch (item.type) {
      case 'trip':
        return Icons.directions_bus_filled_rounded;
      case 'invoice':
        return Icons.receipt_long_rounded;
      case 'complaint':
        return Icons.report_problem_rounded;
      case 'subscription':
        return Icons.verified_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(_icon, size: 17, color: AppColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              if (item.body.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  item.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5, height: 1.4),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatDateTime(item.createdAt),
          style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11),
        ),
      ],
    );
  }
}
