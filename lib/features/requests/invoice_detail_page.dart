import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import 'decision_dialogs.dart';
import 'invoice_pdf.dart';

/// تفاصيل فاتورة واحدة ضمن جهة المدير:
/// بيانات الفاتورة والعميل + صورة الإيصال الموقّعة + إجراءات الاعتماد/الرفض/التعديل/الحذف.
class InvoiceDetailPage extends StatefulWidget {
  const InvoiceDetailPage({
    super.key,
    required this.invoiceId,
    required this.repository,
  });

  final String invoiceId;
  final ManagerRepository repository;

  @override
  State<InvoiceDetailPage> createState() => _InvoiceDetailPageState();
}

class _InvoiceDetailPageState extends State<InvoiceDetailPage> {
  late Future<InvoiceDetail?> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.getInvoiceDetail(widget.invoiceId);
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

  Future<void> _approve(InvoiceDetail detail) async {
    final msg = await showApproveReceiptDialog(
      context,
      widget.repository,
      invoiceId: detail.id,
      invoiceNumber: detail.invoiceNumber,
      amount: detail.amount,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _reject(InvoiceDetail detail) async {
    final msg = await showRejectReceiptDialog(
      context,
      widget.repository,
      invoiceId: detail.id,
      invoiceNumber: detail.invoiceNumber,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _update(InvoiceDetail detail) async {
    final msg = await showUpdateInvoiceDialog(
      context,
      widget.repository,
      invoiceId: detail.id,
      invoiceNumber: detail.invoiceNumber,
      currentAmount: detail.amount,
      currentDueDate: detail.dueDate,
      currentPeriodStart: detail.periodStart,
      currentPeriodEnd: detail.periodEnd,
      periodDays: detail.periodDays,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    _retry();
  }

  Future<void> _delete(InvoiceDetail detail) async {
    final msg = await showDeleteInvoiceDialog(
      context,
      widget.repository,
      invoiceId: detail.id,
      invoiceNumber: detail.invoiceNumber,
    );
    if (!mounted || msg == null) return;
    _showMessage(msg);
    Navigator.of(context).pop();
  }

  bool _printing = false;
  bool _sendingWhatsApp = false;

  Future<pw.ImageProvider?> _assetImage(Uint8List? bytes) async =>
      bytes != null ? pw.MemoryImage(bytes) : null;

  static String _waPhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('0')) digits = '966${digits.substring(1)}';
    if (!digits.startsWith('966') && digits.length == 9) digits = '966$digits';
    return digits;
  }

  /// يولّد نسخة PDF من الفاتورة، يرفعها إلى رابط موقّع مؤقت، ثم يفتح واتساب
  /// برسالة جاهزة تحتوي رابط تحميل الفاتورة لولي الأمر.
  Future<void> _sendWhatsApp(InvoiceDetail detail) async {
    if (_sendingWhatsApp) return;
    final phone = detail.customerPhone;
    if (phone == null || phone.trim().isEmpty) {
      _showMessage('لا يوجد رقم جوال مسجل لهذا العميل');
      return;
    }
    setState(() => _sendingWhatsApp = true);
    try {
      final entity = await widget.repository.fetchMyEntityInfo();
      if (entity == null) {
        _showMessage('تعذّر العثور على بيانات الجهة — أدخلها من الإعدادات أولاً');
        return;
      }
      final logoBytes = await widget.repository.downloadEntityAsset(entity.logoPath);
      final stampBytes = await widget.repository.downloadEntityAsset(entity.stampPath);
      final signatureBytes = await widget.repository.downloadEntityAsset(entity.signaturePath);
      final bytes = await buildInvoicePdf(
        invoice: detail,
        entity: entity,
        logo: await _assetImage(logoBytes),
        stamp: await _assetImage(stampBytes),
        signature: await _assetImage(signatureBytes),
      );
      final link = await widget.repository.uploadInvoicePdfAndGetLink(
        invoiceId: detail.id,
        bytes: bytes,
      );
      final message = Uri.encodeComponent(
        'مرحباً ${detail.customerName ?? ''}،\n'
        'نرسل لكم فاتورة الاشتراك رقم ${detail.invoiceNumber} بمبلغ ${formatMoney(detail.amount)}.\n'
        'يمكنكم تحميل الفاتورة من الرابط التالي (صالح لمدة 7 أيام):\n$link',
      );
      final waUrl = Uri.parse('https://wa.me/${_waPhone(phone)}?text=$message');
      final launched = await launchUrl(waUrl, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        _showMessage('تعذّر فتح واتساب');
      }
    } catch (e) {
      _showMessage(friendlyError(e));
    } finally {
      if (mounted) setState(() => _sendingWhatsApp = false);
    }
  }

  /// يطبع الفاتورة بشعار الجهة وبياناتها الضريبية والبنكية والختم، كما أُدخلت
  /// في صفحة الإعدادات.
  Future<void> _print(InvoiceDetail detail) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final entity = await widget.repository.fetchMyEntityInfo();
      if (entity == null) {
        _showMessage('تعذّر العثور على بيانات الجهة — أدخلها من الإعدادات أولاً');
        return;
      }
      final logoBytes = await widget.repository.downloadEntityAsset(entity.logoPath);
      final stampBytes = await widget.repository.downloadEntityAsset(entity.stampPath);
      final signatureBytes = await widget.repository.downloadEntityAsset(entity.signaturePath);
      final bytes = await buildInvoicePdf(
        invoice: detail,
        entity: entity,
        logo: logoBytes != null ? pw.MemoryImage(logoBytes) : null,
        stamp: stampBytes != null ? pw.MemoryImage(stampBytes) : null,
        signature: signatureBytes != null ? pw.MemoryImage(signatureBytes) : null,
      );
      await showInvoicePdf(bytes, 'invoice-${detail.invoiceNumber}');
    } catch (e) {
      _showMessage(friendlyError(e));
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل الفاتورة'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AsyncView<InvoiceDetail?>(
        future: _future,
        onRetry: _retry,
        builder: (context, detail) {
          if (detail == null) {
            return const EmptyState(
              title: 'الفاتورة غير موجودة',
              description: 'هذه الفاتورة غير موجودة أو لا تتبع عملاء جهتك.',
              icon: Icons.receipt_long_outlined,
            );
          }
          final canReviewReceipt =
              detail.status == 'under_review' && detail.hasReceipt && detail.awaitingPayment;
          final canManageInvoice = detail.status == 'pending' && !detail.hasReceipt;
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
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _printing ? null : () => _print(detail),
                                icon: _printing
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.print_rounded, size: 19),
                                label: Text(_printing ? 'جارٍ التجهيز...' : 'طباعة الفاتورة'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _sendingWhatsApp ? null : () => _sendWhatsApp(detail),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF25D366),
                                  side: const BorderSide(color: Color(0xFF25D366)),
                                ),
                                icon: _sendingWhatsApp
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.chat_rounded, size: 19),
                                label: Text(_sendingWhatsApp ? 'جارٍ التجهيز...' : 'إرسال عبر واتساب'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        SectionCard(
                          title: 'بيانات الفاتورة',
                          child: Column(
                            children: [
                              InfoRow(label: 'رقم الفاتورة', value: detail.invoiceNumber, ltr: true),
                              InfoRow(label: 'المشترك', value: detail.subscriberName),
                              InfoRow(label: 'العميل', value: detail.customerName ?? '—'),
                              InfoRow(label: 'هاتف العميل', value: detail.customerPhone ?? '—', ltr: true),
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
                              InfoRow(label: 'الدورة', value: _periodLabel(detail)),
                              if (detail.subscriptionStatus != null)
                                InfoRow(
                                  label: 'حالة الاشتراك',
                                  value: statusLabel(
                                    kSubscriptionStatusLabel,
                                    detail.subscriptionStatus,
                                  ),
                                ),
                              InfoRow(label: 'تاريخ الإصدار', value: formatDateTime(detail.createdAt)),
                              InfoRow(label: 'تاريخ الاستحقاق', value: formatDate(detail.dueDate)),
                              if (detail.paymentDate != null)
                                InfoRow(label: 'تاريخ الدفع', value: formatDateTime(detail.paymentDate)),
                              if (detail.periodStart != null || detail.periodEnd != null)
                                InfoRow(
                                  label: 'فترة الاشتراك',
                                  value:
                                      '${formatDate(detail.periodStart)} ← ${formatDate(detail.periodEnd)}',
                                ),
                              if (detail.reviewedAt != null)
                                InfoRow(label: 'تاريخ المراجعة', value: formatDateTime(detail.reviewedAt)),
                              if (detail.bankName != null)
                                InfoRow(label: 'البنك', value: detail.bankName!),
                            ],
                          ),
                        ),
                        if (canReviewReceipt) ...[
                          const SizedBox(height: 14),
                          SectionCard(
                            title: 'مراجعة الإيصال',
                            hint:
                                'تأكد من وضوح الإيصال ومطابقة المبلغ المحوّل ثم اعتمد الدفع لتفعيل الاشتراك، أو ارفض الإيصال مع ذكر السبب.',
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FilledButton.icon(
                                  onPressed: () => _approve(detail),
                                  icon: const Icon(Icons.verified_rounded, size: 19),
                                  label: const Text('اعتماد الدفع وتفعيل الاشتراك'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _reject(detail),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                    side: const BorderSide(color: AppColors.error),
                                  ),
                                  icon: const Icon(Icons.close_rounded, size: 19),
                                  label: const Text('رفض الإيصال'),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (canManageInvoice) ...[
                          const SizedBox(height: 14),
                          SectionCard(
                            title: 'إدارة الفاتورة',
                            hint:
                                'لم يرفع العميل إيصالاً بعد — يمكنك تعديل المبلغ وتاريخ الاستحقاق، أو حذف الفاتورة وإعادة الطلب إلى قائمة المراجعة.',
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FilledButton.icon(
                                  onPressed: () => _update(detail),
                                  icon: const Icon(Icons.edit_outlined, size: 19),
                                  label: const Text('تعديل المبلغ والاستحقاق'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _delete(detail),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                    side: const BorderSide(color: AppColors.error),
                                  ),
                                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                                  label: const Text('حذف الفاتورة'),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (detail.status == 'paid') ...[
                          const SizedBox(height: 14),
                          const NoticeBanner(
                            text: 'هذه الفاتورة مدفوعة ومعتمدة — تم تفعيل اشتراك العميل.',
                            icon: Icons.verified_rounded,
                          ),
                        ],
                        if (detail.status == 'rejected') ...[
                          const SizedBox(height: 14),
                          const NoticeBanner(
                            text: 'هذه الفاتورة مرفوضة — سيبقى الاشتراك بانتظار الدفع حتى يرفع العميل إيصالاً جديداً.',
                            icon: Icons.info_outline_rounded,
                          ),
                        ],
                        const SizedBox(height: 14),
                        SectionCard(
                          title: 'إيصال الدفع',
                          hint: 'الصورة المرفوعة من العميل (رابط موقّع مؤقتاً)',
                          child: _ReceiptView(detail: detail),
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

  static String _periodLabel(InvoiceDetail detail) {
    final name = detail.periodName;
    if (name == null || name.isEmpty) return '—';
    final days = detail.periodDays;
    return days == null || days <= 0 ? name : '$name ($days يوم)';
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.detail});

  final InvoiceDetail detail;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.receipt_long_rounded, color: AppColors.primary, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.invoiceNumber,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    StatusChip(
                      label: statusLabel(kInvoiceStatusLabel, detail.status),
                      tone: invoiceTone(detail.status),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatMoney(detail.amount),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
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
                detail.status == 'rejected' && detail.hasReceipt
                    ? 'سبب رفض الإيصال: ${detail.rejectionReason}'
                    : 'سبب الرفض: ${detail.rejectionReason}',
                style: const TextStyle(color: AppColors.error, fontSize: 13.5, height: 1.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReceiptView extends StatelessWidget {
  const _ReceiptView({required this.detail});

  final InvoiceDetail detail;

  @override
  Widget build(BuildContext context) {
    if (!detail.hasReceipt) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: EmptyState(
          title: 'لم يُرفع إيصال بعد',
          description: 'سيظهر إيصال الدفع هنا فور رفعه من العميل.',
          icon: Icons.upload_file_outlined,
        ),
      );
    }
    final url = detail.receiptUrl;
    if (url == null || url.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: EmptyState(
          title: 'تعذّر تحميل الإيصال',
          description: 'تحقق من صلاحية الملف أو أعد المحاولة لاحقاً.',
          icon: Icons.broken_image_outlined,
        ),
      );
    }
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 180),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.network(
        url,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined, size: 42, color: AppColors.onSurfaceVariant),
                SizedBox(height: 8),
                Text(
                  'تعذّر عرض صورة الإيصال',
                  style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13.5),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
