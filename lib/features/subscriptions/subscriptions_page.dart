import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../requests/subscription_detail_page.dart';

/// اشتراكات عملاء الجهة (طلبات واشتراكات) مع تصفية وترقيم وفتح تفاصيل كل اشتراك
/// لإدارته: قبول/رفض الطلبات، مراجعة الفواتير، وتفعيل الاشتراكات.
class SubscriptionsPage extends StatefulWidget {
  const SubscriptionsPage({super.key, required this.repository});

  final ManagerRepository repository;

  @override
  State<SubscriptionsPage> createState() => _SubscriptionsPageState();
}

class _SubscriptionsPageState extends State<SubscriptionsPage> {
  String? _status; // null = الكل
  int _page = 1;
  late Future<SubscriptionPage> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.listSubscriptions(page: _page, status: _status);
  }

  void _selectStatus(String? status) {
    if (_status == status) return;
    setState(() {
      _status = status;
      _page = 1;
      _load();
    });
  }

  void _goToPage(int page) {
    setState(() {
      _page = page;
      _load();
    });
  }

  void _retry() {
    setState(_load);
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {
      // يظهر الخطأ في AsyncView.
    }
  }

  Future<void> _openSubscription(SubscriptionRow row) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SubscriptionDetailPage(
          subscriptionId: row.id,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted) _retry();
  }

  @override
  Widget build(BuildContext context) {
    final filters = <String?>[null, ...ManagerRepository.subscriptionStatuses];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeading(
                    title: 'الاشتراكات',
                    subtitle: 'اشتراكات عملاء جهتك وطلباتهم الجديدة',
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final status in filters) ...[
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ChoiceChip(
                              label: Text(
                                status == null
                                    ? 'الكل'
                                    : statusLabel(kSubscriptionStatusLabel, status),
                              ),
                              selected: _status == status,
                              onSelected: (_) => _selectStatus(status),
                              selectedColor: AppColors.primary,
                              labelStyle: TextStyle(
                                color: _status == status ? Colors.white : AppColors.onSurface,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                              showCheckmark: false,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: AsyncView<SubscriptionPage>(
            future: _future,
            onRetry: _retry,
            builder: (context, page) {
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1180),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (page.rows.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 24),
                                child: EmptyState(
                                  title: 'لا توجد اشتراكات',
                                  description: 'اشتراكات عملاء جهتك ستظهر هنا حسب الحالة التي تختارها.',
                                  icon: Icons.receipt_long_outlined,
                                ),
                              )
                            else ...[
                              for (final row in page.rows) ...[
                                _SubscriptionCard(
                                  row: row,
                                  onTap: () => _openSubscription(row),
                                ),
                                const SizedBox(height: 10),
                              ],
                              const SizedBox(height: 6),
                              _SubPager(
                                page: page.page,
                                totalPages: page.totalPages,
                                total: page.total,
                                onPrev: page.page > 1 ? () => _goToPage(page.page - 1) : null,
                                onNext: page.page < page.totalPages
                                    ? () => _goToPage(page.page + 1)
                                    : null,
                              ),
                            ],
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

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({required this.row, required this.onTap});

  final SubscriptionRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final typeLabel = row.tripType == null
        ? null
        : statusLabel(kTripTypeLabel, row.tripType, fallback: row.tripType!);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      row.subscriberName,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                    label: statusLabel(kSubscriptionStatusLabel, row.status),
                    tone: subscriptionTone(row.status),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _Fact(icon: Icons.person_outline_rounded, text: 'العميل: ${row.clientName}'),
                  if (row.customerAccountType != null)
                    _Fact(
                      icon: Icons.badge_outlined,
                      text: statusLabel(
                        kAccountTypeLabel,
                        row.customerAccountType,
                        fallback: row.customerAccountType!,
                      ),
                    ),
                  if (row.childName != null)
                    _Fact(icon: Icons.child_care_rounded, text: 'الابن: ${row.childName}'),
                  if (row.periodName != null)
                    _Fact(icon: Icons.calendar_view_month_rounded, text: 'الدورة: ${row.periodName}'),
                  if (typeLabel != null)
                    _Fact(icon: Icons.route_outlined, text: 'النوع: $typeLabel'),
                  _Fact(
                    icon: Icons.calendar_today_outlined,
                    text: 'الطلب: ${formatDate(row.createdAt)}',
                  ),
                  if (row.startDate != null || row.endDate != null)
                    _Fact(
                      icon: Icons.event_available_outlined,
                      text:
                          'الفترة: ${row.startDate == null ? '—' : row.startDate!.substring(0, 10)} ← ${row.endDate == null ? '—' : row.endDate!.substring(0, 10)}',
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'عرض التفاصيل',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_left_rounded, color: AppColors.primary, size: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.onSurfaceVariant),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
        ),
      ],
    );
  }
}

class _SubPager extends StatelessWidget {
  const _SubPager({
    required this.page,
    required this.totalPages,
    required this.total,
    this.onPrev,
    this.onNext,
  });

  final int page;
  final int totalPages;
  final int total;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'صفحة $page من $totalPages • الإجمالي: $total',
          style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13),
        ),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: onPrev,
              icon: const Icon(Icons.chevron_right_rounded, size: 20),
              label: const Text('السابق'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: onNext,
              icon: const Icon(Icons.chevron_left_rounded, size: 20),
              label: const Text('التالي'),
            ),
          ],
        ),
      ],
    );
  }
}
