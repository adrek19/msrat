import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../utils/format.dart';

/// رسالة خطأ عربية قابلة للعرض من استثناءات Supabase (رسائل RPC تصل كما هي).
String friendlyError(Object error) {
  if (error is PostgrestException) {
    final msg = error.message.trim();
    if (msg.isNotEmpty) return msg;
  }
  if (error is StorageException) {
    final msg = error.message.trim();
    if (msg.isNotEmpty) return msg;
  }
  final text = error.toString();
  final match = RegExp(r'message:\s*([^,}]+)').firstMatch(text);
  final extracted = match?.group(1)?.trim();
  if (extracted != null && extracted.isNotEmpty && extracted != 'null') return extracted;
  return 'تعذّر تنفيذ العملية — تحقق من الاتصال وحاول مجدداً';
}

/// كل قراءات لوحة التحكم تمر عبر جلسة المدير (المفتاح العام anon) وليس مفتاح
/// الخدمة، حتى تكون سياسات RLS في قاعدة البيانات هي الضامن الأخير للعزل بين
/// الجهات. نضيف شرط الجهة صراحةً حيث ينطبق كطبقة إضافية، وكل عمليات الكتابة
/// تمر عبر دوال RPC آمنة تتحقق من `my_entity_id()`.
class ManagerRepository {
  ManagerRepository({SupabaseClient? client}) : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const int pageSize = 25;

  String _str(dynamic value, [String fallback = '']) {
    if (value == null) return fallback;
    return value is String ? value : value.toString();
  }

  String? _strOrNull(dynamic value) {
    if (value == null) return null;
    final s = value is String ? value : value.toString();
    return s.isEmpty ? null : s;
  }

  int _int(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  double _double(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0.0;
  }

  double? _doubleOrNull(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse('$value');
  }

  String _sanitizeSearch(String raw) {
    return raw.replaceAll(RegExp(r'[,%_()]'), ' ').trim();
  }

  // ── الرئيسية ────────────────────────────────────────────────────────────────

  Future<HomeData> fetchHome(String entityId) async {
    final today = riyadhToday();
    final clientsF = _client
        .from('profiles')
        .select('id')
        .inFilter('account_type', const ['parent', 'institution'])
        .eq('employing_entity_id', entityId)
        .count(CountOption.exact);
    final subsF = _client
        .from('subscriptions')
        .select('id')
        .eq('status', 'active')
        .count(CountOption.exact);
    final invoicesF = _client
        .from('invoices')
        .select('amount,status')
        .inFilter('status', ['pending', 'under_review']);
    final tripsF = tripsForDate(today);
    final complaintsF = _client
        .from('complaints')
        .select('id')
        .neq('status', 'closed')
        .count(CountOption.exact);
    final pendingSubsF = _client
        .from('subscriptions')
        .select('id')
        .eq('status', 'under_review')
        .count(CountOption.exact);
    final overdueInvoicesF = _client
        .from('invoices')
        .select('id')
        .eq('status', 'pending')
        .lt('due_date', today)
        .count(CountOption.exact);
    final notificationsF = _client
        .from('notifications')
        .select('id,title,body,type,created_at')
        .order('created_at', ascending: false)
        .limit(8);

    final clientsRes = await clientsF;
    final subsRes = await subsF;
    final invoicesRes = await invoicesF;
    final trips = await tripsF;
    final complaintsRes = await complaintsF;
    final pendingSubsRes = await pendingSubsF;
    final overdueInvoicesRes = await overdueInvoicesF;
    final notificationsRes = await notificationsF;
    final invoiceRows = invoicesRes as List<dynamic>;
    double unpaidTotal = 0;
    for (final row in invoiceRows) {
      final map = row as Map<String, dynamic>;
      unpaidTotal += _double(map['amount']);
    }

    final stats = HomeStats(
      clients: clientsRes.count,
      activeSubscriptions: subsRes.count,
      tripsToday: trips.length,
      lateTrips: trips.where((t) => t.startedLate).length,
      unpaidInvoices: invoiceRows.length,
      unpaidInvoicesTotal: unpaidTotal,
      openComplaints: complaintsRes.count,
      pendingSubscriptionRequests: pendingSubsRes.count,
      overdueInvoices: overdueInvoicesRes.count,
    );
    final activity = (notificationsRes as List<dynamic>)
        .whereType<Map>()
        .map((item) {
          final r = Map<String, dynamic>.from(item);
          return ActivityItem(
            id: _str(r['id']),
            title: _str(r['title']),
            body: _str(r['body']),
            type: _str(r['type']),
            createdAt: _strOrNull(r['created_at']),
          );
        })
        .toList();
    return HomeData(stats: stats, trips: trips, recentActivity: activity);
  }

  List<TodayTrip> _parseTrips(dynamic raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((item) {
      final r = Map<String, dynamic>.from(item);
      return TodayTrip(
        id: _str(r['id']),
        startTime: _str(r['start_time']),
        status: _str(r['status']),
        direction: _str(r['trip_direction']),
        vehicleName: _str(r['vehicle_name'], '—'),
        plateNumber: _str(r['plate_number'], '—'),
        subscribersCount: _int(r['subscribers_count']),
        startedLate: r['started_late'] == true,
        routeName: _str(r['route_name']),
        groupName: _str(r['group_name']),
        tripDate: _str(r['trip_date']),
        driverName: _str(r['driver_name']),
        driverPhone: _str(r['driver_phone']),
        capacity: _int(r['capacity']),
        lateReason: _str(r['late_reason']),
        routeId: _str(r['route_id']),
        routeDirection: _str(r['route_direction']),
        groupId: _str(r['group_id']),
        driverId: _str(r['driver_id']),
        vehicleId: _str(r['vehicle_id']),
        canEdit: r['can_edit'] == true,
        canDelete: r['can_delete'] == true,
      );
    }).toList();
  }

  // ── العملاء ─────────────────────────────────────────────────────────────────

  Future<ClientPage> listClients(
    String entityId, {
    required int page,
    String q = '',
    String? accountType, // null = الكل (أولياء أمور + مؤسسات)
  }) async {
    final safePage = page < 1 ? 1 : page;
    final from = (safePage - 1) * pageSize;
    final term = _sanitizeSearch(q);

    var query = _client
        .from('profiles')
        .select('id,full_name,phone_number,account_type,is_active,created_at')
        .eq('employing_entity_id', entityId);
    if (accountType != null && accountType.isNotEmpty) {
      query = query.eq('account_type', accountType);
    } else {
      query = query.inFilter('account_type', const ['parent', 'institution']);
    }
    if (term.isNotEmpty) {
      query = query.or('full_name.ilike.%$term%,phone_number.ilike.%$term%');
    }
    final res = await query
        .order('created_at', ascending: false)
        .order('id', ascending: true)
        .range(from, from + pageSize - 1)
        .count(CountOption.exact);

    final rows = res.data;
    final ids = rows.map((r) => _str(r['id'])).where((e) => e.isNotEmpty).toList();
    final parentIds = rows
        .where((r) => _str(r['account_type'], 'parent') != 'institution')
        .map((r) => _str(r['id']))
        .where((e) => e.isNotEmpty)
        .toList();
    final institutionIds = rows
        .where((r) => _str(r['account_type']) == 'institution')
        .map((r) => _str(r['id']))
        .where((e) => e.isNotEmpty)
        .toList();

    final childCount = <String, int>{};
    final workersCount = <String, int>{};
    final activeSubs = <String, int>{};
    if (ids.isNotEmpty) {
      final subsF = _client
          .from('subscriptions')
          .select('user_id')
          .inFilter('user_id', ids)
          .eq('status', 'active');
      final childrenF = parentIds.isEmpty
          ? null
          : _client.from('children').select('parent_id').inFilter('parent_id', parentIds);
      final workersF = institutionIds.isEmpty
          ? null
          : _client.from('institution_workers').select('user_id').inFilter('user_id', institutionIds);
      final subsRes = await subsF;
      final childrenRes = childrenF == null ? null : await childrenF;
      final workersRes = workersF == null ? null : await workersF;
      for (final row in (childrenRes ?? const <dynamic>[])) {
        final map = row as Map<String, dynamic>;
        final pid = _str(map['parent_id']);
        childCount[pid] = (childCount[pid] ?? 0) + 1;
      }
      for (final row in (workersRes ?? const <dynamic>[])) {
        final map = row as Map<String, dynamic>;
        final uid = _str(map['user_id']);
        workersCount[uid] = (workersCount[uid] ?? 0) + 1;
      }
      for (final row in (subsRes as List<dynamic>)) {
        final map = row as Map<String, dynamic>;
        final uid = _str(map['user_id']);
        activeSubs[uid] = (activeSubs[uid] ?? 0) + 1;
      }
    }

    final list = rows.map((r) {
      final id = _str(r['id']);
      return ClientRow(
        id: id,
        fullName: _str(r['full_name'], '—'),
        phone: _str(r['phone_number']),
        isActive: r['is_active'] != false,
        createdAt: _strOrNull(r['created_at']),
        childrenCount: childCount[id] ?? 0,
        workersCount: workersCount[id] ?? 0,
        accountType: _str(r['account_type'], 'parent'),
        activeSubscriptions: activeSubs[id] ?? 0,
      );
    }).toList();

    return ClientPage(
      rows: list,
      total: res.count,
      page: safePage,
      pageSize: pageSize,
    );
  }

  Future<ClientDetail?> getClient(String entityId, String clientId) async {
    final profileRes = await _client
        .from('profiles')
        .select('id,full_name,phone_number,account_type,is_active,created_at')
        .eq('id', clientId)
        .inFilter('account_type', const ['parent', 'institution'])
        .eq('employing_entity_id', entityId)
        .maybeSingle();
    if (profileRes == null) return null;

    final accountType = _str(profileRes['account_type'], 'parent');
    final isInstitution = accountType == 'institution';

    final subsF = _client
        .from('subscriptions')
        .select(
          'id,user_id,child_id,subscriber_name,status,trip_type,start_date,end_date,created_at,subscription_period_id',
        )
        .eq('user_id', clientId)
        .order('created_at', ascending: false);

    final childrenF = isInstitution
        ? null
        : _client
            .from('children')
            .select('id,full_name,gender,date_of_birth,custom_school_name')
            .eq('parent_id', clientId)
            .order('full_name', ascending: true);
    final workersF = !isInstitution
        ? null
        : _client
            .from('institution_workers')
            .select('id,worker_name,phone_number,group_id,subscription_id')
            .eq('user_id', clientId)
            .order('worker_name', ascending: true);
    final groupsF = !isInstitution
        ? null
        : _client.from('institution_worker_groups').select('id,name').eq('user_id', clientId);

    final subsRes = await subsF;
    final childrenRes = childrenF == null ? null : await childrenF;
    final workersRes = workersF == null ? null : await workersF;
    final groupsRes = groupsF == null ? null : await groupsF;

    final periods = await _fetchPeriods();
    final children = (childrenRes ?? const <Map<String, dynamic>>[]).map((raw) {
      final r = raw;
      return ChildRow(
        id: _str(r['id']),
        fullName: _str(r['full_name'], '—'),
        gender: _strOrNull(r['gender']),
        dateOfBirth: _strOrNull(r['date_of_birth']),
        customSchoolName: _strOrNull(r['custom_school_name']),
      );
    }).toList();

    final groupNames = <String, String>{};
    for (final map in (groupsRes ?? const <Map<String, dynamic>>[])) {
      groupNames[_str(map['id'])] = _str(map['name'], '—');
    }
    final workers = (workersRes ?? const <Map<String, dynamic>>[]).map((r) {
      final groupId = _strOrNull(r['group_id']);
      return InstitutionWorkerRow(
        id: _str(r['id']),
        workerName: _str(r['worker_name'], '—'),
        phone: _strOrNull(r['phone_number']),
        groupName: groupId == null ? null : groupNames[groupId],
      );
    }).toList();

    final childNames = {for (final c in children) c.id: c.fullName};
    final clientName = _str(profileRes['full_name'], '—');
    final subscriptions = subsRes.map((r) {
      final childId = _strOrNull(r['child_id']);
      final periodId = _strOrNull(r['subscription_period_id']);
      final period = periodId == null ? null : periods[periodId];
      return SubscriptionRow(
        id: _str(r['id']),
        userId: _str(r['user_id']),
        clientName: clientName,
        childId: childId,
        childName: childId == null ? null : childNames[childId],
        subscriberName: _str(r['subscriber_name'], '—'),
        status: _str(r['status']),
        tripType: _strOrNull(r['trip_type']),
        startDate: _strOrNull(r['start_date']),
        endDate: _strOrNull(r['end_date']),
        createdAt: _strOrNull(r['created_at']),
        periodName: period?.name,
        periodPrice: period?.price,
        periodDays: period?.days,
      );
    }).toList();

    final client = ClientRow(
      id: _str(profileRes['id']),
      fullName: clientName,
      phone: _str(profileRes['phone_number']),
      isActive: profileRes['is_active'] != false,
      createdAt: _strOrNull(profileRes['created_at']),
      childrenCount: children.length,
      workersCount: workers.length,
      accountType: accountType,
      activeSubscriptions: subscriptions.where((s) => s.status == 'active').length,
    );

    return ClientDetail(
      client: client,
      children: children,
      workers: workers,
      subscriptions: subscriptions,
    );
  }

  Future<Map<String, ({String name, double? price, int? days})>> _fetchPeriods() async {
    final res = await _client
        .from('subscription_periods')
        .select('id,name_ar,price,duration_days');
    final map = <String, ({String name, double? price, int? days})>{};
    for (final row in res) {
      final id = _str(row['id']);
      if (id.isEmpty) continue;
      map[id] = (
        name: _str(row['name_ar'], '—'),
        price: row['price'] == null ? null : _double(row['price']),
        days: row['duration_days'] == null ? null : _int(row['duration_days']),
      );
    }
    return map;
  }

  Future<Map<String, Map<String, dynamic>>> _fetchProfiles(Iterable<String> ids) async {
    final list = ids.where((e) => e.isNotEmpty).toSet().toList();
    final map = <String, Map<String, dynamic>>{};
    if (list.isEmpty) return map;
    final res = await _client
        .from('profiles')
        .select('id,full_name,phone_number,account_type')
        .inFilter('id', list);
    for (final row in res) {
      map[_str(row['id'])] = Map<String, dynamic>.from(row);
    }
    return map;
  }

  Future<Map<String, String>> _fetchChildNames(Iterable<String> ids) async {
    final list = ids.where((e) => e.isNotEmpty).toSet().toList();
    final map = <String, String>{};
    if (list.isEmpty) return map;
    final res = await _client.from('children').select('id,full_name').inFilter('id', list);
    for (final row in res) {
      map[_str(row['id'])] = _str(row['full_name'], '—');
    }
    return map;
  }

  Future<String?> _bankName(String? bankId) async {
    if (bankId == null || bankId.isEmpty) return null;
    final row = await _client.from('banks').select('bank_name_ar').eq('id', bankId).maybeSingle();
    return _strOrNull(row?['bank_name_ar']);
  }

  Future<String?> _signReceipt(String? stored) async {
    if (stored == null || stored.trim().isEmpty) return null;
    final key = toReceiptKey(stored);
    if (key.isEmpty) return null;
    if (key.startsWith('http://') || key.startsWith('https://')) return key;
    try {
      return await _client.storage.from('subscription-files').createSignedUrl(key, 300);
    } catch (_) {
      return null;
    }
  }

  Future<List<InvoiceRow>> _mapInvoices(
    List<Map<String, dynamic>> rows, {
    bool onlyAwaitingPayment = true,
  }) async {
    if (rows.isEmpty) return const [];
    final subIds = rows
        .map((r) => _strOrNull(r['subscription_id']))
        .whereType<String>()
        .toSet()
        .toList();
    final subs = <String, Map<String, dynamic>>{};
    if (subIds.isNotEmpty) {
      final res = await _client
          .from('subscriptions')
          .select('id,subscriber_name,user_id,status')
          .inFilter('id', subIds);
      for (final row in res) {
        subs[_str(row['id'])] = Map<String, dynamic>.from(row);
      }
    }
    final userIds = subs.values
        .map((s) => _strOrNull(s['user_id']))
        .whereType<String>()
        .toSet();
    final profiles = await _fetchProfiles(userIds);
    final bankIds = rows
        .map((r) => _strOrNull(r['bank_id']))
        .whereType<String>()
        .toSet()
        .toList();
    final bankNames = <String, String>{};
    if (bankIds.isNotEmpty) {
      final res = await _client.from('banks').select('id,bank_name_ar').inFilter('id', bankIds);
      for (final row in res) {
        final name = _strOrNull(row['bank_name_ar']);
        if (name != null) bankNames[_str(row['id'])] = name;
      }
    }
    final out = <InvoiceRow>[];
    for (final r in rows) {
      final subId = _strOrNull(r['subscription_id']);
      final sub = subId == null ? null : subs[subId];
      final subStatus = _strOrNull(sub?['status']);
      if (onlyAwaitingPayment &&
          subStatus != 'pending_payment' &&
          subStatus != 'accepted_pending_payment') {
        continue;
      }
      final userId = _strOrNull(sub?['user_id']);
      final profile = userId == null ? null : profiles[userId];
      final bankId = _strOrNull(r['bank_id']);
      out.add(
        InvoiceRow(
          id: _str(r['id']),
          invoiceNumber: _str(r['invoice_number'], '—'),
          amount: _double(r['amount']),
          status: _str(r['status']),
          dueDate: _strOrNull(r['due_date']),
          createdAt: _strOrNull(r['created_at']),
          hasReceipt: (_strOrNull(r['receipt_image_url']) ?? '').isNotEmpty,
          bankName: bankId == null ? null : bankNames[bankId],
          subscriberName: _str(sub?['subscriber_name'], '—'),
          subscriptionId: subId,
          customerName: _strOrNull(profile?['full_name']),
          customerPhone: _strOrNull(profile?['phone_number']),
          subscriptionStatus: subStatus,
        ),
      );
    }
    return out;
  }

  // ── الطلبات: طلبات الاشتراك الجديدة + الإيصالات قيد المراجعة ────────────────

  Future<RequestsData> fetchRequests() async {
    final periods = await _fetchPeriods();
    final subsRes = await _client
        .from('subscriptions')
        .select(
          'id,user_id,child_id,subscriber_name,status,trip_type,start_date,end_date,created_at,subscription_period_id',
        )
        .eq('status', 'under_review')
        .order('created_at', ascending: false)
        .limit(200);
    final subIds = subsRes.map((r) => _str(r['id'])).where((e) => e.isNotEmpty).toList();
    final invoiced = <String>{};
    if (subIds.isNotEmpty) {
      final invRes = await _client
          .from('invoices')
          .select('subscription_id')
          .inFilter('subscription_id', subIds);
      for (final row in invRes) {
        final sid = _str(row['subscription_id']);
        if (sid.isNotEmpty) invoiced.add(sid);
      }
    }
    final freshSubs = subsRes.where((r) => !invoiced.contains(_str(r['id']))).toList();
    final userIds = freshSubs.map((r) => _str(r['user_id'])).where((e) => e.isNotEmpty);
    final childIds = freshSubs.map((r) => _strOrNull(r['child_id'])).whereType<String>();
    final profiles = await _fetchProfiles(userIds);
    final childNames = await _fetchChildNames(childIds);

    final subRequests = freshSubs.map((r) {
      final userId = _str(r['user_id']);
      final profile = profiles[userId];
      final childId = _strOrNull(r['child_id']);
      final periodId = _strOrNull(r['subscription_period_id']);
      final period = periodId == null ? null : periods[periodId];
      return SubscriptionRow(
        id: _str(r['id']),
        userId: userId,
        clientName: _str(profile?['full_name'], '—'),
        childId: childId,
        childName: childId == null ? null : childNames[childId],
        subscriberName: _str(r['subscriber_name'], '—'),
        status: _str(r['status']),
        tripType: _strOrNull(r['trip_type']),
        startDate: _strOrNull(r['start_date']),
        endDate: _strOrNull(r['end_date']),
        createdAt: _strOrNull(r['created_at']),
        periodName: period?.name,
        periodPrice: period?.price,
        periodDays: period?.days,
        customerPhone: _strOrNull(profile?['phone_number']),
        customerAccountType: _strOrNull(profile?['account_type']),
      );
    }).toList();

    final invRes = await _client
        .from('invoices')
        .select(
          'id,invoice_number,amount,status,due_date,created_at,receipt_image_url,subscription_id,bank_id',
        )
        .eq('status', 'under_review')
        .order('created_at', ascending: false)
        .limit(100);
    final receiptCandidates = invRes
        .where((r) => (_strOrNull(r['receipt_image_url']) ?? '').isNotEmpty)
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    final receiptRequests = await _mapInvoices(receiptCandidates, onlyAwaitingPayment: true);

    final registrationRequests = await _fetchRegistrationRequests(periods);

    return RequestsData(
      subscriptionRequests: subRequests,
      receiptRequests: receiptRequests,
      registrationRequests: registrationRequests,
    );
  }

  Future<List<RegistrationRequestRow>> _fetchRegistrationRequests(
    Map<String, ({String name, double? price, int? days})> periods,
  ) async {
    final res = await _client
        .from('طلبات الاشتراكات المنفصلة')
        .select(
          'id,parent_full_name,parent_phone,child_full_name,child_gender,child_stage_label,trip_type,'
          'subscription_period_id,custom_school_name,schedule_file_url,notes,created_at',
        )
        .eq('status', 'pending')
        .order('created_at', ascending: false)
        .limit(100);
    return res.map((r) {
      final periodId = _strOrNull(r['subscription_period_id']);
      final period = periodId == null ? null : periods[periodId];
      return RegistrationRequestRow(
        id: _str(r['id']),
        parentFullName: _str(r['parent_full_name'], '—'),
        parentPhone: _str(r['parent_phone']),
        childFullName: _str(r['child_full_name'], '—'),
        createdAt: _strOrNull(r['created_at']),
        childGender: _strOrNull(r['child_gender']),
        childStageLabel: _strOrNull(r['child_stage_label']),
        tripType: _strOrNull(r['trip_type']),
        periodName: period?.name,
        customSchoolName: _strOrNull(r['custom_school_name']),
        scheduleFileUrl: _strOrNull(r['schedule_file_url']),
        notes: _strOrNull(r['notes']),
      );
    }).toList();
  }

  Future<String?> signRegistrationSchedule(String? stored) async {
    if (stored == null || stored.trim().isEmpty) return null;
    final key = stored.trim();
    if (key.startsWith('http://') || key.startsWith('https://')) return key;
    try {
      return await _client.storage.from('registration-schedules').createSignedUrl(key, 300);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> approveRegistrationRequest(
    String requestId,
    String password,
  ) async {
    final res = await _client.rpc('manager_approve_registration_request', params: {
      'p_request_id': requestId,
      'p_password': password,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> rejectRegistrationRequest(
    String requestId,
    String reason,
  ) async {
    final res = await _client.rpc('manager_reject_registration_request', params: {
      'p_request_id': requestId,
      'p_reason': reason,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<SubscriptionDetail?> getSubscriptionDetail(String id) async {
    final row = await _client
        .from('subscriptions')
        .select(
          'id,user_id,child_id,subscriber_name,status,rejection_reason,reviewed_at,start_date,end_date,created_at,trip_type,go_time,return_time,subscription_period_id,neighborhood_id,pickup_location_link,dropoff_location_link,school_university_id,workplace_id',
        )
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;

    final userId = _strOrNull(row['user_id']);
    final childId = _strOrNull(row['child_id']);
    final periodId = _strOrNull(row['subscription_period_id']);
    final neighborhoodId = _strOrNull(row['neighborhood_id']);
    final schoolId = _strOrNull(row['school_university_id']);
    final workplaceId = _strOrNull(row['workplace_id']);

    final periodF = periodId == null
        ? null
        : _client.from('subscription_periods').select('name_ar,price,duration_days').eq('id', periodId).maybeSingle();
    final customerF = userId == null
        ? null
        : _client.from('profiles').select('full_name,phone_number,account_type').eq('id', userId).maybeSingle();
    final childF = childId == null
        ? null
        : _client
            .from('children')
            .select('full_name,gender,custom_school_name,grade_id,school_university_id')
            .eq('id', childId)
            .maybeSingle();
    final areaF = neighborhoodId == null
        ? null
        : _client.from('neighborhoods').select('name_ar').eq('id', neighborhoodId).maybeSingle();
    final schoolF = schoolId == null
        ? null
        : _client.from('schools_universities').select('name_ar').eq('id', schoolId).maybeSingle();
    final workplaceF = workplaceId == null
        ? null
        : _client.from('workplaces').select('name_ar').eq('id', workplaceId).maybeSingle();
    final workersF = _client
        .from('institution_workers')
        .select('id,worker_name,phone_number,group_id')
        .eq('subscription_id', id)
        .order('worker_name', ascending: true);
    final invoicesF = _client
        .from('invoices')
        .select(
          'id,invoice_number,amount,status,due_date,created_at,receipt_image_url,subscription_id,bank_id',
        )
        .eq('subscription_id', id)
        .order('created_at', ascending: false);

    final period = periodF == null ? null : await periodF;
    final customer = customerF == null ? null : await customerF;
    final child = childF == null ? null : await childF;
    final area = areaF == null ? null : await areaF;
    final school = schoolF == null ? null : await schoolF;
    final workplace = workplaceF == null ? null : await workplaceF;
    final workersRes = await workersF;
    final invoicesRes = await invoicesF;

    String? childGrade;
    String? childSchool = _strOrNull(child?['custom_school_name']);
    final gradeId = _strOrNull(child?['grade_id']);
    final childSchoolId = _strOrNull(child?['school_university_id']);
    if (childSchool == null && childSchoolId != null) {
      final row = await _client
          .from('schools_universities')
          .select('name_ar')
          .eq('id', childSchoolId)
          .maybeSingle();
      childSchool = _strOrNull(row?['name_ar']);
    }
    if (gradeId != null) {
      final row = await _client.from('grades').select('name_ar').eq('id', gradeId).maybeSingle();
      childGrade = _strOrNull(row?['name_ar']);
    }

    final groupIds = workersRes.map((r) => _strOrNull(r['group_id'])).whereType<String>().toSet();
    final groupNames = <String, String>{};
    if (groupIds.isNotEmpty) {
      final groupsRes = await _client
          .from('institution_worker_groups')
          .select('id,name')
          .inFilter('id', groupIds.toList());
      for (final row in groupsRes) {
        groupNames[_str(row['id'])] = _str(row['name'], '—');
      }
    }
    final workers = workersRes.map((r) {
      final groupId = _strOrNull(r['group_id']);
      return InstitutionWorkerRow(
        id: _str(r['id']),
        workerName: _str(r['worker_name'], '—'),
        phone: _strOrNull(r['phone_number']),
        groupName: groupId == null ? null : groupNames[groupId],
      );
    }).toList();

    final invoiceRows = await _mapInvoices(
      invoicesRes.map((r) => Map<String, dynamic>.from(r)).toList(),
      onlyAwaitingPayment: false,
    );

    final destination = _strOrNull(school?['name_ar']) ?? _strOrNull(workplace?['name_ar']);
    return SubscriptionDetail(
      id: _str(row['id']),
      userId: userId ?? '',
      subscriberName: _str(row['subscriber_name'], '—'),
      status: _str(row['status']),
      rejectionReason: _strOrNull(row['rejection_reason']),
      reviewedAt: _strOrNull(row['reviewed_at']),
      createdAt: _strOrNull(row['created_at']),
      startDate: _strOrNull(row['start_date']),
      endDate: _strOrNull(row['end_date']),
      tripType: _strOrNull(row['trip_type']),
      goTime: _strOrNull(row['go_time']),
      returnTime: _strOrNull(row['return_time']),
      periodName: _strOrNull(period?['name_ar']),
      periodPrice: period?['price'] == null ? null : _double(period?['price']),
      periodDays: period?['duration_days'] == null ? null : _int(period?['duration_days']),
      customerName: _strOrNull(customer?['full_name']),
      customerPhone: _strOrNull(customer?['phone_number']),
      customerAccountType: _strOrNull(customer?['account_type']),
      homeLink: _strOrNull(row['pickup_location_link']) ?? _strOrNull(child?['pickup_location_link']),
      homeArea: _strOrNull(area?['name_ar']),
      destinationName: destination,
      destinationLink: _strOrNull(row['dropoff_location_link']),
      childName: _strOrNull(child?['full_name']),
      childGender: _strOrNull(child?['gender']),
      childSchool: childSchool,
      childGrade: childGrade,
      workers: workers,
      invoices: invoiceRows,
    );
  }

  // ── الفواتير ────────────────────────────────────────────────────────────────

  Future<InvoicePage> listInvoices({required int page, String? status}) async {
    final safePage = page < 1 ? 1 : page;
    final from = (safePage - 1) * pageSize;
    var query = _client
        .from('invoices')
        .select(
          'id,invoice_number,amount,status,due_date,created_at,receipt_image_url,subscription_id,bank_id',
        );
    if (status != null && status.isNotEmpty) {
      query = query.eq('status', status);
    }
    final res = await query
        .order('created_at', ascending: false)
        .order('id', ascending: true)
        .range(from, from + pageSize - 1)
        .count(CountOption.exact);
    final rows = await _mapInvoices(
      res.data.map((r) => Map<String, dynamic>.from(r)).toList(),
      onlyAwaitingPayment: false,
    );
    return InvoicePage(
      rows: rows,
      total: res.count,
      page: safePage,
      pageSize: pageSize,
    );
  }

  Future<InvoiceDetail?> getInvoiceDetail(String id) async {
    final row = await _client
        .from('invoices')
        .select(
          'id,invoice_number,amount,status,due_date,payment_date,period_start,period_end,created_at,rejection_reason,reviewed_at,receipt_image_url,subscription_id,bank_id',
        )
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;

    final subId = _strOrNull(row['subscription_id']);
    Map<String, dynamic>? sub;
    if (subId != null) {
      sub = await _client
          .from('subscriptions')
          .select('id,subscriber_name,user_id,subscription_period_id,status')
          .eq('id', subId)
          .maybeSingle();
    }
    final customerId = _strOrNull(sub?['user_id']);
    Map<String, dynamic>? customer;
    if (customerId != null) {
      customer = await _client
          .from('profiles')
          .select('full_name,phone_number,account_type')
          .eq('id', customerId)
          .maybeSingle();
    }
    final periodId = _strOrNull(sub?['subscription_period_id']);
    Map<String, dynamic>? period;
    if (periodId != null) {
      period = await _client
          .from('subscription_periods')
          .select('name_ar,duration_days')
          .eq('id', periodId)
          .maybeSingle();
    }
    final bankName = await _bankName(_strOrNull(row['bank_id']));
    final receiptImageUrl = _strOrNull(row['receipt_image_url']);
    final receiptUrl = await _signReceipt(receiptImageUrl);

    return InvoiceDetail(
      id: _str(row['id']),
      invoiceNumber: _str(row['invoice_number'], '—'),
      amount: _double(row['amount']),
      status: _str(row['status']),
      dueDate: _strOrNull(row['due_date']),
      paymentDate: _strOrNull(row['payment_date']),
      periodStart: _strOrNull(row['period_start']),
      periodEnd: _strOrNull(row['period_end']),
      createdAt: _strOrNull(row['created_at']),
      rejectionReason: _strOrNull(row['rejection_reason']),
      reviewedAt: _strOrNull(row['reviewed_at']),
      receiptImageUrl: receiptImageUrl,
      receiptUrl: receiptUrl,
      bankName: bankName,
      subscriptionId: subId,
      subscriberName: _str(sub?['subscriber_name'], '—'),
      subscriptionStatus: _strOrNull(sub?['status']),
      periodName: _strOrNull(period?['name_ar']),
      periodDays: period?['duration_days'] == null ? null : _int(period?['duration_days']),
      customerId: customerId,
      customerName: _strOrNull(customer?['full_name']),
      customerPhone: _strOrNull(customer?['phone_number']),
      customerAccountType: _strOrNull(customer?['account_type']),
    );
  }

  // ── إجراءات المدير (RPC آمنة تتحقق من الجهة في قاعدة البيانات) ──────────────

  Future<CreatedClient> createClient({
    required String accountType,
    required String fullName,
    required String phone,
    required String password,
    String? locationLink,
  }) async {
    final res = await _client.rpc('manager_create_client', params: {
      'p_account_type': accountType,
      'p_full_name': fullName,
      'p_phone': phone,
      'p_password': password,
      'p_location_link': (locationLink == null || locationLink.trim().isEmpty)
          ? null
          : locationLink.trim(),
    });
    final map = Map<String, dynamic>.from(res as Map);
    return CreatedClient(
      id: _str(map['id']),
      fullName: _str(map['full_name'], fullName),
      phone: _str(map['phone'], phone),
      accountType: _str(map['account_type'], accountType),
    );
  }

  Future<Map<String, dynamic>> approveSubscription(String subscriptionId, double amount) async {
    final res = await _client.rpc('manager_approve_subscription', params: {
      'p_subscription_id': subscriptionId,
      'p_amount': amount,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> rejectSubscription(String subscriptionId, String reason) async {
    final res = await _client.rpc('manager_reject_subscription', params: {
      'p_subscription_id': subscriptionId,
      'p_reason': reason,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> approveReceipt(String invoiceId) async {
    final res = await _client.rpc('manager_approve_receipt', params: {
      'p_invoice_id': invoiceId,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> rejectReceipt(String invoiceId, String reason) async {
    final res = await _client.rpc('manager_reject_receipt', params: {
      'p_invoice_id': invoiceId,
      'p_reason': reason,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> updateInvoice(
    String invoiceId,
    double amount,
    String dueDate, {
    String? periodStart,
    String? periodEnd,
  }) async {
    final res = await _client.rpc('manager_update_invoice', params: {
      'p_invoice_id': invoiceId,
      'p_amount': amount,
      'p_due_date': dueDate,
      'p_period_start': periodStart,
      'p_period_end': periodEnd,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> deleteInvoice(String invoiceId, String reason) async {
    final res = await _client.rpc('manager_delete_invoice', params: {
      'p_invoice_id': invoiceId,
      'p_reason': reason,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  // ── الاشتراكات ──────────────────────────────────────────────────────────────

  static const List<String> subscriptionStatuses = [
    'active',
    'under_review',
    'pending_payment',
    'accepted_pending_payment',
    'rejected',
    'pending_deletion',
    'expired',
    'deleted',
  ];

  Future<SubscriptionPage> listSubscriptions({
    required int page,
    String? status,
  }) async {
    final safePage = page < 1 ? 1 : page;
    final from = (safePage - 1) * pageSize;

    var query = _client
        .from('subscriptions')
        .select(
          'id,user_id,child_id,subscriber_name,status,trip_type,start_date,end_date,created_at,subscription_period_id',
        );
    if (status != null && status.isNotEmpty) {
      query = query.eq('status', status);
    }
    final res = await query
        .order('created_at', ascending: false)
        .range(from, from + pageSize - 1)
        .count(CountOption.exact);

    final rows = res.data;
    final userIds = rows.map((r) => _str(r['user_id'])).where((e) => e.isNotEmpty).toSet();
    final childIds = rows.map((r) => _strOrNull(r['child_id'])).whereType<String>().toSet();
    final periods = await _fetchPeriods();

    final profiles = await _fetchProfiles(userIds);
    final childNames = await _fetchChildNames(childIds);

    final list = rows.map((r) {
      final userId = _str(r['user_id']);
      final childId = _strOrNull(r['child_id']);
      final periodId = _strOrNull(r['subscription_period_id']);
      final period = periodId == null ? null : periods[periodId];
      final profile = profiles[userId];
      return SubscriptionRow(
        id: _str(r['id']),
        userId: userId,
        clientName: _str(profile?['full_name'], '—'),
        childId: childId,
        childName: childId == null ? null : childNames[childId],
        subscriberName: _str(r['subscriber_name'], '—'),
        status: _str(r['status']),
        tripType: _strOrNull(r['trip_type']),
        startDate: _strOrNull(r['start_date']),
        endDate: _strOrNull(r['end_date']),
        createdAt: _strOrNull(r['created_at']),
        periodName: period?.name,
        periodPrice: period?.price,
        periodDays: period?.days,
        customerPhone: _strOrNull(profile?['phone_number']),
        customerAccountType: _strOrNull(profile?['account_type']),
      );
    }).toList();

    return SubscriptionPage(
      rows: list,
      total: res.count,
      page: safePage,
      pageSize: pageSize,
    );
  }

  // ── التشغيل: رحلات اليوم والشكاوى ──────────────────────────────────────────

  Future<List<TodayTrip>> tripsForDate(String date) async {
    final res = await _client.rpc('manager_trips_for_date', params: {'p_date': date});
    return _parseTrips(res);
  }

  Future<List<TodayTrip>> todayTrips() => tripsForDate(riyadhToday());

  /// جميع رحلات الجهة المسجلة (القادمة أولاً ثم السابقة) للتعديل والحذف من شاشة «عرض الرحلات».
  Future<List<TodayTrip>> allTrips() async {
    final res = await _client.rpc('manager_all_trips');
    return _parseTrips(res);
  }

  /// خيارات جدولة رحلة جديدة لجهة المدير: المسارات/المجموعات، السائقون، الحافلات،
  /// والاشتراكات والموظفون غير المضافين إلى أي مجموعة (تُستخدم في إنشاء/تعديل المجموعات).
  Future<TripOptions> tripOptions() async {
    final res = await _client.rpc('manager_trip_options');
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};

    List<Map<String, dynamic>> asList(dynamic value) {
      if (value is! List) return const [];
      return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }

    return TripOptions(
      today: _str(map['today'], riyadhToday()),
      routes: asList(map['routes']).map((r) {
        return TripRouteOption(
          id: _str(r['id']),
          name: _str(r['name'], '—'),
          routeType: _str(r['route_type']),
          tripDirection: _str(r['trip_direction'], 'go'),
          groupId: _strOrNull(r['group_id']),
          groupName: _str(r['group_name']),
          destination: _str(r['destination']),
          stopsCount: _int(r['stops_count']),
        );
      }).toList(),
      drivers: asList(map['drivers']).map((d) {
        return TripDriverOption(
          id: _str(d['id']),
          name: _str(d['name'], '—'),
          phone: _str(d['phone']),
          driverNumber: _str(d['driver_number']),
          scope: _str(d['scope']),
        );
      }).toList(),
      vehicles: asList(map['vehicles']).map((v) {
        return TripVehicleOption(
          id: _str(v['id']),
          name: _str(v['name'], '—'),
          plateNumber: _str(v['plate_number'], '—'),
          vehicleType: _str(v['vehicle_type']),
          capacity: _int(v['capacity']),
          status: _str(v['status'], 'unknown'),
          approvalStatus: _str(v['approval_status'], 'registered'),
        );
      }).toList(),
      subscriptions: asList(map['subscriptions']).map((s) {
        return TripSubscriptionOption(
          id: _str(s['id']),
          subscriberName: _str(s['subscriber_name']),
          childName: _str(s['child_name']),
          schoolName: _str(s['school_name']),
          neighborhoodName: _str(s['neighborhood_name']),
          tripType: _str(s['trip_type']),
          pickupLat: _double(s['pickup_lat']),
          pickupLng: _double(s['pickup_lng']),
        );
      }).toList(),
      workers: asList(map['workers']).map((w) {
        return TripWorkerOption(
          id: _str(w['id']),
          workerName: _str(w['worker_name'], '—'),
          phone: _str(w['phone']),
          groupName: _str(w['group_name']),
          subscriptionId: _strOrNull(w['subscription_id']),
        );
      }).toList(),
    );
  }

  /// مجموعات الركاب التابعة لجهة المدير مع الأعضاء النشطين والمسارات (ذهاب/عودة).
  Future<List<PassengerGroup>> passengerGroups() async {
    final res = await _client.rpc('manager_passenger_groups');
    if (res is! List) return const [];
    return res.whereType<Map>().map((item) {
      return _parsePassengerGroup(Map<String, dynamic>.from(item));
    }).toList();
  }

  PassengerGroup _parsePassengerGroup(Map<String, dynamic> r) {
    List<Map<String, dynamic>> asList(dynamic value) {
      if (value is! List) return const [];
      return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }

    List<String> asStrings(dynamic value) {
      if (value is! List) return const [];
      return value.map((e) => _str(e)).where((e) => e.isNotEmpty).toList();
    }

    final routes = asList(r['routes']).map((route) {
      return PassengerGroupRoute(
        id: _str(route['id']),
        name: _str(route['name'], '—'),
        direction: _str(route['direction'], 'go'),
        routeType: _str(route['route_type']),
        destination: _str(route['destination']),
        stopsCount: _int(route['stops_count']),
        tripsCount: _int(route['trips_count']),
        isActive: route['is_active'] != false,
        createdAt: _str(route['created_at']),
      );
    }).toList();
    final members = asList(r['members']).map((m) {
      return PassengerGroupMember(
        id: _str(m['id']),
        name: _str(m['name']),
        subscriberName: _str(m['subscriber_name']),
        guardianName: _str(m['guardian_name']),
        phone: _str(m['phone']),
        tripType: _str(m['trip_type']),
        status: _str(m['status']),
        detail: _str(m['detail']),
        isActive: m['is_active'] == true,
        neighborhoodName: _str(m['neighborhood_name']),
        locationLink: _str(m['location_link']),
        pickupLat: _doubleOrNull(m['pickup_lat']),
        pickupLng: _doubleOrNull(m['pickup_lng']),
      );
    }).toList();
    final hasGo = r['has_go_route'] == true || routes.any((x) => x.isGoRoute);
    final hasReturn = r['has_return_route'] == true || routes.any((x) => x.isReturnRoute);
    return PassengerGroup(
      id: _str(r['id']),
      groupName: _str(r['group_name'], '—'),
      type: _str(r['type'], 'students'),
      notes: _str(r['notes']),
      createdAt: _str(r['created_at']),
      employingEntityId: _str(r['employing_entity_id']),
      subscriptionIds: asStrings(r['subscription_ids']),
      workerIds: asStrings(r['worker_ids']),
      members: members,
      routes: routes,
      hasGoRoute: hasGo,
      hasReturnRoute: hasReturn,
    );
  }

  /// إنشاء مجموعة ركاب جديدة (طلاب أو موظفون) دون إنشاء مسار — ترجع معرّف المجموعة.
  Future<String> createPassengerGroup({
    required String groupName,
    required String groupType,
    required List<String> subscriptionIds,
    required List<String> workerIds,
  }) async {
    final res = await _client.rpc('manager_create_passenger_group', params: {
      'p_group_name': groupName,
      'p_group_type': groupType,
      'p_subscription_ids': subscriptionIds,
      'p_worker_ids': workerIds,
    });
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
    final id = _str(map['id']).isNotEmpty ? _str(map['id']) : _str(map['group_id']);
    if (id.isEmpty) {
      throw StateError('تعذّر تحديد معرّف المجموعة المنشأة');
    }
    return id;
  }

  /// تعديل اسم مجموعة ركاب محفوظة وأعضائها مع الحفاظ على نوعها ومساراتها.
  Future<String> updatePassengerGroup({
    required String groupId,
    required String groupName,
    required List<String> subscriptionIds,
    required List<String> workerIds,
  }) async {
    final res = await _client.rpc('manager_update_passenger_group', params: {
      'p_group_id': groupId,
      'p_group_name': groupName,
      'p_subscription_ids': subscriptionIds,
      'p_worker_ids': workerIds,
    });
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
    final id = _str(map['id']).isNotEmpty ? _str(map['id']) : _str(map['group_id']);
    return id.isNotEmpty ? id : groupId;
  }

  /// حذف مجموعة ركاب محفوظة مع مساراتها ورحلاتها غير المبدوءة (يرفض الخادم
  /// الحذف إذا وُجدت رحلات بدأت/اكتملت أو شكاوى أو طلبات عرض مسار مرتبطة).
  Future<Map<String, dynamic>> deletePassengerGroup(String groupId) async {
    final res = await _client.rpc('manager_delete_passenger_group', params: {
      'p_group_id': groupId,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// جدولة رحلة لمجموعة قائمة عبر RPC آمنة: يُسمح لكل مجموعة برحلتين كحد أقصى
  /// (ذهاب وعودة)، وعند اتجاه «العودة» تُستبعد اشتراكات الطلاب «ذهاب فقط».
  Future<Map<String, dynamic>> createTripSchedule({
    required List<String> groupIds,
    required String routeName,
    required String direction,
    required String destinationName,
    required String startDate,
    required String endDate,
    required List<int> weekdays,
    required String startTime,
    required String driverId,
    required String vehicleId,
    List<String>? orderedSubscriptionIds,
  }) async {
    final normalizedTime = startTime.length == 5 ? '$startTime:00' : startTime;
    final res = await _client.rpc('manager_create_trip_schedule', params: {
      'p_group_ids': groupIds,
      'p_route_name': routeName,
      'p_direction': direction,
      'p_destination_name': destinationName.trim().isEmpty ? null : destinationName.trim(),
      'p_start_date': startDate,
      'p_end_date': endDate,
      'p_weekdays': weekdays,
      'p_start_time': normalizedTime,
      'p_driver_id': driverId,
      'p_vehicle_id': vehicleId,
      if (orderedSubscriptionIds != null) 'p_ordered_subscription_ids': orderedSubscriptionIds,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// إنشاء رحلة يومية جديدة لجهة المدير عبر RPC آمنة (تتحقق من الملكية والسعة والتعارض).
  Future<Map<String, dynamic>> createTrip({
    required String date,
    required String routeId,
    required String direction,
    required String startTime,
    required String driverId,
    required String vehicleId,
  }) async {
    final normalizedTime = startTime.length == 5 ? '$startTime:00' : startTime;
    final res = await _client.rpc('manager_create_trip', params: {
      'p_date': date,
      'p_route_id': routeId,
      'p_direction': direction,
      'p_start_time': normalizedTime,
      'p_driver_id': driverId,
      'p_vehicle_id': vehicleId,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// تعديل رحلة مجدولة (التاريخ، الوقت، الاتجاه، السائق، الحافلة) عبر RPC آمنة.
  Future<Map<String, dynamic>> updateTrip({
    required String tripId,
    required String date,
    required String startTime,
    required String direction,
    required String driverId,
    required String vehicleId,
  }) async {
    final normalizedTime = startTime.length == 5 ? '$startTime:00' : startTime;
    final res = await _client.rpc('manager_update_trip', params: {
      'p_trip_id': tripId,
      'p_trip_date': date,
      'p_start_time': normalizedTime,
      'p_direction': direction,
      'p_driver_id': driverId,
      'p_vehicle_id': vehicleId,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// حذف رحلة مجدولة (لم تبدأ بعد) عبر RPC آمنة.
  Future<Map<String, dynamic>> deleteTrip(String tripId) async {
    final res = await _client.rpc('manager_delete_trip', params: {
      'p_trip_id': tripId,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// تعديل جميع الرحلات غير المبدوءة لمسار واتجاه محددين (مع بقاء تاريخ كل رحلة).
  Future<Map<String, dynamic>> bulkUpdateTrips({
    required String routeId,
    required String fromDirection,
    required String direction,
    required String startTime,
    required String driverId,
    required String vehicleId,
  }) async {
    final normalizedTime = startTime.length == 5 ? '$startTime:00' : startTime;
    final res = await _client.rpc('manager_bulk_update_trips', params: {
      'p_route_id': routeId,
      'p_from_direction': fromDirection,
      'p_direction': direction,
      'p_start_time': normalizedTime,
      'p_driver_id': driverId,
      'p_vehicle_id': vehicleId,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// حذف جميع الرحلات القابلة للحذف لمسار واتجاه محددين.
  Future<Map<String, dynamic>> bulkDeleteTrips({
    required String routeId,
    required String direction,
  }) async {
    final res = await _client.rpc('manager_bulk_delete_trips', params: {
      'p_route_id': routeId,
      'p_direction': direction,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  Future<List<ComplaintRow>> listComplaints({int limit = 50}) async {
    final res = await _client
        .from('complaints')
        .select('id,user_id,type,description,status,admin_reply,created_at')
        .order('created_at', ascending: false)
        .limit(limit);

    final userIds = res.map((r) => _str(r['user_id'])).where((e) => e.isNotEmpty).toSet();
    final names = <String, String>{};
    if (userIds.isNotEmpty) {
      final profilesRes = await _client
          .from('profiles')
          .select('id,full_name')
          .inFilter('id', userIds.toList());
      for (final row in profilesRes) {
        names[_str(row['id'])] = _str(row['full_name'], '—');
      }
    }

    return res.map((r) {
      final userId = _str(r['user_id']);
      return ComplaintRow(
        id: _str(r['id']),
        userId: userId,
        clientName: names[userId] ?? '—',
        type: _str(r['type']),
        description: _str(r['description']),
        status: _str(r['status']),
        adminReply: _strOrNull(r['admin_reply']),
        createdAt: _strOrNull(r['created_at']),
      );
    }).toList();
  }

  // ── الأسطول ─────────────────────────────────────────────────────────────────

  Future<FleetData> fetchFleet(String entityId) async {
    final res = await _client.rpc('manager_fleet_overview');
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};

    List<Map<String, dynamic>> asList(dynamic value) {
      if (value is! List) return const [];
      return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }

    final vehicles = await Future.wait(asList(map['vehicles']).map((v) async {
      final rawImages = asList(v['images']);
      final images = await Future.wait(rawImages.map((img) async {
        final path = _str(img['path']);
        final url = await _signVehicleImage(path);
        return VehicleImageRow(
          id: _str(img['id']),
          path: path,
          sortOrder: _int(img['sort_order']),
          view: _str(img['view']),
          url: url,
        );
      }));
      return VehicleRow(
        id: _str(v['id']),
        name: _str(v['name'], '—'),
        plateNumber: _str(v['plate_number'], '—'),
        vehicleType: _strOrNull(v['vehicle_type']),
        capacity: _int(v['capacity']),
        status: _str(v['status'], 'unknown'),
        model: _strOrNull(v['model']),
        year: (v['year'] is num) ? (v['year'] as num).toInt() : int.tryParse('${v['year'] ?? ''}'),
        color: _str(v['color']),
        manufacturer: _str(v['manufacturer']),
        chassisNumber: _str(v['chassis_number']),
        approvalStatus: _str(v['approval_status'], 'registered'),
        notes: _str(v['notes']),
        createdAt: _strOrNull(v['created_at']),
        upcomingTrips: _int(v['upcoming_trips']),
        images: images,
      );
    }));

    final drivers = asList(map['drivers']).map((d) {
      final rawAvatar = _str(d['avatar_url']);
      String? avatarUrl;
      if (rawAvatar.isNotEmpty) {
        if (rawAvatar.startsWith('http://') || rawAvatar.startsWith('https://')) {
          avatarUrl = rawAvatar;
        } else {
          avatarUrl = _client.storage.from('avatars').getPublicUrl(rawAvatar);
        }
      }
      return DriverRow(
        id: _str(d['id']),
        fullName: _str(d['full_name'], '—'),
        phone: _str(d['phone']),
        driverNumber: _strOrNull(d['driver_number']),
        isActive: d['is_active'] != false,
        licenseNumber: _str(d['license_number']),
        scope: _str(d['scope']),
        avatarUrl: avatarUrl,
        createdAt: _strOrNull(d['created_at']),
        upcomingTrips: _int(d['upcoming_trips']),
      );
    }).toList();

    return FleetData(vehicles: vehicles, drivers: drivers);
  }

  Future<String?> _signVehicleImage(String path) async {
    if (path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    try {
      return await _client.storage.from('vehicles').createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  /// تحديث حالة حافلة تابعة للجهة (نشطة / صيانة / غير نشطة / متقاعدة).
  Future<Map<String, dynamic>> updateVehicleStatus(String vehicleId, String status) async {
    final res = await _client.rpc('manager_update_vehicle_status', params: {
      'p_vehicle_id': vehicleId,
      'p_status': status,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// حذف حافلة تابعة للجهة (يُرفض إن كانت مرتبطة برحلات أو مصروفات).
  Future<Map<String, dynamic>> deleteVehicle(String vehicleId) async {
    final res = await _client.rpc('manager_delete_vehicle', params: {
      'p_vehicle_id': vehicleId,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// تفعيل أو إيقاف سائق تابع للجهة.
  Future<Map<String, dynamic>> setDriverActive(String driverId, bool isActive) async {
    final res = await _client.rpc('manager_set_driver_active', params: {
      'p_driver_id': driverId,
      'p_is_active': isActive,
    });
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  // ── التقارير الشهرية ────────────────────────────────────────────────────────

  Future<MonthlyReport> monthlyReport(String entityId, String yearMonth) async {
    final range = monthRange(yearMonth);
    final startIso = '${range.start}T00:00:00+03:00';
    final nextIso = '${range.nextStart}T00:00:00+03:00';

    final clientsF = _client
        .from('profiles')
        .select('id')
        .inFilter('account_type', const ['parent', 'institution'])
        .eq('employing_entity_id', entityId)
        .count(CountOption.exact);
    final subsF = _client.from('subscriptions').select('status');
    final tripsF = _client
        .from('daily_trips')
        .select('status')
        .gte('trip_date', range.start)
        .lt('trip_date', range.nextStart);
    final complaintsF = _client
        .from('complaints')
        .select('status')
        .gte('created_at', startIso)
        .lt('created_at', nextIso);
    final invoicesF = _client
        .from('invoices')
        .select('status,amount')
        .gte('created_at', startIso)
        .lt('created_at', nextIso);

    final clientsRes = await clientsF;
    final subsRes = await subsF;
    final tripsRes = await tripsF;
    final complaintsRes = await complaintsF;
    final invoicesRes = await invoicesF;

    final byStatus = <String, int>{};
    for (final row in subsRes) {
      final status = _str(row['status'], 'unknown');
      byStatus[status] = (byStatus[status] ?? 0) + 1;
    }

    int tripsCompleted = 0;
    int tripsCancelled = 0;
    int tripsOther = 0;
    for (final row in tripsRes) {
      final status = _str(row['status']);
      if (status == 'completed') {
        tripsCompleted++;
      } else if (status == 'cancelled') {
        tripsCancelled++;
      } else {
        tripsOther++;
      }
    }

    int complaintsOpen = 0;
    for (final row in complaintsRes) {
      final status = _str(row['status']);
      if (status != 'resolved' && status != 'closed') complaintsOpen++;
    }

    int paidCount = 0;
    int unpaidCount = 0;
    double paidTotal = 0;
    double unpaidTotal = 0;
    for (final row in invoicesRes) {
      final status = _str(row['status']);
      final amount = _double(row['amount']);
      if (status == 'paid') {
        paidCount++;
        paidTotal += amount;
      } else if (status != 'rejected') {
        unpaidCount++;
        unpaidTotal += amount;
      }
    }

    return MonthlyReport(
      month: yearMonth,
      clients: clientsRes.count,
      totalSubscriptions: subsRes.length,
      subscriptionsByStatus: byStatus,
      tripsCompleted: tripsCompleted,
      tripsCancelled: tripsCancelled,
      tripsOther: tripsOther,
      complaintsTotal: complaintsRes.length,
      complaintsOpen: complaintsOpen,
      invoicesPaidCount: paidCount,
      invoicesPaidTotal: paidTotal,
      invoicesUnpaidCount: unpaidCount,
      invoicesUnpaidTotal: unpaidTotal,
    );
  }

  /// تقرير شامل مجمّع في قاعدة البيانات (بدون حد 1000 صف).
  Future<Map<String, dynamic>> reportSummary(String yearMonth) async {
    final res = await _client.rpc('manager_report_summary', params: {'p_month': yearMonth});
    if (res is Map) return Map<String, dynamic>.from(res);
    throw Exception('تعذّر تحميل التقرير');
  }

  // ── الإعدادات: بيانات الجهة ────────────────────────────────────────────────

  /// بيانات جهة المدير الحالي عبر RPC (بلا حاجة لتمرير entityId) — تُستخدم عند
  /// طباعة فاتورة أو سند من صفحة لا تحمل سياق الجهة.
  Future<EntityInfo?> fetchMyEntityInfo() async {
    final res = await _client.rpc('manager_my_entity_profile');
    if (res is! Map) return null;
    final row = Map<String, dynamic>.from(res);
    return EntityInfo(
      name: _str(row['name_ar'], '—'),
      ownerName: _str(row['owner_name'], '—'),
      phone: _str(row['phone_number']),
      email: _strOrNull(row['email']),
      website: _strOrNull(row['website']),
      city: _strOrNull(row['city']),
      address: _strOrNull(row['address']),
      crNumber: _strOrNull(row['cr_number']),
      vatNumber: _strOrNull(row['vat_number']),
      bankName: _strOrNull(row['bank_name']),
      bankAccountName: _strOrNull(row['bank_account_name']),
      iban: _strOrNull(row['iban']),
      signatoryName: _strOrNull(row['signatory_name']),
      signatoryTitle: _strOrNull(row['signatory_title']),
      isActive: row['is_active'] != false,
      notes: _strOrNull(row['notes']),
      legalNameEn: _strOrNull(row['legal_name_en']),
      brandNameAr: _strOrNull(row['brand_name_ar']),
      footerNote: _strOrNull(row['footer_note']),
      logoPath: _strOrNull(row['logo_path']),
      stampPath: _strOrNull(row['stamp_path']),
      signaturePath: _strOrNull(row['signature_path']),
    );
  }

  Future<EntityInfo?> fetchEntityInfo(String entityId) async {
    final row = await _client
        .from('employing_entities')
        .select(
          'name_ar,owner_name,phone_number,email,website,city,address,'
          'cr_number,vat_number,bank_name,bank_account_name,iban,'
          'signatory_name,signatory_title,is_active,notes,'
          'legal_name_en,brand_name_ar,footer_note,logo_path,stamp_path,signature_path',
        )
        .eq('id', entityId)
        .maybeSingle();
    if (row == null) return null;
    return EntityInfo(
      name: _str(row['name_ar'], '—'),
      ownerName: _str(row['owner_name'], '—'),
      phone: _str(row['phone_number']),
      email: _strOrNull(row['email']),
      website: _strOrNull(row['website']),
      city: _strOrNull(row['city']),
      address: _strOrNull(row['address']),
      crNumber: _strOrNull(row['cr_number']),
      vatNumber: _strOrNull(row['vat_number']),
      bankName: _strOrNull(row['bank_name']),
      bankAccountName: _strOrNull(row['bank_account_name']),
      iban: _strOrNull(row['iban']),
      signatoryName: _strOrNull(row['signatory_name']),
      signatoryTitle: _strOrNull(row['signatory_title']),
      isActive: row['is_active'] != false,
      notes: _strOrNull(row['notes']),
      legalNameEn: _strOrNull(row['legal_name_en']),
      brandNameAr: _strOrNull(row['brand_name_ar']),
      footerNote: _strOrNull(row['footer_note']),
      logoPath: _strOrNull(row['logo_path']),
      stampPath: _strOrNull(row['stamp_path']),
      signaturePath: _strOrNull(row['signature_path']),
    );
  }

  /// يحدّث بيانات الجهة الكاملة (الهوية والمستندات) عبر RPC آمنة تتحقق من
  /// `my_entity_id()` ولا تسمح بتعديل الاسم العربي أو المالك أو الجوال أو التفعيل.
  Future<void> updateEntityProfile({
    String? legalNameEn,
    String? brandNameAr,
    String? crNumber,
    String? vatNumber,
    String? email,
    String? website,
    String? city,
    String? address,
    String? logoPath,
    String? stampPath,
    String? signaturePath,
    String? signatoryName,
    String? signatoryTitle,
    String? footerNote,
    String? bankName,
    String? bankAccountName,
    String? iban,
  }) async {
    await _client.rpc('manager_update_entity_profile', params: {
      'p_legal_name_en': legalNameEn,
      'p_brand_name_ar': brandNameAr,
      'p_cr_number': crNumber,
      'p_vat_number': vatNumber,
      'p_email': email,
      'p_website': website,
      'p_city': city,
      'p_address': address,
      'p_logo_path': logoPath,
      'p_stamp_path': stampPath,
      'p_signatory_name': signatoryName,
      'p_signatory_title': signatoryTitle,
      'p_footer_note': footerNote,
      'p_bank_name': bankName,
      'p_bank_account_name': bankAccountName,
      'p_iban': iban,
      'p_signature_path': signaturePath,
    });
  }

  static const String _entityAssetsBucket = 'entity-assets';

  /// يرفع شعار/ختم الجهة إلى بكت خاص بالجهة (كل جهة تكتب في مجلدها فقط)
  /// ويرجع المسار النسبي لحفظه في `employing_entities` عبر [updateEntityProfile].
  Future<String> uploadEntityAsset({
    required String entityId,
    required String kind, // logo | stamp | signature
    required Uint8List bytes,
    required String fileExt,
  }) async {
    final path = '$entityId/$kind.$fileExt';
    await _client.storage.from(_entityAssetsBucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );
    return path;
  }

  /// يحمّل بايتات شعار/ختم الجهة من التخزين (البكت خاص، فلا نستخدم رابطاً عاماً).
  Future<Uint8List?> downloadEntityAsset(String? path) async {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http')) return null; // روابط مطلقة قديمة غير مدعومة هنا
    try {
      return await _client.storage.from(_entityAssetsBucket).download(path);
    } catch (_) {
      return null;
    }
  }

  static const String _invoicePdfsBucket = 'invoice-pdfs';

  /// يرفع نسخة PDF من الفاتورة إلى بكت خاص (تحقق الوصول عبر RLS بربط رقم
  /// الفاتورة بجهة المدير الحالي) ويرجع رابطاً موقّتاً موقّعاً صالحاً لمشاركته
  /// مع ولي الأمر (مثلاً عبر واتساب).
  Future<String> uploadInvoicePdfAndGetLink({
    required String invoiceId,
    required Uint8List bytes,
    int expiresInSeconds = 60 * 60 * 24 * 7,
  }) async {
    final path = '$invoiceId.pdf';
    await _client.storage.from(_invoicePdfsBucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true, contentType: 'application/pdf'),
        );
    return await _client.storage.from(_invoicePdfsBucket).createSignedUrl(path, expiresInSeconds);
  }
}
