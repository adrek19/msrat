import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/data/report_export_repository.dart';
import '../../core/utils/format.dart';
import 'report_pdf.dart';

/// نافذة «تصدير تقرير»: نطاق (عام/خاص)، ونوع بيانات (تشغيل/مالي/الاشتراكات والمدارس).
/// العام يستخدم الشهر المعروض في الصفحة، والخاص يختار العميل وفترة من–إلى.
Future<void> showExportReportDialog(
  BuildContext context, {
  required ManagerRepository repository,
  required String entityId,
  required String entityName,
  required String month,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ExportReportDialog(
      repository: repository,
      entityId: entityId,
      entityName: entityName,
      month: month,
    ),
  );
}

const int _maxSpecificDays = 366;

class _ExportReportDialog extends StatefulWidget {
  const _ExportReportDialog({
    required this.repository,
    required this.entityId,
    required this.entityName,
    required this.month,
  });

  final ManagerRepository repository;
  final String entityId;
  final String entityName;
  final String month;

  @override
  State<_ExportReportDialog> createState() => _ExportReportDialogState();
}

class _ExportReportDialogState extends State<_ExportReportDialog> {
  late final ReportExportRepository _data = ReportExportRepository();
  late final Future<List<ReportCustomer>> _customers = _data.customers(widget.entityId);

  ReportScope _scope = ReportScope.general;
  ReportKind _kind = ReportKind.operations;
  ReportCustomer? _customer;
  DateTime _from = riyadhNow();
  DateTime _to = riyadhNow();
  String? _error;
  bool _busy = false;

  static String _iso(DateTime d) => '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';

  static String _kindLabel(ReportKind k) => switch (k) {
        ReportKind.operations => 'تشغيل',
        ReportKind.financial => 'مالي',
        ReportKind.subscriptions => 'الاشتراكات والمدارس',
      };

  Future<void> _pickDate({required bool from}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = picked;
      } else {
        _to = picked;
      }
      _error = null;
    });
  }

  String? _validate() {
    if (_scope == ReportScope.general) return null;
    if (_customer == null) return 'اختر العميل للتقرير الخاص';
    if (_from.isAfter(_to)) return 'تاريخ البداية يجب أن يكون قبل تاريخ النهاية';
    if (_to.difference(_from).inDays > _maxSpecificDays) return 'مدة التقرير الخاص لا تتجاوز سنة واحدة';
    return null;
  }

  Future<void> _submit() async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });

    final request = _scope == ReportScope.general
        ? ReportRequest(
            scope: ReportScope.general,
            kind: _kind,
            from: monthRange(widget.month).start,
            to: _iso(DateTime.parse(monthRange(widget.month).nextStart).subtract(const Duration(days: 1))),
            month: widget.month,
          )
        : ReportRequest(
            scope: ReportScope.specific,
            kind: _kind,
            from: _iso(_from),
            to: _iso(_to),
            customer: _customer,
          );

    try {
      final table = await _data.build(request);
      final entity = await widget.repository.fetchEntityInfo(widget.entityId);
      // الشعار إما مسار تخزين داخل بكت entity-assets الخاص بالجهة (الحالة
      // الجديدة بعد إضافته من الإعدادات)، أو رابط مطلق قديم — ندعم الحالتين.
      final logoBytes = await widget.repository.downloadEntityAsset(entity?.logoPath);
      final logo = memoryImage(logoBytes) ??
          await loadEntityLogo(await _data.entityLogoUrl(widget.entityId));

      final scopeLabel = request.scope == ReportScope.general
          ? 'تقرير عام — ${monthLabel(widget.month)}'
          : 'تقرير خاص — ${request.customer?.name ?? ''}';
      final bytes = await buildReportPdf(
        table: table,
        scopeLabel: scopeLabel,
        periodLabel: request.scope == ReportScope.general
            ? monthLabel(widget.month)
            : 'من ${request.from} إلى ${request.to}',
        filtersLabel: 'النوع: ${_kindLabel(_kind)}',
        entityName: entity?.name ?? widget.entityName,
        entity: entity,
        logo: logo,
      );

      final fileName = 'masarat-report-${_kind.name}-${request.scope.name}-${request.from}';
      navigator.pop();
      await showReportPdf(bytes, fileName);
    } catch (e, st) {
      // كان الخطأ يُبتلع فلا يُعرف سببه؛ نطبعه في سجل التشغيل.
      debugPrint('Report export failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذّر إنشاء التقرير، حاول مرة أخرى.';
      });
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر إنشاء التقرير')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تصدير تقرير'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('نوع التقرير', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              SegmentedButton<ReportScope>(
                segments: const [
                  ButtonSegment(value: ReportScope.general, label: Text('تقرير عام')),
                  ButtonSegment(value: ReportScope.specific, label: Text('تقرير خاص')),
                ],
                selected: {_scope},
                onSelectionChanged: _busy ? null : (s) => setState(() => _scope = s.first),
              ),
              const SizedBox(height: 16),
              const Text('نوع البيانات', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              SegmentedButton<ReportKind>(
                segments: [
                  for (final k in ReportKind.values)
                    ButtonSegment(value: k, label: Text(_kindLabel(k))),
                ],
                selected: {_kind},
                onSelectionChanged: _busy ? null : (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: 16),
              if (_scope == ReportScope.general)
                Text(
                  'يُصدَّر كل ما هو مسجّل خلال ${monthLabel(widget.month)} (الشهر المعروض في الصفحة).',
                  style: const TextStyle(fontSize: 13),
                )
              else
                _specificFields(),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _submit,
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.picture_as_pdf_rounded, size: 18),
          label: Text(_busy ? 'جارٍ الإعداد…' : 'إنشاء PDF'),
        ),
      ],
    );
  }

  Widget _specificFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FutureBuilder<List<ReportCustomer>>(
          future: _customers,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(),
              );
            }
            final list = snap.data ?? const <ReportCustomer>[];
            return DropdownButtonFormField<ReportCustomer>(
              initialValue: _customer,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'العميل', border: OutlineInputBorder()),
              items: [
                for (final c in list)
                  DropdownMenuItem(
                    value: c,
                    child: Text(c.phone.isEmpty ? c.name : '${c.name} — ${c.phone}', overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _busy ? null : (c) => setState(() => _customer = c),
            );
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _pickDate(from: true),
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text('من: ${_iso(_from)}'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _pickDate(from: false),
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text('إلى: ${_iso(_to)}'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
