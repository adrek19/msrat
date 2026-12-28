import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import 'decision_dialogs.dart';
import 'invoice_detail_page.dart';

/// تفاصيل طلب اشتراك/اشتراك واحد ضمن جهة المدير:
/// كل البيانات المتاحة + قرار القبول/الرفض عند كونه قيد المراجعة + فواتيره.
class SubscriptionDetailPage extends StatefulWidget {
  const SubscriptionDetailPage({
    super.key,
    required this.subscriptionId,
    required this.repository,
  });

  final String subscriptionId;
  final ManagerRepository repository;

  @override
  State<SubscriptionDetailPage> createState() => _SubscriptionDetailPageState();
}

class _SubscriptionDetailPageState extends State<SubscriptionDetailPage> {
  late Future<SubscriptionDetail?> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.getSubscriptionDetail(widget.subscriptionId);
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

  Future<void> _approve(SubscriptionDetail detail) async {
    final msg = await showApproveSubscriptionDialog(
      context,
      widget.repository,
      subscriptionId: detail.id,
      subscriberName: detail.subscriberName,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _reject(SubscriptionDetail detail) async {
    final msg = await showRejectSubscriptionDialog(
      context,
      widget.repository,
      subscriptionId: detail.id,
      subscriberName: detail.subscriberName,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _openInvoice(InvoiceRow invoice) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InvoiceDetailPage(
          invoiceId: invoice.id,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted) _retry();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل الاشتراك'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AsyncView<SubscriptionDetail?>(
        future: _future,
        onRetry: _retry,
        builder: (context, detail) {
          if (detail == null) {
            return const EmptyState(
              title: 'الطلب غير موجود',
              description: 'هذا الاشتراك غير موجود أو لا يتبع عملاء جهتك.',
              icon: Icons.receipt_long_outlined,
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(18),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _HeaderCard(detail: detail),
                        if (detail.status == 'under_review' && detail.invoices.isEmpty) ...[
                          const SizedBox(height: 14),
                          SectionCard(
                            title: 'قرار الطلب',
                            hint:
                                'راجع تفاصيل الطلب ثم اقبله بمبلغ لتُصدر الفاتورة تلقائياً، أو ارفضه مع ذكر السبب.',
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FilledButton.icon(
                                  onPressed: () => _approve(detail),
                                  icon: const Icon(Icons.check_circle_outline_rounded, size: 19),
                                  label: const Text('قبول وتحديد المبلغ'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _reject(detail),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                    side: const BorderSide(color: AppColors.error),
                                  ),
                                  icon: const Icon(Icons.close_rounded, size: 19),
                                  label: const Text('رفض الطلب'),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        SectionCard(
                          title: 'العميل',
                          child: Column(
                            children: [
                              InfoRow(label: 'الاسم', value: detail.customerName ?? '—'),
                              InfoRow(label: 'رقم الجوال', value: detail.customerPhone ?? '—', ltr: true),
                              InfoRow(
                                label: 'نوع الحساب',
                                value: (detail.customerAccountType == null ||
                                        detail.customerAccountType!.isEmpty)
                                    ? '—'
                                    : statusLabel(
                                        kAccountTypeLabel,
                                        detail.customerAccountType,
                                        fallback: detail.customerAccountType!,
                                      ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        SectionCard(
                          title: 'تفاصيل الاشتراك',
                          child: Column(
                            children: [
                              InfoRow(label: 'المشترك', value: detail.subscriberName),
                              InfoRow(label: 'الدورة', value: _periodLabel(detail)),
                              if (detail.periodPrice != null)
                                InfoRow(
                                  label: 'سعر الدورة المرجعي',
                                  value: formatMoney(detail.periodPrice!),
                                ),
                              if (detail.tripType != null)
                                InfoRow(
                                  label: 'نوع الرحلة',
                                  value: statusLabel(kTripTypeLabel, detail.tripType,
                                      fallback: detail.tripType!),
                                ),
                              if (detail.goTime != null)
                                InfoRow(label: 'وقت الذهاب', value: formatTime(detail.goTime)),
                              if (detail.returnTime != null)
                                InfoRow(label: 'وقت العودة', value: formatTime(detail.returnTime)),
                              if (detail.startDate != null || detail.endDate != null)
                                InfoRow(
                                  label: 'فترة الاشتراك',
                                  value:
                                      '${formatDate(detail.startDate)} ← ${formatDate(detail.endDate)}',
                                ),
                              InfoRow(label: 'تاريخ الطلب', value: formatDateTime(detail.createdAt)),
                              if (detail.reviewedAt != null)
                                InfoRow(
                                  label: 'تاريخ المراجعة',
                                  value: formatDateTime(detail.reviewedAt),
                                ),
                            ],
                          ),
                        ),
                        if (detail.homeLink != null ||
                            detail.homeArea != null ||
                            detail.destinationName != null ||
                            detail.destinationLink != null) ...[
                          const SizedBox(height: 14),
                          SectionCard(
                            title: 'الموقع والوجهة',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (detail.homeArea != null)
                                  InfoRow(label: 'الحي', value: detail.homeArea!),
                                if (detail.homeLink != null)
                                  InfoRow(label: 'موقع السكن', value: detail.homeLink!, ltr: true),
                                if (detail.destinationName != null)
                                  InfoRow(label: 'الوجهة', value: detail.destinationName!),
                                if (detail.destinationLink != null)
                                  InfoRow(label: 'موقع الوجهة', value: detail.destinationLink!, ltr: true),
                              ],
                            ),
                          ),
                        ],
                        if (detail.childName != null ||
                            detail.childSchool != null ||
                            detail.childGrade != null) ...[
                          const SizedBox(height: 14),
                          SectionCard(
                            title: 'بيانات الطالب',
                            child: Column(
                              children: [
                                if (detail.childName != null)
                                  InfoRow(label: 'الاسم', value: detail.childName!),
                                if (detail.childGender != null)
                                  InfoRow(
                                    label: 'الجنس',
                                    value: statusLabel(kGenderLabel, detail.childGender,
                                        fallback: detail.childGender!),
                                  ),
                                if (detail.childSchool != null)
                                  InfoRow(label: 'المدرسة', value: detail.childSchool!),
                                if (detail.childGrade != null)
                                  InfoRow(label: 'الصف', value: detail.childGrade!),
                              ],
                            ),
                          ),
                        ],
                        if (detail.workers.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          SectionCard(
                            title: 'عمال المؤسسة (${detail.workers.length})',
                            hint: 'العمال المرتبطون بهذا الاشتراك',
                            child: Column(
                              children: [
                                for (var i = 0; i < detail.workers.length; i++) ...[
                                  if (i > 0) const Divider(),
                                  _WorkerRow(worker: detail.workers[i]),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        SectionCard(
                          title: 'الفواتير (${detail.invoices.length})',
                          hint: 'اضغط على الفاتورة لمراجعة الإيصال أو تعديلها أو حذفها',
                          child: detail.invoices.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 10),
                                  child: EmptyState(
                                    title: 'لا توجد فواتير لهذا الاشتراك',
                                    description:
                                        'تُصدر الفاتورة تلقائياً عند قبول الطلب وتحديد المبلغ.',
                                    icon: Icons.receipt_long_outlined,
                                  ),
                                )
                              : Column(
                                  children: [
                                    for (var i = 0; i < detail.invoices.length; i++) ...[
                                      if (i > 0) const Divider(),
                                      _InvoiceTile(
                                        invoice: detail.invoices[i],
                                        onTap: () => _openInvoice(detail.invoices[i]),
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
      ),
    );
  }

  static String _periodLabel(SubscriptionDetail detail) {
    final name = detail.periodName;
    if (name == null || name.isEmpty) return '—';
    final days = detail.periodDays;
    return days == null || days <= 0 ? name : '$name ($days يوم)';
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.detail});

  final SubscriptionDetail detail;

  @override
  Widget build(BuildContext context) {
    final initial = detail.subscriberName.trim().isEmpty ? '؟' : detail.subscriberName.trim()[0];
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppColors.primarySoft,
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.subscriberName,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    StatusChip(
                      label: statusLabel(kSubscriptionStatusLabel, detail.status),
                      tone: subscriptionTone(detail.status),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (detail.rejectionReason != null && detail.rejectionReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.errorSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'سبب الرفض: ${detail.rejectionReason}',
                style: const TextStyle(color: AppColors.error, fontSize: 13.5, height: 1.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WorkerRow extends StatelessWidget {
  const _WorkerRow({required this.worker});

  final InstitutionWorkerRow worker;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (worker.phone != null && worker.phone!.isNotEmpty) worker.phone!,
      if (worker.groupName != null && worker.groupName!.isNotEmpty) 'المجموعة: ${worker.groupName}',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.badge_outlined, color: AppColors.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  worker.workerName,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
                if (parts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      parts.join(' • '),
                      style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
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

class _InvoiceTile extends StatelessWidget {
  const _InvoiceTile({required this.invoice, required this.onTap});

  final InvoiceRow invoice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    invoice.invoiceNumber,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${formatMoney(invoice.amount)} • الاستحقاق: ${formatDate(invoice.dueDate)}'
                    '${invoice.hasReceipt ? ' • يوجد إيصال' : ''}',
                    style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusChip(
              label: statusLabel(kInvoiceStatusLabel, invoice.status),
              tone: invoiceTone(invoice.status),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_left_rounded, color: AppColors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
