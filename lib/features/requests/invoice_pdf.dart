import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/models/models.dart';
import '../../core/utils/format.dart';

/// يبني PDF فاتورة واحدة بشعار الجهة وبياناتها الضريبية والبنكية، كما تُعدَّل
/// من صفحة الإعدادات. تُستخدم عند ضغط المدير على «طباعة الفاتورة».
Future<Uint8List> buildInvoicePdf({
  required InvoiceDetail invoice,
  required EntityInfo entity,
  pw.ImageProvider? logo,
  pw.ImageProvider? stamp,
  pw.ImageProvider? signature,
}) async {
  final regular = await PdfGoogleFonts.notoKufiArabicRegular();
  final bold = await PdfGoogleFonts.notoKufiArabicBold();
  final theme = pw.ThemeData.withFont(base: regular, bold: bold, italic: regular, boldItalic: bold);

  const brand = PdfColor.fromInt(0xFF0F766E);
  const muted = PdfColor.fromInt(0xFF64748B);
  const line = PdfColor.fromInt(0xFFCBD5E1);
  const paper = PdfColor.fromInt(0xFFF1F5F9);

  final doc = pw.Document(
    theme: theme,
    title: 'فاتورة ${invoice.invoiceNumber}',
    author: entity.displayName,
    creator: entity.displayName,
  );

  final entityLines = <String>[
    if (entity.crNumber != null && entity.crNumber!.isNotEmpty) 'س.ت: ${entity.crNumber}',
    if (entity.vatNumber != null && entity.vatNumber!.isNotEmpty) 'ر.ض: ${entity.vatNumber}',
    if (entity.address != null && entity.address!.isNotEmpty) entity.address!,
    if (entity.phone.isNotEmpty) entity.phone,
    if (entity.email != null && entity.email!.isNotEmpty) entity.email!,
  ];

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      margin: const pw.EdgeInsets.fromLTRB(34, 36, 34, 36),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // ── الترويسة: الشعار وبيانات الجهة ───────────────────────────────
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (logo != null) ...[
                pw.SizedBox(width: 60, height: 60, child: pw.Image(logo, fit: pw.BoxFit.contain)),
                pw.SizedBox(width: 12),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(entity.displayName,
                        textDirection: pw.TextDirection.rtl,
                        style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: brand)),
                    if (entity.legalNameEn != null && entity.legalNameEn!.isNotEmpty)
                      pw.Text(entity.legalNameEn!,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(fontSize: 9, color: muted)),
                    pw.SizedBox(height: 4),
                    for (final line2 in entityLines)
                      pw.Text(line2, textDirection: pw.TextDirection.rtl, style: pw.TextStyle(fontSize: 8.5, color: muted)),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('فاتورة',
                      textDirection: pw.TextDirection.rtl,
                      style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 4),
                  pw.Text('#${invoice.invoiceNumber}',
                      textDirection: pw.TextDirection.ltr,
                      style: pw.TextStyle(fontSize: 11, color: muted)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Divider(color: line, thickness: 0.8),
          pw.SizedBox(height: 14),

          // ── بيانات الفاتورة والعميل ──────────────────────────────────────
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('العميل', textDirection: pw.TextDirection.rtl, style: pw.TextStyle(fontSize: 8.5, color: muted)),
                    pw.SizedBox(height: 3),
                    pw.Text(invoice.customerName ?? invoice.subscriberName,
                        textDirection: pw.TextDirection.rtl,
                        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                    if (invoice.customerPhone != null)
                      pw.Text(invoice.customerPhone!,
                          textDirection: pw.TextDirection.ltr, style: const pw.TextStyle(fontSize: 9)),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _kv('تاريخ الإصدار', formatDateTime(invoice.createdAt)),
                    _kv('تاريخ الاستحقاق', formatDate(invoice.dueDate)),
                    if (invoice.paymentDate != null) _kv('تاريخ الدفع', formatDateTime(invoice.paymentDate)),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _kv('الحالة', _statusLabel(invoice.status)),
                    if (invoice.periodStart != null || invoice.periodEnd != null)
                      _kv('فترة الاشتراك',
                          '${formatDate(invoice.periodStart)} - ${formatDate(invoice.periodEnd)}',
                          ltr: true),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 18),

          // ── جدول البند والمبلغ ───────────────────────────────────────────
          pw.Table(
            border: pw.TableBorder.all(color: line, width: 0.6),
            columnWidths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(3)},
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: brand),
                children: [
                  _cell('المبلغ', bold: true, color: PdfColors.white, align: pw.TextAlign.center),
                  _cell('الوصف', bold: true, color: PdfColors.white, align: pw.TextAlign.right),
                ],
              ),
              pw.TableRow(
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    child: _moneyRow(invoice.amount, fontSize: 9.5),
                  ),
                  _cell(
                    invoice.periodName != null
                        ? 'اشتراك — ${invoice.periodName}${invoice.periodDays != null ? ' (${invoice.periodDays} يوم)' : ''}'
                        : 'اشتراك ${invoice.subscriberName}',
                    align: pw.TextAlign.right,
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Align(
            alignment: pw.Alignment.centerLeft,
            child: pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: pw.BoxDecoration(color: paper, borderRadius: pw.BorderRadius.circular(6)),
              child: pw.Row(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text('الإجمالي: ', textDirection: pw.TextDirection.rtl, style: const pw.TextStyle(fontSize: 10)),
                  _moneyRow(invoice.amount, fontSize: 13, bold: true, color: brand),
                ],
              ),
            ),
          ),

          if (entity.bankName != null || entity.iban != null) ...[
            pw.SizedBox(height: 20),
            pw.Text('التحويل البنكي', textDirection: pw.TextDirection.rtl, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: line, width: 0.5), borderRadius: pw.BorderRadius.circular(6)),
              child: pw.Row(
                children: [
                  if (entity.bankName != null) pw.Expanded(child: _kv('البنك', entity.bankName!)),
                  if (entity.bankAccountName != null)
                    pw.Expanded(child: _kv('اسم الحساب', entity.bankAccountName!)),
                  if (entity.iban != null) pw.Expanded(child: _kv('الآيبان', entity.iban!, ltr: true)),
                ],
              ),
            ),
          ],

          pw.Spacer(),
          pw.SizedBox(height: 20),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (entity.signatoryName != null)
                    pw.Text(entity.signatoryName!,
                        textDirection: pw.TextDirection.rtl,
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5)),
                  if (entity.signatoryTitle != null)
                    pw.Text(entity.signatoryTitle!,
                        textDirection: pw.TextDirection.rtl, style: pw.TextStyle(fontSize: 8, color: muted)),
                ],
              ),
              if (stamp != null) _stampWithSignature(stamp, signature),
            ],
          ),
          if (entity.footerNote != null && entity.footerNote!.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Divider(color: line, thickness: 0.6),
            pw.SizedBox(height: 6),
            pw.Center(
              child: pw.Text(entity.footerNote!,
                  textDirection: pw.TextDirection.rtl, style: pw.TextStyle(fontSize: 8, color: muted)),
            ),
          ],
        ],
      ),
    ),
  );

  return doc.save();
}

pw.Widget _kv(String label, String value, {bool ltr = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label,
            textDirection: pw.TextDirection.rtl,
            style: const pw.TextStyle(fontSize: 8, color: PdfColor.fromInt(0xFF64748B))),
        pw.SizedBox(height: 2),
        pw.Text(value,
            textDirection: ltr ? pw.TextDirection.ltr : pw.TextDirection.rtl,
            style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
      ],
    ),
  );
}

/// يعرض مبلغاً مع "ر.س" في نصّين منفصلين (رقم LTR + وحدة عربية RTL) تفادياً
/// لخلل تشويه الحروف عند دمج رقم لاتيني مع نص عربي داخل عنصر نص واحد.
pw.Widget _moneyRow(num amount, {required double fontSize, bool bold = false, PdfColor? color}) {
  final parts = formatMoney(amount).split(' ');
  final style = pw.TextStyle(fontSize: fontSize, fontWeight: bold ? pw.FontWeight.bold : null, color: color);
  return pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    mainAxisAlignment: pw.MainAxisAlignment.center,
    children: [
      pw.Text(parts[0], textDirection: pw.TextDirection.ltr, style: style),
      pw.SizedBox(width: 3),
      pw.Text(parts.length > 1 ? parts[1] : 'ر.س', textDirection: pw.TextDirection.rtl, style: style),
    ],
  );
}

/// يرسم الختم، ويضع فوقه صورة التوقيع ممتدة فوق الربع السفلي الأيمن من دائرة
/// الختم (وتتجاوزه بوضوح — بحجم ضعف الختم تقريباً) مباشرة، كما يُوضع التوقيع
/// فعلياً فوق الأختام الرسمية، لمظهر أكثر واقعية.
pw.Widget _stampWithSignature(pw.ImageProvider stamp, pw.ImageProvider? signature) {
  const size = 72.0;
  const sigWidth = size * 2;
  const sigHeight = size * 1.4;
  return pw.SizedBox(
    width: sigWidth + 10,
    height: sigHeight + 8,
    child: pw.Stack(
      children: [
        pw.Positioned(top: 0, left: 0, child: pw.SizedBox(width: size, height: size, child: pw.Image(stamp, fit: pw.BoxFit.contain))),
        if (signature != null)
          pw.Positioned(
            bottom: 0,
            right: 0,
            child: pw.SizedBox(
              width: sigWidth,
              height: sigHeight,
              child: pw.Image(signature, fit: pw.BoxFit.contain),
            ),
          ),
      ],
    ),
  );
}

pw.Widget _cell(String text, {bool bold = false, PdfColor? color, pw.TextAlign? align}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    child: pw.Text(
      text,
      textAlign: align,
      textDirection: pw.TextDirection.rtl,
      style: pw.TextStyle(
        fontSize: 9.5,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color,
      ),
    ),
  );
}

String _statusLabel(String status) {
  switch (status) {
    case 'paid':
      return 'مدفوعة';
    case 'pending':
      return 'غير مدفوعة';
    case 'under_review':
      return 'قيد المراجعة';
    case 'rejected':
      return 'مرفوضة';
    default:
      return status;
  }
}

/// يحفظ/يطبع فاتورة الـ PDF عبر حوار النظام (يسمح بالحفظ كملف).
Future<void> showInvoicePdf(Uint8List bytes, String fileName) {
  return Printing.layoutPdf(onLayout: (_) async => bytes, name: fileName);
}
