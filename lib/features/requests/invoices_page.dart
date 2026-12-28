import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import 'invoice_detail_page.dart';

/// كل فواتير عملاء الجهة مع تصفية بالحالة وفتح تفاصيل الفاتورة ومراجعة إيصالها.
class InvoicesPage extends StatefulWidget {
  const InvoicesPage({super.key, required this.repository});

  final ManagerRepository repository;

  @override
  State<InvoicesPage> createState() => _InvoicesPageState();
}

class _InvoicesPageState extends State<InvoicesPage> {
  static const List<String?> _statuses = [null, 'under_review', 'pending', 'paid', 'rejected'];

  String? _status;
  int _page = 1;
  late Future<InvoicePage> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.listInvoices(page: _page, status: _status);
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
      // يظهر الخطأ داخل AsyncView.
    }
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
      appBar: AppBar(title: const Text('الفواتير')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'فواتير عملاء جهتك — اضغط على الفاتورة لمراجعة الإيصال أو إدارة الفاتورة غير المدفوعة.',
                      style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13.5, height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final status in _statuses) ...[
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: ChoiceChip(
                                label: Text(
                                  status == null
                                      ? 'الكل'
                                      : statusLabel(kInvoiceStatusLabel, status),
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
            child: AsyncView<InvoicePage>(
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
                          child: page.rows.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.only(top: 24),
                                  child: EmptyState(
                                    title: 'لا توجد فواتير',
                                    description: 'ستظهر هنا فواتير عملاء جهتك حسب الحالة التي تختارها.',
                                    icon: Icons.receipt_long_outlined,
                                  ),
                                )
                              : Column(
                                  children: [
                                    for (final row in page.rows) ...[
                                      _InvoiceCard(invoice: row, onTap: () => _openInvoice(row)),
                                      const SizedBox(height: 10),
                                    ],
                                    const SizedBox(height: 6),
                                    _InvoicePager(
                                      page: page.page,
                                      totalPages: page.totalPages,
                                      total: page.total,
                                      onPrev: page.page > 1 ? () => _goToPage(page.page - 1) : null,
                                      onNext: page.page < page.totalPages
                                          ? () => _goToPage(page.page + 1)
                                          : null,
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
      ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.invoice, required this.onTap});

  final InvoiceRow invoice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
                      invoice.invoiceNumber,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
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
                  if (invoice.bankName != null)
                    _Fact(icon: Icons.account_balance_outlined, text: invoice.bankName!),
                  _Fact(
                    icon: Icons.event_outlined,
                    text: 'الاستحقاق: ${formatDate(invoice.dueDate)}',
                  ),
                  if (invoice.hasReceipt)
                    const _Fact(icon: Icons.attachment_rounded, text: 'يوجد إيصال'),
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

class _InvoicePager extends StatelessWidget {
  const _InvoicePager({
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
