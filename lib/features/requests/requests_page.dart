import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import 'decision_dialogs.dart';
import 'invoice_detail_page.dart';
import 'invoices_page.dart';
import 'subscription_detail_page.dart';

/// قسم الطلبات: كل ما ينتظر قرار مدير الجهة ضمن عملائه:
/// 1) طلبات اشتراك جديدة (قيد المراجعة وبلا فاتورة) — قبول بمبلغ وإصدار فاتورة أو رفض بسبب.
/// 2) طلبات دفع (فواتير قيد مراجعة الإيصال) — اعتماد الدفع وتفعيل الاشتراك أو رفض الإيصال.
class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key, required this.repository});

  final ManagerRepository repository;

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage> {
  late Future<RequestsData> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.fetchRequests();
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

  Future<void> _openAllInvoices() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InvoicesPage(repository: widget.repository),
      ),
    );
    if (mounted) _retry();
  }

  Future<void> _approveSubscription(SubscriptionRow row) async {
    final msg = await showApproveSubscriptionDialog(
      context,
      widget.repository,
      subscriptionId: row.id,
      subscriberName: row.subscriberName,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _rejectSubscription(SubscriptionRow row) async {
    final msg = await showRejectSubscriptionDialog(
      context,
      widget.repository,
      subscriptionId: row.id,
      subscriberName: row.subscriberName,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _approveRegistrationRequest(RegistrationRequestRow row) async {
    final msg = await showApproveRegistrationRequestDialog(
      context,
      widget.repository,
      requestId: row.id,
      parentName: row.parentFullName,
      parentPhone: row.parentPhone,
      childName: row.childFullName,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _rejectRegistrationRequest(RegistrationRequestRow row) async {
    final msg = await showRejectRegistrationRequestDialog(
      context,
      widget.repository,
      requestId: row.id,
      parentName: row.parentFullName,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _openRegistrationSchedule(RegistrationRequestRow row) async {
    final url = await widget.repository.signRegistrationSchedule(row.scheduleFileUrl);
    if (!mounted) return;
    if (url == null) {
      _showMessage('تعذّر فتح صورة الجدول الدراسي.');
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) _showMessage('تعذّر فتح صورة الجدول الدراسي.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: PageHeading(
                title: 'الطلبات',
                subtitle: 'طلبات الاشتراك الجديدة وطلبات الدفع الخاصة بعملاء جهتك',
                actions: [
                  OutlinedButton.icon(
                    onPressed: _openAllInvoices,
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    label: const Text('كل الفواتير'),
                  ),
                  IconButton(
                    tooltip: 'تحديث',
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: AsyncView<RequestsData>(
            future: _future,
            onRetry: _retry,
            builder: (context, data) {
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
                            const NoticeBanner(
                              text:
                                  'راجع طلب الاشتراك ثم اقبله بمبلغ لتُصدر الفاتورة تلقائياً، وبعد أن يرفع العميل إيصال الدفع اعتمده لتفعيل الاشتراك. تظهر هنا فقط طلبات عملاء جهتك.',
                            ),
                            const SizedBox(height: 14),
                            SectionCard(
                              title: 'طلبات التسجيل الجديدة (${data.registrationRequests.length})',
                              hint: 'طلبات من عملاء جدد بلا حساب بعد — ولي الأمر وابنه وطلب الاشتراك معاً',
                              child: data.registrationRequests.isEmpty
                                  ? const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 10),
                                      child: EmptyState(
                                        title: 'لا توجد طلبات تسجيل جديدة',
                                        description:
                                            'ستظهر هنا طلبات التسجيل المقدَّمة من صفحة جهتك العامة فور وصولها.',
                                        icon: Icons.person_add_alt_1_rounded,
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (var i = 0; i < data.registrationRequests.length; i++) ...[
                                          if (i > 0) const Divider(height: 24),
                                          _RegistrationRequestCard(
                                            row: data.registrationRequests[i],
                                            onApprove: () =>
                                                _approveRegistrationRequest(data.registrationRequests[i]),
                                            onReject: () =>
                                                _rejectRegistrationRequest(data.registrationRequests[i]),
                                            onViewSchedule: () =>
                                                _openRegistrationSchedule(data.registrationRequests[i]),
                                          ),
                                        ],
                                      ],
                                    ),
                            ),
                            const SizedBox(height: 14),
                            SectionCard(
                              title: 'طلبات الاشتراك (${data.subscriptionRequests.length})',
                              hint: 'طلبات جديدة بانتظار القبول وتحديد المبلغ',
                              child: data.subscriptionRequests.isEmpty
                                  ? const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 10),
                                      child: EmptyState(
                                        title: 'لا توجد طلبات اشتراك جديدة',
                                        description:
                                            'ستظهر هنا طلبات الاشتراك المقدّمة من عملاء جهتك فور وصولها.',
                                        icon: Icons.assignment_outlined,
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (var i = 0; i < data.subscriptionRequests.length; i++) ...[
                                          if (i > 0) const Divider(height: 24),
                                          _SubscriptionRequestCard(
                                            row: data.subscriptionRequests[i],
                                            onOpen: () => _openSubscription(data.subscriptionRequests[i]),
                                            onApprove: () => _approveSubscription(data.subscriptionRequests[i]),
                                            onReject: () => _rejectSubscription(data.subscriptionRequests[i]),
                                          ),
                                        ],
                                      ],
                                    ),
                            ),
                            const SizedBox(height: 14),
                            SectionCard(
                              title: 'طلبات الدفع — إيصالات قيد المراجعة (${data.receiptRequests.length})',
                              hint: 'راجع الإيصال ثم اعتمد الدفع لتفعيل الاشتراك أو ارفضه مع ذكر السبب',
                              child: data.receiptRequests.isEmpty
                                  ? const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 10),
                                      child: EmptyState(
                                        title: 'لا توجد إيصالات بانتظار المراجعة',
                                        description:
                                            'عند رفع العميل إيصال الدفع لفاتورة صادرة من جهتك سيظهر هنا لمراجعته.',
                                        icon: Icons.fact_check_outlined,
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (var i = 0; i < data.receiptRequests.length; i++) ...[
                                          if (i > 0) const Divider(height: 24),
                                          _ReceiptRequestCard(
                                            invoice: data.receiptRequests[i],
                                            onOpen: () => _openInvoice(data.receiptRequests[i]),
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
        ),
      ],
    );
  }
}

class _SubscriptionRequestCard extends StatelessWidget {
  const _SubscriptionRequestCard({
    required this.row,
    required this.onOpen,
    required this.onApprove,
    required this.onReject,
  });

  final SubscriptionRow row;
  final VoidCallback onOpen;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final typeLabel = row.tripType == null
        ? null
        : statusLabel(kTripTypeLabel, row.tripType, fallback: row.tripType!);
    final periodLabel = row.periodName;
    final customerType = row.customerAccountType == null
        ? null
        : statusLabel(kAccountTypeLabel, row.customerAccountType, fallback: row.customerAccountType!);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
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
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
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
              if (customerType != null) _Fact(icon: Icons.badge_outlined, text: customerType),
              if (row.customerPhone != null && row.customerPhone!.isNotEmpty)
                _Fact(icon: Icons.phone_outlined, text: row.customerPhone!),
              if (row.childName != null)
                _Fact(icon: Icons.child_care_rounded, text: 'الابن: ${row.childName}'),
              if (periodLabel != null) _Fact(icon: Icons.calendar_view_month_rounded, text: 'الدورة: $periodLabel'),
              if (row.periodPrice != null)
                _Fact(
                  icon: Icons.sell_outlined,
                  text: 'سعر الدورة المرجعي: ${formatMoney(row.periodPrice!)}',
                ),
              if (typeLabel != null) _Fact(icon: Icons.route_outlined, text: 'النوع: $typeLabel'),
              _Fact(icon: Icons.schedule_rounded, text: 'الطلب: ${formatDateTime(row.createdAt)}'),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onApprove,
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('قبول وتحديد المبلغ'),
              ),
              OutlinedButton.icon(
                onPressed: onReject,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('رفض'),
              ),
              TextButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('التفاصيل'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RegistrationRequestCard extends StatelessWidget {
  const _RegistrationRequestCard({
    required this.row,
    required this.onApprove,
    required this.onReject,
    required this.onViewSchedule,
  });

  final RegistrationRequestRow row;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onViewSchedule;

  @override
  Widget build(BuildContext context) {
    final typeLabel = row.tripType == null
        ? null
        : statusLabel(kTripTypeLabel, row.tripType, fallback: row.tripType!);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.parentFullName,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              const StatusChip(label: 'بانتظار المراجعة', tone: StatusTone.warning),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              if (row.parentPhone.isNotEmpty)
                _Fact(icon: Icons.phone_outlined, text: row.parentPhone),
              _Fact(icon: Icons.child_care_rounded, text: 'الابن: ${row.childFullName}'),
              if (row.periodName != null) _Fact(icon: Icons.calendar_view_month_rounded, text: 'الدورة: ${row.periodName}'),
              if (typeLabel != null) _Fact(icon: Icons.route_outlined, text: 'النوع: $typeLabel'),
              if (row.childStageLabel != null && row.childStageLabel!.isNotEmpty)
                _Fact(icon: Icons.menu_book_outlined, text: row.childStageLabel!),
              if (row.customSchoolName != null && row.customSchoolName!.isNotEmpty)
                _Fact(icon: Icons.school_outlined, text: row.customSchoolName!),
              _Fact(icon: Icons.schedule_rounded, text: 'الطلب: ${formatDateTime(row.createdAt)}'),
            ],
          ),
          if (row.notes != null && row.notes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              row.notes!,
              style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5, height: 1.5),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onApprove,
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('قبول وإنشاء الحساب'),
              ),
              OutlinedButton.icon(
                onPressed: onReject,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('رفض'),
              ),
              if (row.scheduleFileUrl != null && row.scheduleFileUrl!.isNotEmpty)
                TextButton.icon(
                  onPressed: onViewSchedule,
                  icon: const Icon(Icons.image_outlined, size: 18),
                  label: const Text('عرض الجدول الدراسي'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReceiptRequestCard extends StatelessWidget {
  const _ReceiptRequestCard({required this.invoice, required this.onOpen});

  final InvoiceRow invoice;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  invoice.invoiceNumber,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                label: statusLabel(kInvoiceStatusLabel, invoice.status),
                tone: invoiceTone(invoice.status),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                formatMoney(invoice.amount),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              _Fact(icon: Icons.person_outline_rounded, text: 'المشترك: ${invoice.subscriberName}'),
              if (invoice.customerName != null)
                _Fact(icon: Icons.account_circle_outlined, text: invoice.customerName!),
              if (invoice.customerPhone != null && invoice.customerPhone!.isNotEmpty)
                _Fact(icon: Icons.phone_outlined, text: invoice.customerPhone!),
              if (invoice.bankName != null)
                _Fact(icon: Icons.account_balance_outlined, text: invoice.bankName!),
              _Fact(icon: Icons.event_outlined, text: 'الاستحقاق: ${formatDate(invoice.dueDate)}'),
              _Fact(icon: Icons.schedule_rounded, text: 'الإصدار: ${formatDateTime(invoice.createdAt)}'),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: onOpen,
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('مراجعة الإيصال'),
          ),
        ],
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
