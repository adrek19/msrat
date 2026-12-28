import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/data/report_export_repository.dart';
import '../../core/models/models.dart';
import '../../core/utils/format.dart';

/// يبني PDF التقرير: ترويسة بيانات الجهة والشعار، ومؤشرات، وجدول، وإجماليات، وترقيم صفحات.
/// الترتيب يُعكس لأن العربية من اليمين لليسار، والمكتبة لا تعكس الأعمدة تلقائياً.
Future<Uint8List> buildReportPdf({
  required ReportTable table,
  required String scopeLabel,
  required String periodLabel,
  required String filtersLabel,
  required String entityName,
  EntityInfo? entity,
  pw.ImageProvider? logo,
}) async {
  final regular = await PdfGoogleFonts.notoKufiArabicRegular();
  final bold = await PdfGoogleFonts.notoKufiArabicBold();
  final theme = pw.ThemeData.withFont(base: regular, bold: bold, italic: regular, boldItalic: bold);

  const brand = PdfColor.fromInt(0xFF0F766E);
  const muted = PdfColor.fromInt(0xFF64748B);
  const line = PdfColor.fromInt(0xFFCBD5E1);
  const paper = PdfColor.fromInt(0xFFF1F5F9);

  final headers = table.headers.reversed.toList();
  final data = [
    for (final r in table.rows) r.reversed.toList(),
    if (table.totals != null) table.totals!.reversed.toList(),
  ];

  final doc = pw.Document(
    theme: theme,
    title: '${table.title} - $scopeLabel',
    author: entityName,
    creator: entityName,
  );

  final entityRows = <List<String>>[
    if (entity != null) ...[
      ['الاسم القانوني', entity.name],
      if (entity.crNumber != null && entity.crNumber!.isNotEmpty) ['السجل التجاري', entity.crNumber!],
      if (entity.vatNumber != null && entity.vatNumber!.isNotEmpty) ['الرقم الضريبي', entity.vatNumber!],
      if (entity.address != null && entity.address!.isNotEmpty) ['العنوان', entity.address!],
      if (entity.phone.isNotEmpty) ['الهاتف', entity.phone],
      if (entity.email != null && entity.email!.isNotEmpty) ['البريد الإلكتروني', entity.email!],
      if (entity.website != null && entity.website!.isNotEmpty) ['الموقع', entity.website!],
    ],
  ];

  doc.addPage(
    pw.MultiPage(
      pageFormat: table.landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      margin: const pw.EdgeInsets.fromLTRB(32, 36, 32, 44),
      header: (ctx) {
        if (ctx.pageNumber == 1) return pw.SizedBox();
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(table.title, style: pw.TextStyle(fontSize: 9, color: muted)),
            pw.SizedBox(height: 4),
            pw.Divider(color: line, thickness: 0.6),
            pw.SizedBox(height: 8),
          ],
        );
      },
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}', style: pw.TextStyle(fontSize: 8, color: muted)),
          pw.Text(entityName, style: pw.TextStyle(fontSize: 8, color: muted)),
        ],
      ),
      build: (ctx) => [
        // ترويسة الصفحة الأولى: الشعار واسم الجهة وبياناتها
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: paper,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (logo != null) ...[
                pw.SizedBox(width: 56, height: 56, child: pw.Image(logo, fit: pw.BoxFit.contain)),
                pw.SizedBox(width: 14),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(entityName, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: brand)),
                    pw.SizedBox(height: 2),
                    pw.Text('بيانات الجهة', style: pw.TextStyle(fontSize: 8, color: muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (entityRows.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Table(
            columnWidths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(2)},
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: line, width: 0.4)),
            children: [
              for (final row in entityRows)
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                      child: pw.Text(row[1], style: const pw.TextStyle(fontSize: 8.5), textAlign: pw.TextAlign.left),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                      child: pw.Text(row[0], style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: muted)),
                    ),
                  ],
                ),
            ],
          ),
        ],
        pw.SizedBox(height: 12),
        pw.Text(table.title, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: brand)),
        pw.SizedBox(height: 4),
        pw.Text(scopeLabel, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: line, width: 0.5), borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Row(
            children: [
              pw.Expanded(child: _meta('الفترة', periodLabel)),
              pw.Expanded(child: _meta('الفلاتر', filtersLabel)),
              pw.Expanded(child: _meta('تاريخ الإصدار', _stamp())),
            ],
          ),
        ),
        pw.SizedBox(height: 12),
        pw.Row(
          children: [
            for (final k in table.kpis.reversed) ...[
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(color: paper, borderRadius: pw.BorderRadius.circular(6)),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(k.label, style: pw.TextStyle(fontSize: 7.5, color: muted)),
                      pw.SizedBox(height: 3),
                      pw.Text(k.value, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: brand)),
                    ],
                  ),
                ),
              ),
              if (k != table.kpis.first) pw.SizedBox(width: 8),
            ],
          ],
        ),
        pw.SizedBox(height: 12),
        if (data.isEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 12),
            child: pw.Center(child: pw.Text('لا توجد سجلات مطابقة لهذه الفترة', style: pw.TextStyle(color: muted))),
          )
        else
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: data,
            headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: brand),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.center,
            headerAlignment: pw.Alignment.center,
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: line, width: 0.4)),
            cellPadding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
            oddRowDecoration: const pw.BoxDecoration(color: paper),
          ),
        if (table.note != null) ...[
          pw.SizedBox(height: 8),
          pw.Text(table.note!, style: pw.TextStyle(fontSize: 7.5, color: muted)),
        ],
      ],
    ),
  );

  return doc.save();
}

pw.Widget _meta(String label, String value) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(label, style: const pw.TextStyle(fontSize: 7.5, color: PdfColor.fromInt(0xFF64748B))),
      pw.SizedBox(height: 2),
      pw.Text(value, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
    ],
  );
}

String _stamp() {
  final r = riyadhNow();
  return '${r.year}-${twoDigits(r.month)}-${twoDigits(r.day)} ${twoDigits(r.hour)}:${twoDigits(r.minute)}';
}

/// يحمّل شعار الجهة من رابط مطلق؛ يعيد null عند غيابه أو تعذّر تحميله.
Future<pw.ImageProvider?> loadEntityLogo(String? url) async {
  if (url == null) return null;
  try {
    return await networkImage(url);
  } catch (_) {
    return null;
  }
}

/// يبني صورة الشعار/الختم من بايتات محمّلة من بكت entity-assets الخاص.
pw.ImageProvider? memoryImage(Uint8List? bytes) {
  if (bytes == null || bytes.isEmpty) return null;
  return pw.MemoryImage(bytes);
}

/// يحفظ/يطبع الـ PDF عبر حوار النظام (يسمح بالحفظ كملف).
Future<void> showReportPdf(Uint8List bytes, String fileName) {
  return Printing.layoutPdf(onLayout: (_) async => bytes, name: fileName);
}
