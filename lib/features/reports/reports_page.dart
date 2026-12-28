import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import 'export_report_dialog.dart';

/// التقارير: تقرير شامل لبيانات الجهة (نظرة عامة، مالية، اشتراكات، عملاء، تشغيل).
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.context_, required this.repository});

  final ManagerContext context_;
  final ManagerRepository repository;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

num _num(dynamic v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

int _int(dynamic v) => _num(v).toInt();

class _ReportsPageState extends State<ReportsPage> {
  String _month = riyadhMonth();
  late Future<Map<String, dynamic>> _future;
  Map<String, dynamic>? _last;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.reportSummary(_month).then((r) {
      _last = r;
      return r;
    });
  }

  void _shift(int delta) {
    setState(() {
      _month = shiftMonth(_month, delta);
      _load();
    });
  }

  void _goCurrentMonth() {
    final current = riyadhMonth();
    if (_month == current) return;
    setState(() {
      _month = current;
      _load();
    });
  }

  void _retry() => setState(_load);

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {
      // يظهر في AsyncView.
    }
  }

  Future<void> _copy() async {
    final r = _last;
    if (r == null) return;
    final text = _buildText(r);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ ملخص التقرير')),
    );
  }

  String _buildText(Map<String, dynamic> r) {
    final c = _map(r['clients']);
    final s = _map(r['subs']);
    final f = _map(r['finance']);
    final o = _map(r['ops']);
    final b = StringBuffer()
      ..writeln('تقرير ${widget.context_.entityName} — ${monthLabel(_month)}')
      ..writeln('')
      ..writeln('العملاء: أولياء أمور ${_int(c['parents'])}، مؤسسات ${_int(c['institutions'])}، أبناء ${_int(c['children'])}')
      ..writeln('الاشتراكات: الإجمالي ${_int(s['total'])}، نشطة ${_int(_map(s['by_status'])['active'])}، تنتهي خلال 30 يوماً ${_int(s['expiring_30'])}')
      ..writeln('المالية: المفوتر ${formatMoney(_num(f['invoiced_total']))}، المحصّل ${formatMoney(_num(f['collected_total']))}، المتبقي ${formatMoney(_num(f['remaining_total']))}')
      ..writeln('التشغيل (${monthLabel(_month)}): رحلات ${_int(o['trips_total'])}، شكاوى ${_int(o['complaints_total'])} (مفتوحة ${_int(o['complaints_open'])})');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final isCurrent = _month == riyadhMonth();
    return DefaultTabController(
      length: 5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeading(
                      title: 'التقارير',
                      subtitle: 'تقرير شامل لبيانات جهتك',
                      actions: [
                        OutlinedButton.icon(
                          onPressed: _copy,
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: const Text('نسخ الملخص'),
                        ),
                        FilledButton.icon(
                          onPressed: () => showExportReportDialog(
                            context,
                            repository: widget.repository,
                            entityId: widget.context_.entityId,
                            entityName: widget.context_.entityName,
                            month: _month,
                          ),
                          icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                          label: const Text('تصدير تقرير'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'الشهر السابق',
                            onPressed: () => _shift(-1),
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          Expanded(
                            child: Text(
                              monthLabel(_month),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                            ),
                          ),
                          IconButton(
                            tooltip: 'الشهر التالي',
                            onPressed: () => _shift(1),
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          if (!isCurrent)
                            TextButton(
                              onPressed: _goCurrentMonth,
                              child: const Text('الشهر الحالي'),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    const TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [
                        Tab(text: 'نظرة عامة'),
                        Tab(text: 'المالية'),
                        Tab(text: 'الاشتراكات'),
                        Tab(text: 'العملاء'),
                        Tab(text: 'التشغيل'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: AsyncView<Map<String, dynamic>>(
              future: _future,
              onRetry: _retry,
              builder: (context, report) {
                final c = _map(report['clients']);
                final s = _map(report['subs']);
                final f = _map(report['finance']);
                final o = _map(report['ops']);
                return TabBarView(
                  children: [
                    _tab(_overview(c, s, f, o)),
                    _tab(_finance(f)),
                    _tab(_subscriptions(s)),
                    _tab(_clients(c, s)),
                    _tab(_operations(o)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tab(List<Widget> children) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── نظرة عامة ──────────────────────────────────────────────────────────────

  List<Widget> _overview(
    Map<String, dynamic> c,
    Map<String, dynamic> s,
    Map<String, dynamic> f,
    Map<String, dynamic> o,
  ) {
    final byStatus = _map(s['by_status']);
    final invoiced = _num(f['invoiced_total']);
    final collected = _num(f['collected_total']);
    final remaining = _num(f['remaining_total']);
    final rate = invoiced > 0 ? (collected / invoiced * 100).clamp(0, 100) : 0;

    final alerts = <Widget>[];
    void alert(int n, String text, IconData icon, Color color) {
      if (n <= 0) return;
      alerts.add(_AlertLine(text: '$n $text', icon: icon, color: color));
    }

    alert(_int(s['pending_review']), 'اشتراك بانتظار المراجعة أو الدفع', Icons.hourglass_top_rounded, AppColors.warning);
    alert(_int(s['expired_active']), 'اشتراك نشط تجاوز تاريخ نهايته', Icons.event_busy_rounded, AppColors.error);
    alert(_int(s['expiring_30']), 'اشتراك ينتهي خلال 30 يوماً', Icons.event_rounded, AppColors.warning);
    alert(_int(c['without_subscription']), 'ولي أمر بدون أي اشتراك', Icons.person_off_outlined, AppColors.neutral);
    alert(_int(o['complaints_open']), 'شكوى مفتوحة في ${monthLabel(_month)}', Icons.support_agent_rounded, AppColors.error);
    if (remaining > 0) {
      alerts.add(_AlertLine(
        text: 'مبالغ غير محصّلة: ${formatMoney(remaining)}',
        icon: Icons.payments_outlined,
        color: AppColors.error,
      ));
    }

    return [
      ResponsiveGrid(
        minItemWidth: 210,
        children: [
          StatCard(
            label: 'أولياء الأمور',
            value: '${_int(c['parents']) + _int(c['institutions'])}',
            sub: 'الأبناء: ${_int(c['children'])}',
            icon: Icons.people_alt_rounded,
            tone: AppColors.info,
          ),
          StatCard(
            label: 'الاشتراكات النشطة',
            value: '${_int(byStatus['active'])}',
            sub: 'من أصل ${_int(s['total'])}',
            icon: Icons.receipt_long_rounded,
            tone: AppColors.primary,
          ),
          StatCard(
            label: 'إجمالي المفوتر',
            value: formatMoney(invoiced),
            sub: 'كل الفواتير غير المرفوضة',
            icon: Icons.request_page_rounded,
            tone: AppColors.accent,
          ),
          StatCard(
            label: 'المحصّل',
            value: formatMoney(collected),
            sub: 'نسبة التحصيل ${rate.toStringAsFixed(0)}%',
            icon: Icons.check_circle_outline_rounded,
            tone: AppColors.success,
          ),
          StatCard(
            label: 'المتبقي',
            value: formatMoney(remaining),
            sub: 'على فواتير غير مسدّدة',
            icon: Icons.pending_actions_rounded,
            tone: AppColors.error,
          ),
          StatCard(
            label: 'رحلات ${monthLabel(_month)}',
            value: '${_int(o['trips_total'])}',
            sub: 'الشكاوى: ${_int(o['complaints_total'])}',
            icon: Icons.directions_bus_rounded,
            tone: AppColors.warning,
          ),
        ],
      ),
      const SizedBox(height: 14),
      SectionCard(
        title: 'تنبيهات تحتاج متابعة',
        child: alerts.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('لا توجد تنبيهات — كل شيء على ما يرام.'),
              )
            : Column(children: alerts),
      ),
      const SizedBox(height: 14),
      const NoticeBanner(
        text: 'الأرقام محسوبة من بيانات جهتك فقط. الرحلات والشكاوى ضمن الشهر المختار بتوقيت الرياض، والباقي حالته الحالية.',
      ),
    ];
  }

  // ── المالية ────────────────────────────────────────────────────────────────

  List<Widget> _finance(Map<String, dynamic> f) {
    final invoiced = _num(f['invoiced_total']);
    final collected = _num(f['collected_total']);
    final remaining = _num(f['remaining_total']);
    final byStatus = _map(f['by_status']);
    final debtors = (f['top_debtors'] is List) ? (f['top_debtors'] as List) : const [];
    final fraction = invoiced > 0 ? (collected / invoiced).clamp(0, 1).toDouble() : 0.0;

    return [
      ResponsiveGrid(
        minItemWidth: 210,
        children: [
          StatCard(
            label: 'إجمالي المفوتر',
            value: formatMoney(invoiced),
            icon: Icons.request_page_rounded,
            tone: AppColors.accent,
          ),
          StatCard(
            label: 'المحصّل',
            value: formatMoney(collected),
            icon: Icons.check_circle_outline_rounded,
            tone: AppColors.success,
          ),
          StatCard(
            label: 'المتبقي',
            value: formatMoney(remaining),
            icon: Icons.pending_actions_rounded,
            tone: AppColors.error,
          ),
          StatCard(
            label: 'فواتير صدرت في ${monthLabel(_month)}',
            value: '${_int(f['issued_in_month_count'])}',
            sub: formatMoney(_num(f['issued_in_month_total'])),
            icon: Icons.event_note_rounded,
            tone: AppColors.info,
          ),
        ],
      ),
      const SizedBox(height: 14),
      SectionCard(
        title: 'نسبة التحصيل',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 12,
                color: AppColors.success,
                backgroundColor: AppColors.neutralSoft,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${(fraction * 100).toStringAsFixed(0)}% من إجمالي المفوتر تم تحصيله',
              style: const TextStyle(fontSize: 13, color: AppColors.onSurfaceVariant),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      SectionCard(
        title: 'الفواتير حسب الحالة',
        child: byStatus.isEmpty
            ? const EmptyState(title: 'لا توجد فواتير', icon: Icons.request_page_outlined)
            : Column(
                children: [
                  for (final e in byStatus.entries)
                    _ValueRow(
                      label: '${statusLabel(kInvoiceStatusLabel, e.key)} (${_int(_map(e.value)['count'])})',
                      value: formatMoney(_num(_map(e.value)['amount'])),
                    ),
                ],
              ),
      ),
      const SizedBox(height: 14),
      SectionCard(
        title: 'أعلى المبالغ المتبقية',
        hint: 'أولياء أمور عليهم مبالغ غير مسدّدة',
        child: debtors.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('لا توجد مبالغ متبقية.'),
              )
            : Column(
                children: [
                  for (final d in debtors)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_map(d)['name'] ?? '—'}',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  '${_map(d)['phone'] ?? ''} • ${_int(_map(d)['invoices'])} فاتورة',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            formatMoney(_num(_map(d)['remaining'])),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    ];
  }

  // ── الاشتراكات ─────────────────────────────────────────────────────────────

  List<Widget> _subscriptions(Map<String, dynamic> s) {
    return [
      ResponsiveGrid(
        minItemWidth: 210,
        children: [
          StatCard(
            label: 'إجمالي الاشتراكات',
            value: '${_int(s['total'])}',
            icon: Icons.receipt_long_rounded,
            tone: AppColors.primary,
          ),
          StatCard(
            label: 'جديدة في ${monthLabel(_month)}',
            value: '${_int(s['new_in_month'])}',
            icon: Icons.add_circle_outline_rounded,
            tone: AppColors.info,
          ),
          StatCard(
            label: 'تنتهي خلال 30 يوماً',
            value: '${_int(s['expiring_30'])}',
            icon: Icons.event_rounded,
            tone: AppColors.warning,
          ),
          StatCard(
            label: 'نشطة تجاوزت تاريخ النهاية',
            value: '${_int(s['expired_active'])}',
            icon: Icons.event_busy_rounded,
            tone: AppColors.error,
          ),
        ],
      ),
      const SizedBox(height: 14),
      _distribution('حسب الحالة', _map(s['by_status']), (k) => statusLabel(kSubscriptionStatusLabel, k)),
      const SizedBox(height: 14),
      _distribution('نوع الرحلة (النشطة)', _map(s['by_trip_type']), (k) => statusLabel(kTripTypeLabel, k)),
      const SizedBox(height: 14),
      _distribution('مدة الاشتراك (النشطة)', _map(s['by_period']), (k) => k),
    ];
  }

  // ── العملاء ────────────────────────────────────────────────────────────────

  List<Widget> _clients(Map<String, dynamic> c, Map<String, dynamic> s) {
    final schools = (s['by_school'] is List) ? (s['by_school'] as List) : const [];
    final total = schools.fold<int>(0, (a, e) => a + _int(_map(e)['count']));
    return [
      ResponsiveGrid(
        minItemWidth: 210,
        children: [
          StatCard(
            label: 'أولياء الأمور',
            value: '${_int(c['parents'])}',
            icon: Icons.family_restroom_rounded,
            tone: AppColors.info,
          ),
          StatCard(
            label: 'المؤسسات',
            value: '${_int(c['institutions'])}',
            icon: Icons.apartment_rounded,
            tone: AppColors.accent,
          ),
          StatCard(
            label: 'الأبناء المسجّلون',
            value: '${_int(c['children'])}',
            icon: Icons.child_care_rounded,
            tone: AppColors.primary,
          ),
          StatCard(
            label: 'عملاء باشتراك نشط',
            value: '${_int(c['with_active'])}',
            sub: 'بدون اشتراك: ${_int(c['without_subscription'])}',
            icon: Icons.verified_user_outlined,
            tone: AppColors.success,
          ),
        ],
      ),
      const SizedBox(height: 14),
      SectionCard(
        title: 'الاشتراكات النشطة حسب المدرسة',
        hint: 'أعلى 10 مدارس',
        child: schools.isEmpty
            ? const EmptyState(title: 'لا توجد بيانات', icon: Icons.school_outlined)
            : Column(
                children: [
                  for (final e in schools)
                    _BarRow(
                      label: '${_map(e)['name']}',
                      count: _int(_map(e)['count']),
                      total: total,
                    ),
                ],
              ),
      ),
    ];
  }

  // ── التشغيل ────────────────────────────────────────────────────────────────

  List<Widget> _operations(Map<String, dynamic> o) {
    final trips = _map(o['trips_by_status']);
    final complaints = _map(o['complaints_by_status']);
    return [
      ResponsiveGrid(
        minItemWidth: 210,
        children: [
          StatCard(
            label: 'رحلات ${monthLabel(_month)}',
            value: '${_int(o['trips_total'])}',
            icon: Icons.directions_bus_rounded,
            tone: AppColors.primary,
          ),
          StatCard(
            label: 'المكتملة',
            value: '${_int(trips['completed'])}',
            icon: Icons.task_alt_rounded,
            tone: AppColors.success,
          ),
          StatCard(
            label: 'الملغاة',
            value: '${_int(trips['cancelled'])}',
            icon: Icons.cancel_outlined,
            tone: AppColors.error,
          ),
          StatCard(
            label: 'الشكاوى',
            value: '${_int(o['complaints_total'])}',
            sub: 'المفتوحة: ${_int(o['complaints_open'])}',
            icon: Icons.support_agent_rounded,
            tone: AppColors.warning,
          ),
        ],
      ),
      const SizedBox(height: 14),
      _distribution('الرحلات حسب الحالة', trips, (k) => statusLabel(kTripStatusLabel, k)),
      const SizedBox(height: 14),
      _distribution('الشكاوى حسب الحالة', complaints, (k) => statusLabel(kComplaintStatusLabel, k)),
    ];
  }

  Widget _distribution(String title, Map<String, dynamic> data, String Function(String) label) {
    final total = data.values.fold<int>(0, (a, v) => a + _int(v));
    return SectionCard(
      title: title,
      child: data.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('لا توجد بيانات.'),
            )
          : Column(
              children: [
                for (final e in data.entries)
                  _BarRow(label: label(e.key), count: _int(e.value), total: total),
              ],
            ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({required this.label, required this.count, required this.total});

  final String label;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final fraction = total > 0 ? count / total : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              Text('$count', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 7,
              color: AppColors.accent,
              backgroundColor: AppColors.neutralSoft,
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertLine extends StatelessWidget {
  const _AlertLine({required this.text, required this.icon, required this.color});

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
