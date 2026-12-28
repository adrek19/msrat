import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/format.dart';

/// بيانات تقارير التصدير (PDF): نطاق عام (شهر كامل) أو خاص (عميل وفترة)، ونوع البيانات.
/// تُقرأ بجلسة المدير نفسها فتحكمها سياسات RLS، كما في بقية شاشات اللوحة.

enum ReportScope { general, specific }

enum ReportKind { operations, financial, subscriptions }

class ReportCustomer {
  const ReportCustomer({required this.id, required this.name, required this.phone});

  final String id;
  final String name;
  final String phone;
}

class ReportRequest {
  const ReportRequest({
    required this.scope,
    required this.kind,
    required this.from,
    required this.to,
    this.month,
    this.customer,
  });

  final ReportScope scope;
  final ReportKind kind;

  /// yyyy-MM-dd (شامل)
  final String from;

  /// yyyy-MM-dd (شامل)
  final String to;

  /// yyyy-MM للتقرير العام
  final String? month;

  /// للتقرير الخاص
  final ReportCustomer? customer;
}

class ReportKpi {
  const ReportKpi(this.label, this.value);

  final String label;
  final String value;
}

/// جدول التقرير بترتيب منطقي (العمود الأول هو الأيمن عند العرض، والمعالجة تتم في الـ PDF).
class ReportTable {
  const ReportTable({
    required this.title,
    required this.headers,
    required this.rows,
    required this.kpis,
    required this.landscape,
    this.totals,
    this.note,
  });

  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<ReportKpi> kpis;
  final List<String>? totals;
  final String? note;
  final bool landscape;
}

const _pageSize = 1000;
const _maxRows = 5000;
const _chunkSize = 200;
const _tripCols = 'id,trip_date,start_time,status,trip_direction,started_late,route_id,driver_id,vehicle_id';
const _subCols =
    'id,child_id,subscriber_name,school_university_id,trip_type,status,start_date,end_date,created_at';

typedef _Page = Future<List<Map<String, dynamic>>> Function(int from, int to);

class ReportExportRepository {
  ReportExportRepository({SupabaseClient? client}) : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// عملاء الجهة (أولياء أمور ومؤسسات) لاختيارهم في التقرير الخاص.
  Future<List<ReportCustomer>> customers(String entityId) async {
    final rows = await _client
        .from('profiles')
        .select('id,full_name,phone_number')
        .eq('employing_entity_id', entityId)
        .inFilter('account_type', ['parent', 'institution'])
        .order('full_name')
        .limit(1500);
    return rows
        .map((r) => ReportCustomer(
              id: '${r['id']}',
              name: '${r['full_name'] ?? ''}'.trim().isEmpty ? '—' : '${r['full_name']}'.trim(),
              phone: '${r['phone_number'] ?? ''}',
            ))
        .toList();
  }

  /// رابط شعار الجهة إن كان محفوظاً كرابط مطلق؛ وإلا null.
  Future<String?> entityLogoUrl(String entityId) async {
    final row = await _client
        .from('employing_entities')
        .select('logo_path')
        .eq('id', entityId)
        .maybeSingle();
    final v = row?['logo_path'];
    return v is String && v.startsWith('http') ? v : null;
  }

  Future<ReportTable> build(ReportRequest r) {
    switch (r.kind) {
      case ReportKind.operations:
        return _operations(r);
      case ReportKind.financial:
        return _financial(r);
      case ReportKind.subscriptions:
        return _subscriptions(r);
    }
  }

  // ── التشغيل ─────────────────────────────────────────────────────────────────

  Future<ReportTable> _operations(ReportRequest r) async {
    final customer = r.customer;
    List<Map<String, dynamic>> trips;
    final beneficiaries = <String, List<String>>{};

    if (customer == null) {
      trips = await _fetchAll((f, t) async => await _client
          .from('daily_trips')
          .select(_tripCols)
          .gte('trip_date', r.from)
          .lte('trip_date', r.to)
          .order('trip_date')
          .order('start_time')
          .range(f, t));
    } else {
      final subs = await _customerSubscriptions(customer.id);
      final subById = {for (final s in subs) '${s['id']}': s};
      final childNames = await _names('children', 'full_name',
          subs.map((s) => s['child_id']).whereType<String>());
      final links = await _inChunks(
        subById.keys.toList(),
        (chunk) async => await _client
            .from('trip_subscribers')
            .select('daily_trip_id,subscription_id')
            .inFilter('subscription_id', chunk),
      );
      for (final link in links) {
        final sub = subById['${link['subscription_id']}'];
        if (sub == null) continue;
        final childId = sub['child_id'];
        final name = (childId is String ? childNames[childId] : null) ?? '${sub['subscriber_name'] ?? '—'}';
        final list = beneficiaries.putIfAbsent('${link['daily_trip_id']}', () => <String>[]);
        if (!list.contains(name)) list.add(name);
      }
      final tripIds = beneficiaries.keys.toList();
      trips = await _inChunks(
        tripIds,
        (chunk) async => await _client
            .from('daily_trips')
            .select(_tripCols)
            .inFilter('id', chunk)
            .gte('trip_date', r.from)
            .lte('trip_date', r.to),
      );
      trips.sort((a, b) {
        final byDate = '${a['trip_date']}'.compareTo('${b['trip_date']}');
        return byDate != 0
            ? byDate
            : '${a['start_time']}'.compareTo('${b['start_time']}');
      });
    }

    final routes = await _names('routes', 'name_ar', trips.map((t) => t['route_id']).whereType<String>());
    final drivers = await _names('profiles', 'full_name', trips.map((t) => t['driver_id']).whereType<String>());
    final plates = customer == null
        ? await _names('vehicles', 'plate_number', trips.map((t) => t['vehicle_id']).whereType<String>())
        : <String, String>{};

    final rows = <List<String>>[];
    for (final t in trips) {
      final date = '${t['trip_date']}';
      final time = _hhmm('${t['start_time']}');
      final route = routes['${t['route_id']}'] ?? '—';
      final direction = statusLabel(kTripDirectionLabel, '${t['trip_direction']}');
      final driver = drivers['${t['driver_id']}'] ?? '—';
      final status = statusLabel(kTripStatusLabel, '${t['status']}');
      if (customer != null) {
        final who = beneficiaries['${t['id']}']?.join('، ') ?? '—';
        rows.add([date, time, route, direction, driver, status, who]);
      } else {
        rows.add([
          date,
          time,
          route,
          direction,
          driver,
          plates['${t['vehicle_id']}'] ?? '—',
          status,
          t['started_late'] == true ? 'نعم' : 'لا',
        ]);
      }
    }

    final completed = trips.where((t) => t['status'] == 'completed').length;
    final cancelled = trips.where((t) => '${t['status']}'.contains('cancel')).length;
    final late = trips.where((t) => t['started_late'] == true).length;

    return ReportTable(
      title: 'تقرير التشغيل',
      headers: customer != null
          ? ['التاريخ', 'الوقت', 'المسار', 'الاتجاه', 'السائق', 'الحالة', 'المستفيدون']
          : ['التاريخ', 'الوقت', 'المسار', 'الاتجاه', 'السائق', 'الحافلة', 'الحالة', 'متأخرة'],
      rows: rows,
      kpis: [
        ReportKpi('إجمالي الرحلات', '${trips.length}'),
        ReportKpi('مكتملة', '$completed'),
        ReportKpi('ملغاة', '$cancelled'),
        ReportKpi('بدء متأخر', '$late'),
      ],
      landscape: true,
      note: _capNote(trips.length),
    );
  }

  // ── المالي ──────────────────────────────────────────────────────────────────

  Future<ReportTable> _financial(ReportRequest r) async {
    List<Map<String, dynamic>> invoices;
    const cols = 'id,invoice_number,amount,status,created_at,due_date,subscription_id';
    if (r.customer == null) {
      invoices = await _fetchAll((f, t) async => await _client
          .from('invoices')
          .select(cols)
          .gte('created_at', _tsStart(r.from))
          .lte('created_at', _tsEnd(r.to))
          .order('created_at')
          .range(f, t));
    } else {
      final subs = await _customerSubscriptions(r.customer!.id);
      invoices = await _inChunks(
        subs.map((s) => '${s['id']}').toList(),
        (chunk) async => await _client
            .from('invoices')
            .select(cols)
            .inFilter('subscription_id', chunk)
            .gte('created_at', _tsStart(r.from))
            .lte('created_at', _tsEnd(r.to)),
      );
      invoices.sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
    }

    final subNames = await _names(
      'subscriptions',
      'subscriber_name',
      invoices.map((i) => i['subscription_id']).whereType<String>(),
    );

    var billed = 0.0;
    var collected = 0.0;
    var rejected = 0;
    final rows = <List<String>>[];
    for (final i in invoices) {
      final amount = _num(i['amount']);
      final status = '${i['status']}';
      if (status == 'rejected') {
        rejected++;
      } else {
        billed += amount;
        if (status == 'paid') collected += amount;
      }
      rows.add([
        '${i['invoice_number'] ?? '—'}',
        subNames['${i['subscription_id']}'] ?? '—',
        _money(amount),
        statusLabel(kInvoiceStatusLabel, status),
        _riyadhDay(i['created_at'] as String?),
        '${i['due_date'] ?? '—'}',
      ]);
    }

    return ReportTable(
      title: 'التقرير المالي',
      headers: ['رقم الفاتورة', 'المشترك', 'المبلغ (ر.س)', 'الحالة', 'تاريخ الإنشاء', 'الاستحقاق'],
      rows: rows,
      kpis: [
        ReportKpi('عدد الفواتير', '${invoices.length}'),
        ReportKpi('إجمالي المفوتر', _money(billed)),
        ReportKpi('المحصّل', _money(collected)),
        ReportKpi('المتبقي', _money(billed - collected)),
      ],
      totals: ['الإجمالي', '', _money(billed), 'مرفوضة: $rejected', '', ''],
      landscape: false,
      note: _capNote(invoices.length),
    );
  }

  // ── الاشتراكات والمدارس ─────────────────────────────────────────────────────

  Future<ReportTable> _subscriptions(ReportRequest r) async {
    List<Map<String, dynamic>> subs;
    if (r.customer == null) {
      subs = await _fetchAll((f, t) async => await _client
          .from('subscriptions')
          .select(_subCols)
          .gte('created_at', _tsStart(r.from))
          .lte('created_at', _tsEnd(r.to))
          .order('created_at')
          .range(f, t));
    } else {
      subs = await _fetchAll((f, t) async => await _client
          .from('subscriptions')
          .select(_subCols)
          .eq('user_id', r.customer!.id)
          .gte('created_at', _tsStart(r.from))
          .lte('created_at', _tsEnd(r.to))
          .order('created_at')
          .range(f, t));
    }

    final children = await _names('children', 'full_name', subs.map((s) => s['child_id']).whereType<String>());
    final schools = await _names(
      'schools_universities',
      'name_ar',
      subs.map((s) => s['school_university_id']).whereType<String>(),
    );

    int count(String status) => subs.where((s) => s['status'] == status).length;
    const tripTypes = kTripTypeLabel;

    final rows = subs.map((s) {
      final childId = s['child_id'];
      final schoolId = s['school_university_id'];
      return [
        '${s['subscriber_name'] ?? '—'}',
        (childId is String ? children[childId] : null) ?? '—',
        (schoolId is String ? schools[schoolId] : null) ?? '—',
        tripTypes[s['trip_type']] ?? '${s['trip_type'] ?? '—'}',
        statusLabel(kSubscriptionStatusLabel, '${s['status']}'),
        '${s['start_date'] ?? '—'}',
        '${s['end_date'] ?? '—'}',
      ];
    }).toList();

    return ReportTable(
      title: 'تقرير الاشتراكات والمدارس',
      headers: ['المشترك', 'الطالب', 'المدرسة / الجامعة', 'نوع الرحلة', 'الحالة', 'البداية', 'النهاية'],
      rows: rows,
      kpis: [
        ReportKpi('إجمالي الاشتراكات', '${subs.length}'),
        ReportKpi('نشطة', '${count('active')}'),
        ReportKpi('قيد المراجعة', '${count('under_review')}'),
        ReportKpi('منتهية', '${count('expired')}'),
      ],
      landscape: true,
      note: _capNote(subs.length),
    );
  }

  // ── مساعدات ─────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> _customerSubscriptions(String customerId) {
    return _fetchAll((f, t) async => await _client
        .from('subscriptions')
        .select('id,child_id,subscriber_name')
        .eq('user_id', customerId)
        .order('created_at')
        .range(f, t));
  }

  /// يجلب كل الصفوف صفحةً صفحةً حتى السقف، لتجاوز حد الصفحة الافتراضي للخادم.
  Future<List<Map<String, dynamic>>> _fetchAll(_Page page) async {
    final out = <Map<String, dynamic>>[];
    for (var offset = 0; offset < _maxRows; offset += _pageSize) {
      final rows = await page(offset, offset + _pageSize - 1);
      out.addAll(rows);
      if (rows.length < _pageSize) break;
    }
    return out.length > _maxRows ? out.sublist(0, _maxRows) : out;
  }

  Future<List<Map<String, dynamic>>> _inChunks(
    List<String> ids,
    Future<List<Map<String, dynamic>>> Function(List<String> chunk) query,
  ) async {
    final unique = ids.toSet().toList();
    final out = <Map<String, dynamic>>[];
    for (var i = 0; i < unique.length; i += _chunkSize) {
      final end = (i + _chunkSize < unique.length) ? i + _chunkSize : unique.length;
      out.addAll(await query(unique.sublist(i, end)));
    }
    return out;
  }

  /// خريطة id → قيمة عمود من جدول، بالتقسيم لتفادي طول الاستعلام.
  Future<Map<String, String>> _names(String table, String column, Iterable<String> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return {};
    final rows = await _inChunks(
      list,
      (chunk) async => await _client.from(table).select('id,$column').inFilter('id', chunk),
    );
    return {for (final r in rows) '${r['id']}': '${r[column] ?? ''}'};
  }

  String? _capNote(int count) => count >= _maxRows
      ? 'تم عرض أول ${_maxRows.toString()} سجل فقط — اضبط الفترة لتحصل على التقرير كاملاً.'
      : null;
}

// تُرسَل الحدود بصيغة UTC (Z) لأن علامة «+» في «+03:00» تُفسَّر مسافةً داخل رابط الاستعلام
// فيرفضها الخادم (طلب غير صالح) وينهار التقرير المالي وتقرير الاشتراكات.
String _tsStart(String day) => DateTime.parse('${day}T00:00:00+03:00').toUtc().toIso8601String();

String _tsEnd(String day) => DateTime.parse('${day}T23:59:59.999+03:00').toUtc().toIso8601String();

String _hhmm(String time) => time.length >= 5 ? time.substring(0, 5) : time;

num _num(dynamic v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

String _money(num value) {
  final fixed = value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
  return fixed;
}

String _riyadhDay(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  if (d == null) return '—';
  final r = d.toUtc().add(const Duration(hours: 3));
  return '${r.year}-${twoDigits(r.month)}-${twoDigits(r.day)}';
}
