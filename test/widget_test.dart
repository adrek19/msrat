import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:masarat_control_panel/core/data/manager_repository.dart';
import 'package:masarat_control_panel/core/models/models.dart';
import 'package:masarat_control_panel/core/utils/format.dart';
import 'package:masarat_control_panel/core/widgets/common.dart';
import 'package:masarat_control_panel/core/widgets/trip_tile.dart';
import 'package:masarat_control_panel/features/clients/add_client_page.dart';
import 'package:masarat_control_panel/features/operations/group_dialogs.dart';

/// مستودع وهمي لنوافذ المجموعات دون اتصال شبكي.
class _FakeManagerRepository extends ManagerRepository {
  _FakeManagerRepository({
    List<PassengerGroup> groups = const [],
    this.noAvailableMembers = false,
  })  : groups = [...groups],
        super(
          client: SupabaseClient(
            'https://example.supabase.co',
            'test-anon-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
        );

  final List<PassengerGroup> groups;
  final bool noAvailableMembers;
  String? createdName;
  String? createdType;
  List<String>? createdSubs;
  String? updatedId;
  String? updatedName;
  List<String>? updatedSubs;
  List<String>? updatedWorkers;
  String? deletedId;
  String? deleteErrorMessage;

  @override
  Future<TripOptions> tripOptions() async {
    return TripOptions(
      today: '2026-12-18',
      routes: const [],
      drivers: const [],
      vehicles: const [],
      subscriptions: noAvailableMembers
          ? const []
          : const [
              TripSubscriptionOption(
                id: 's1',
                subscriberName: 'أم محمد',
                childName: 'محمد',
                schoolName: 'مدرسة النور',
                neighborhoodName: 'الضاحية',
                tripType: 'go_and_return',
                pickupLat: 0,
                pickupLng: 0,
              ),
            ],
      workers: const [],
    );
  }

  @override
  Future<List<PassengerGroup>> passengerGroups() async => groups;

  @override
  Future<String> createPassengerGroup({
    required String groupName,
    required String groupType,
    required List<String> subscriptionIds,
    required List<String> workerIds,
  }) async {
    createdName = groupName;
    createdType = groupType;
    createdSubs = subscriptionIds;
    return 'created-id';
  }

  @override
  Future<String> updatePassengerGroup({
    required String groupId,
    required String groupName,
    required List<String> subscriptionIds,
    required List<String> workerIds,
  }) async {
    updatedId = groupId;
    updatedName = groupName;
    updatedSubs = subscriptionIds;
    updatedWorkers = workerIds;
    return groupId;
  }

  @override
  Future<Map<String, dynamic>> deletePassengerGroup(String groupId) async {
    if (deleteErrorMessage != null) {
      throw PostgrestException(message: deleteErrorMessage!);
    }
    deletedId = groupId;
    var routes = 0;
    var trips = 0;
    for (final group in groups.where((g) => g.id == groupId)) {
      routes += group.routes.length;
      for (final route in group.routes) {
        trips += route.tripsCount;
      }
    }
    groups.removeWhere((g) => g.id == groupId);
    return {
      'ok': true,
      'group_id': groupId,
      'deleted_routes': routes,
      'deleted_trips': trips,
    };
  }
}

PassengerGroup _testGroup({
  required String id,
  required String name,
  List<PassengerGroupRoute> routes = const [],
  List<PassengerGroupMember>? members,
}) {
  return PassengerGroup(
    id: id,
    groupName: name,
    type: 'students',
    notes: '',
    createdAt: '',
    employingEntityId: 'e1',
    subscriptionIds: const ['s1'],
    workerIds: const [],
    members: members ??
        const [
          PassengerGroupMember(
            id: 's1',
            name: 'محمد',
            subscriberName: 'أم محمد',
            phone: '',
            tripType: 'go_and_return',
            status: 'active',
            detail: 'مدرسة النور',
            isActive: true,
          ),
        ],
    routes: routes,
    hasGoRoute: routes.any((r) => r.isGoRoute),
    hasReturnRoute: routes.any((r) => r.isReturnRoute),
  );
}

PassengerGroupRoute _testRoute(String id, String name, String direction) {
  return PassengerGroupRoute(
    id: id,
    name: name,
    direction: direction,
    routeType: 'students',
    destination: '',
    stopsCount: 2,
    tripsCount: 3,
    isActive: true,
    createdAt: '',
  );
}

Widget _testApp({required Widget home}) {
  return MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Directionality(textDirection: TextDirection.rtl, child: home),
  );
}

void main() {
  group('أدوات التنسيق', () {
    test('بريد الدخول الموحّد من رقم الجوال', () {
      expect(masaratEmail('0512345678'), '0512345678@masarat.app');
      expect(masaratEmail('05 1234 5678'), '0512345678@masarat.app');
      expect(masaratEmail('+966512345678'), '966512345678@masarat.app');
    });

    test('إزاحة الشهور تعبر حدود السنة', () {
      expect(shiftMonth('2026-12', 1), '2027-01');
      expect(shiftMonth('2026-01', -1), '2025-12');
      expect(shiftMonth('2026-06', 0), '2026-06');
    });

    test('تسمية الشهر وحدوده', () {
      expect(monthLabel('2026-12'), 'ديسمبر 2026');
      expect(monthLabel('2026-01'), 'يناير 2026');
      final range = monthRange('2026-12');
      expect(range.start, '2026-12-01');
      expect(range.nextStart, '2027-01-01');
    });

    test('تنسيق المبالغ والوقت', () {
      expect(formatMoney(100), '100 ر.س');
      expect(formatMoney(125.5), '125.50 ر.س');
      expect(formatTime('07:30:00'), '07:30');
      expect(formatTime(null), '—');
    });

    test('تسميات وتصنيفات الحالات', () {
      expect(statusLabel(kSubscriptionStatusLabel, 'active'), 'نشط');
      expect(statusLabel(kTripStatusLabel, 'unknown_code'), 'unknown_code');
      expect(statusLabel(kTripStatusLabel, null), '—');
      expect(subscriptionTone('active'), StatusTone.success);
      expect(subscriptionTone('rejected'), StatusTone.error);
      expect(subscriptionTone('pending_payment'), StatusTone.warning);
      expect(complaintTone('resolved'), StatusTone.success);
      expect(tripTone('cancelled'), StatusTone.error);
      expect(vehicleTone('maintenance'), StatusTone.warning);
    });

    test('تسميات الفواتير وأنواع الحسابات', () {
      expect(statusLabel(kInvoiceStatusLabel, 'pending'), 'بانتظار الدفع');
      expect(statusLabel(kInvoiceStatusLabel, 'under_review'), 'قيد مراجعة الإيصال');
      expect(statusLabel(kInvoiceStatusLabel, 'paid'), 'مدفوعة');
      expect(statusLabel(kInvoiceStatusLabel, 'rejected'), 'مرفوضة');
      expect(invoiceTone('paid'), StatusTone.success);
      expect(invoiceTone('under_review'), StatusTone.info);
      expect(invoiceTone('pending'), StatusTone.warning);
      expect(invoiceTone('rejected'), StatusTone.error);
      expect(invoiceTone('other'), StatusTone.neutral);
      expect(statusLabel(kAccountTypeLabel, 'parent'), 'ولي أمر');
      expect(statusLabel(kAccountTypeLabel, 'institution'), 'مؤسسة');
    });
  });

  group('تحقق النماذج والقرارات', () {
    test('تحويل الأرقام العربية إلى لاتينية', () {
      expect(normalizeDigits('٠٥١٢٣٤٥٦٧٨'), '0512345678');
      expect(normalizeDigits('۰۵۱۲۳۴۵۶۷۸'), '0512345678');
      expect(normalizeDigits('300.5'), '300.5');
    });

    test('مبلغ الفاتورة: صيغ صحيحة وخاطئة', () {
      expect(parseInvoiceAmount('300').value, 300);
      expect(parseInvoiceAmount(' ٢٥٠٫٥ ').value, 250.5);
      expect(parseInvoiceAmount('12.34').value, 12.34);
      expect(parseInvoiceAmount('').error, 'مبلغ الفاتورة مطلوب');
      expect(parseInvoiceAmount('0').error, 'المبلغ يجب أن يكون رقماً صحيحاً أكبر من صفر');
      expect(parseInvoiceAmount('-5').error, 'المبلغ يجب أن يكون رقماً صحيحاً أكبر من صفر');
      expect(parseInvoiceAmount('abc').error, 'المبلغ يجب أن يكون رقماً صحيحاً أكبر من صفر');
      expect(parseInvoiceAmount('12.345').error, 'المبلغ يجب ألا يتجاوز منزلتين عشريتين');
      expect(parseInvoiceAmount('1000001').error, 'المبلغ يتجاوز الحد المسموح');
      expect(parseInvoiceAmount('1000000').value, 1000000);
    });

    test('سبب الرفض/الحذف: مطلوب و10 أحرف على الأقل', () {
      expect(validateRejectReason(''), 'سبب الرفض مطلوب');
      expect(validateRejectReason('   '), 'سبب الرفض مطلوب');
      expect(validateRejectReason('قصير'), 'سبب الرفض يجب ألا يقل عن 10 أحرف');
      expect(validateRejectReason('طلب خارج نطاق الخدمة'), isNull);
      expect(
        validateRejectReason('قصير', label: 'سبب الحذف'),
        'سبب الحذف يجب ألا يقل عن 10 أحرف',
      );
    });

    test('بيانات العميل: الاسم والهاتف وكلمة المرور', () {
      expect(collapseName('  محمد   بن   علي  '), 'محمد بن علي');
      expect(validateClientName('   '), 'الاسم مطلوب');
      expect(validateClientName('أ' * 101), 'الاسم يجب ألا يتجاوز 100 حرف');
      expect(validateClientName('مدرسة النور'), isNull);

      expect(validateClientPhone(''), 'رقم الهاتف مطلوب');
      expect(validateClientPhone('0612345678'), 'رقم الهاتف يجب أن يبدأ بـ 05 ويتكون من 10 أرقام');
      expect(validateClientPhone('051234567'), 'رقم الهاتف يجب أن يبدأ بـ 05 ويتكون من 10 أرقام');
      expect(validateClientPhone('٠٥١٢٣٤٥٦٧٨'), isNull);

      expect(validateClientPassword(''), 'كلمة المرور مطلوبة');
      expect(validateClientPassword('1234567'), 'كلمة المرور يجب ألا تقل عن 8 أحرف');
      expect(validateClientPassword('12345678'), isNull);
    });

    test('استخراج مفتاح الإيصال من الرابط المخزن', () {
      expect(toReceiptKey('receipts/inv-1.jpg'), 'receipts/inv-1.jpg');
      expect(toReceiptKey('subscription-files/receipts/inv-2.png'), 'receipts/inv-2.png');
      expect(
        toReceiptKey('https://x.supabase.co/storage/v1/object/sign/subscription-files/receipts/inv-3.jpg?token=abc'),
        'receipts/inv-3.jpg',
      );
      expect(
        toReceiptKey('https://x.supabase.co/storage/v1/object/public/subscription-files/receipts/inv%204.jpg'),
        'receipts/inv 4.jpg',
      );
      expect(toReceiptKey('https://x.supabase.co/storage/v1/object/public/receipts/inv-5.jpg'),
          'https://x.supabase.co/storage/v1/object/public/receipts/inv-5.jpg');
    });
  });

  group('العناصر المشتركة', () {
    Widget wrap(Widget child) => MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        );

    testWidgets('صف الرحلة يعرض الاتجاه والحافلة والمشتركين وحالة التأخر', (tester) async {
      const trip = TodayTrip(
        id: 't1',
        startTime: '07:30:00',
        status: 'completed',
        direction: 'go',
        vehicleName: 'حافلة 1',
        plateNumber: 'أ ب ج 1234',
        subscribersCount: 3,
        startedLate: true,
      );
      await tester.pumpWidget(wrap(const TripTile(trip: trip)));

      expect(find.text('ذهاب — حافلة 1'), findsOneWidget);
      expect(find.text('متأخرة'), findsOneWidget);
      expect(find.text('مكتملة'), findsOneWidget);
      expect(
        find.text('لوحة أ ب ج 1234 • المشتركون: 3 • 07:30'),
        findsOneWidget,
      );
    });

    testWidgets('صف الرحلة يعرض أزرار التعديل والحذف عند تمرير الإجراءات', (tester) async {
      const trip = TodayTrip(
        id: 't2',
        startTime: '07:00',
        status: 'not_started',
        direction: 'go',
        vehicleName: 'حافلة 2',
        plateNumber: 'أ ب ج 5678',
        subscribersCount: 2,
        startedLate: false,
        canEdit: true,
        canDelete: true,
      );
      var edited = false;
      var deleted = false;
      await tester.pumpWidget(
        wrap(
          TripTile(
            trip: trip,
            onEdit: () => edited = true,
            onDelete: () => deleted = true,
          ),
        ),
      );

      expect(find.byTooltip('تعديل الرحلة'), findsOneWidget);
      expect(find.byTooltip('حذف الرحلة'), findsOneWidget);
      await tester.tap(find.byTooltip('تعديل الرحلة'));
      await tester.tap(find.byTooltip('حذف الرحلة'));
      expect(edited, isTrue);
      expect(deleted, isTrue);
    });

    testWidgets('حالة فارغة تعرض العنوان والوصف', (tester) async {
      await tester.pumpWidget(
        wrap(
          const EmptyState(
            title: 'لا توجد رحلات اليوم',
            description: 'ستظهر الرحلات هنا.',
          ),
        ),
      );

      expect(find.text('لا توجد رحلات اليوم'), findsOneWidget);
      expect(find.text('ستظهر الرحلات هنا.'), findsOneWidget);
      expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
    });

    testWidgets('بطاقة إحصاء تعرض القيمة والوصف وتستجيب للنقر', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 300,
            child: StatCard(
              label: 'رحلات اليوم',
              value: '5',
              sub: 'المتأخرة منها: 1',
              icon: Icons.directions_bus_filled_rounded,
              onTap: () => tapped = true,
            ),
          ),
        ),
      );

      expect(find.text('رحلات اليوم'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('المتأخرة منها: 1'), findsOneWidget);

      await tester.tap(find.byType(StatCard));
      expect(tapped, isTrue);
    });

    testWidgets('نموذج إضافة مؤسسة يعرض أخطاء التحقق العربية', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final repo = ManagerRepository(client: client);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AddClientPage(repository: repo, accountType: 'institution'),
          ),
        ),
      );

      expect(find.text('إضافة مؤسسة'), findsWidgets);
      expect(find.text('اسم المؤسسة'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('إضافة المؤسسة'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('إضافة المؤسسة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إضافة المؤسسة'));
      await tester.pump();

      expect(find.text('الاسم مطلوب'), findsOneWidget);
      expect(find.text('رقم الهاتف مطلوب'), findsOneWidget);
      expect(find.text('كلمة المرور مطلوبة'), findsOneWidget);

      // الحقول: 0 الاسم، 1 الجوال، 2 رابط الموقع (اختياري)، 3 كلمة المرور، 4 التأكيد.
      await tester.enterText(find.byType(TextFormField).at(0), 'مدرسة النور');
      await tester.enterText(find.byType(TextFormField).at(1), '0512345678');
      await tester.enterText(find.byType(TextFormField).at(3), '12345678');
      await tester.enterText(find.byType(TextFormField).at(4), '87654321');
      await tester.ensureVisible(find.text('إضافة المؤسسة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إضافة المؤسسة'));
      await tester.pumpAndSettle();

      expect(find.text('كلمتا المرور غير متطابقتين'), findsOneWidget);
    });

    testWidgets('PageHeading يتجاوب مع عرض الشاشة: عمود على الضيق وصف على الواسع', (tester) async {
      Future<void> pumpAt(double width) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          wrap(
            const PageHeading(
              title: 'التشغيل',
              subtitle: 'رحلات عملائك',
              actions: [
                OutlinedButton(onPressed: null, child: Text('إضافة مجموعة جديدة')),
                OutlinedButton(onPressed: null, child: Text('عرض المجموعات')),
                OutlinedButton(onPressed: null, child: Text('عرض الرحلات')),
                FilledButton(onPressed: null, child: Text('إضافة رحلة')),
              ],
            ),
          ),
        );
      }

      // شاشة ضيقة: العنوان أعلى والأزرار في صف مستقل أسفله.
      await pumpAt(360);
      expect(tester.takeException(), isNull);
      final titleY = tester.getTopLeft(find.text('التشغيل')).dy;
      final actionsY = tester.getTopLeft(find.text('إضافة مجموعة جديدة')).dy;
      expect(actionsY, greaterThan(titleY));
      expect(find.text('إضافة رحلة'), findsOneWidget);

      // شاشة واسعة: العنوان والأزرار جنباً إلى جنب.
      await pumpAt(1100);
      expect(tester.takeException(), isNull);
      final wideTitleY = tester.getTopLeft(find.text('التشغيل')).dy;
      final wideActionsY = tester.getTopLeft(find.text('إضافة رحلة')).dy;
      expect((wideActionsY - wideTitleY).abs(), lessThan(30));
    });

    testWidgets('نوافذ المجموعات لا تتجاوز الشاشة الضيقة', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _FakeManagerRepository(
        groups: [
          _testGroup(
            id: 'g1',
            name: 'مجموعة النور',
            routes: [_testRoute('r1', 'مسار النور', 'go')],
          ),
        ],
      );
      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  ElevatedButton(
                    onPressed: () => showAddGroupDialog(context, repo),
                    child: const Text('فتح الإضافة'),
                  ),
                  ElevatedButton(
                    onPressed: () => showGroupPickerDialog(context, repo),
                    child: const Text('فتح الاختيار'),
                  ),
                  ElevatedButton(
                    onPressed: () => showViewGroupsDialog(context, repo),
                    child: const Text('فتح العرض'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح الإضافة'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('إنشاء المجموعة'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('فتح الاختيار'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('مجموعة النور'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('فتح العرض'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('مجموعة النور'), findsOneWidget);
      await tester.tap(find.text('إغلاق'));
      await tester.pumpAndSettle();
    });
  });

  group('مجموعات الركاب', () {
    PassengerGroupMember member(
      String id, {
      String tripType = 'go_and_return',
      bool active = true,
    }) {
      return PassengerGroupMember(
        id: id,
        name: 'طالب $id',
        subscriberName: 'ولي الأمر $id',
        phone: '',
        tripType: tripType,
        status: active ? 'active' : 'expired',
        detail: 'مدرسة',
        isActive: active,
      );
    }

    PassengerGroupRoute route(String id, String direction) {
      return PassengerGroupRoute(
        id: id,
        name: 'مسار $id',
        direction: direction,
        routeType: 'students',
        destination: '',
        stopsCount: 3,
        tripsCount: 5,
        isActive: true,
        createdAt: '',
      );
    }

    PassengerGroup group({
      List<PassengerGroupMember>? members,
      List<PassengerGroupRoute> routes = const [],
      bool? hasGoRoute,
      bool? hasReturnRoute,
    }) {
      return PassengerGroup(
        id: 'g1',
        groupName: 'مجموعة الاختبار',
        type: 'students',
        notes: '',
        createdAt: '',
        employingEntityId: 'e1',
        subscriptionIds: const [],
        workerIds: const [],
        members: members ??
            [
              member('1', tripType: 'go_and_return'),
              member('2', tripType: 'go_only'),
              member('3', tripType: 'return_only'),
              member('4', tripType: 'go_only', active: false),
              member('5', tripType: 'go_and_return', active: false),
            ],
        routes: routes,
        hasGoRoute: hasGoRoute ?? routes.any((r) => r.isGoRoute),
        hasReturnRoute: hasReturnRoute ?? routes.any((r) => r.isReturnRoute),
      );
    }

    test('تسمية نوع المجموعة', () {
      expect(statusLabel(kGroupTypeLabel, 'students'), 'طلاب');
      expect(statusLabel(kGroupTypeLabel, 'employees'), 'موظفون');
      expect(statusLabel(kGroupTypeLabel, 'other', fallback: 'أخرى'), 'other');
    });

    test('الأعضاء النشطون فقط يدخلون في العدّ', () {
      final g = group();
      expect(g.members.length, 5);
      expect(g.activeMembersCount, 3);
      expect(g.excludedOnReturnCount, 1);
      expect(g.excludedOnReturn.map((m) => m.id), ['2']);
    });

    test('اتجاه العودة يستبعد الطلاب «ذهاب فقط» دون غيرهم', () {
      final g = group();
      expect(g.eligibleMembersCount('go'), 3);
      expect(g.eligibleMembersCount('return'), 2);
      expect(g.eligibleMembers('return').map((m) => m.id), ['1', '3']);
      expect(g.excludedOnReturn.single.isGoOnly, isTrue);
      expect(g.excludedOnReturn.single.excludedForDirection('return'), isTrue);
      expect(g.excludedOnReturn.single.excludedForDirection('go'), isFalse);
    });

    test('اتاحة الاتجاهات: ذهاب وعودة ثم الحد الأقصى رحلتان', () {
      final empty = group();
      expect(empty.canAddDirection('go'), isTrue);
      expect(empty.canAddDirection('return'), isTrue);
      expect(empty.canAddAnyDirection, isTrue);
      expect(empty.isFull, isFalse);
      expect(empty.unavailableReason, isNull);

      final goOnlyRoute = group(routes: [route('r1', 'go')]);
      expect(goOnlyRoute.hasGoRoute, isTrue);
      expect(goOnlyRoute.hasReturnRoute, isFalse);
      expect(goOnlyRoute.isFull, isFalse);
      expect(goOnlyRoute.canAddDirection('go'), isFalse);
      expect(goOnlyRoute.canAddDirection('return'), isTrue);
      expect(goOnlyRoute.directionUnavailableReason('go'), contains('مضافة بالفعل'));
      expect(goOnlyRoute.directionUnavailableReason('return'), isNull);
      expect(goOnlyRoute.routeForDirection('go')?.id, 'r1');
      expect(goOnlyRoute.routeForDirection('return'), isNull);

      final full = group(routes: [route('r1', 'go'), route('r2', 'return')]);
      expect(full.isFull, isTrue);
      expect(full.canAddAnyDirection, isFalse);
      expect(full.unavailableReason, contains('مكتملة'));

      final both = group(routes: [route('r3', 'both')]);
      expect(both.hasGoRoute, isTrue);
      expect(both.hasReturnRoute, isTrue);
      expect(both.isFull, isTrue);
      expect(both.routeForDirection('go')?.id, 'r3');
      expect(both.routeForDirection('return')?.id, 'r3');
    });

    test('المجموعة التي كل أعضائها «ذهاب فقط» لا تقبل رحلة عودة', () {
      final g = group(
        members: [member('1', tripType: 'go_only'), member('2', tripType: 'go_only')],
        routes: [route('r1', 'go')],
      );
      expect(g.eligibleMembersCount('go'), 2);
      expect(g.eligibleMembersCount('return'), 0);
      expect(g.canAddDirection('go'), isFalse);
      expect(g.canAddDirection('return'), isFalse);
      expect(g.canAddAnyDirection, isFalse);
      expect(g.unavailableReason, isNotNull);
      expect(g.directionUnavailableReason('return'), contains('ذهاب فقط'));
    });

    test('المجموعة بلا أعضاء نشطين لا تقبل أي رحلة', () {
      final g = group(
        members: [member('1', active: false)],
      );
      expect(g.activeMembersCount, 0);
      expect(g.canAddAnyDirection, isFalse);
      expect(g.unavailableReason, contains('لا يوجد أعضاء نشطون'));
      expect(g.directionUnavailableReason('go'), contains('لا يوجد أعضاء نشطون'));
    });
  });

  group('نوافذ المجموعات', () {
    void useDesktopSurface(WidgetTester tester) {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets('نافذة إضافة مجموعة جديدة تنشئ مجموعة طلاب بالأعضاء المحددين', (tester) async {
      useDesktopSurface(tester);
      final repo = _FakeManagerRepository();
      GroupDialogResult? result;
      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showAddGroupDialog(context, repo);
                  },
                  child: const Text('فتح إضافة مجموعة'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح إضافة مجموعة'));
      await tester.pumpAndSettle();
      expect(find.text('إضافة مجموعة جديدة'), findsOneWidget);
      expect(find.text('مجموعة النور'), findsNothing);

      final createFinder = find.widgetWithText(FilledButton, 'إنشاء المجموعة');
      expect(createFinder, findsOneWidget);
      expect(tester.widget<FilledButton>(createFinder).onPressed, isNull);

      await tester.enterText(find.byType(TextField).first, 'مجموعة النور');
      await tester.pump();
      expect(tester.widget<FilledButton>(createFinder).onPressed, isNull);

      await tester.tap(find.text('محمد'));
      await tester.pump();
      expect(tester.widget<FilledButton>(createFinder).onPressed, isNotNull);

      await tester.tap(createFinder);
      await tester.pumpAndSettle();

      expect(repo.createdName, 'مجموعة النور');
      expect(repo.createdType, 'students');
      expect(repo.createdSubs, ['s1']);
      expect(result?.id, 'created-id');
      expect(result?.groupName, 'مجموعة النور');
      expect(result?.message, contains('تم إنشاء المجموعة'));
      expect(find.text('إضافة مجموعة جديدة'), findsNothing);
    });

    testWidgets('نافذة اختيار المجموعة تعرض المجموعات وتختار المتاحة فقط', (tester) async {
      useDesktopSurface(tester);
      final available = _testGroup(
        id: 'g1',
        name: 'مجموعة النور',
        routes: [_testRoute('r1', 'مسار النور', 'go')],
      );
      final full = _testGroup(
        id: 'g2',
        name: 'مجموعة الصباح',
        routes: [
          _testRoute('r2', 'مسار الصباح', 'go'),
          _testRoute('r3', 'مسار الصباح', 'return'),
        ],
      );
      final repo = _FakeManagerRepository(groups: [available, full]);
      PassengerGroup? picked;
      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    picked = await showGroupPickerDialog(context, repo);
                  },
                  child: const Text('فتح الاختيار'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح الاختيار'));
      await tester.pumpAndSettle();
      expect(find.text('اختيار المجموعة'), findsOneWidget);
      expect(find.text('مجموعة النور'), findsOneWidget);
      expect(find.text('مجموعة الصباح'), findsOneWidget);
      expect(find.text('مكتملة — لديها رحلة ذهاب ورحلة عودة'), findsOneWidget);

      // المجموعة المكتملة غير قابلة للاختيار.
      await tester.tap(find.text('مجموعة الصباح'));
      await tester.pumpAndSettle();
      expect(picked, isNull);
      expect(find.text('اختيار المجموعة'), findsOneWidget);

      await tester.tap(find.text('مجموعة النور'));
      await tester.pumpAndSettle();
      expect(picked?.id, 'g1');
      expect(find.text('اختيار المجموعة'), findsNothing);
    });

    testWidgets('نافذة عرض المجموعات تعرض الأعضاء والمسارات عند التوسيع', (tester) async {
      useDesktopSurface(tester);
      final group = _testGroup(
        id: 'g1',
        name: 'مجموعة النور',
        routes: [_testRoute('r1', 'مسار النور', 'go')],
        members: const [
          PassengerGroupMember(
            id: 's1',
            name: 'محمد',
            subscriberName: 'أم محمد',
            phone: '',
            tripType: 'go_and_return',
            status: 'active',
            detail: 'مدرسة النور',
            isActive: true,
          ),
          PassengerGroupMember(
            id: 's2',
            name: 'سارة',
            subscriberName: 'أبو سارة',
            phone: '',
            tripType: 'go_only',
            status: 'active',
            detail: 'مدرسة النور',
            isActive: true,
          ),
        ],
      );
      final repo = _FakeManagerRepository(groups: [group]);
      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showViewGroupsDialog(context, repo),
                  child: const Text('فتح العرض'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح العرض'));
      await tester.pumpAndSettle();
      expect(find.text('عرض المجموعات'), findsOneWidget);
      expect(find.text('مجموعة النور'), findsOneWidget);
      expect(find.textContaining('الأعضاء النشطون: 2 من 2'), findsOneWidget);
      expect(find.textContaining('«ذهاب فقط»: 1'), findsOneWidget);
      expect(find.text('محمد'), findsNothing);

      await tester.tap(find.text('مجموعة النور'));
      await tester.pumpAndSettle();
      expect(find.text('محمد'), findsOneWidget);
      expect(find.text('سارة'), findsOneWidget);
      expect(find.text('يُستبعد من رحلة العودة'), findsOneWidget);
      expect(find.text('ذهاب — مسار النور'), findsOneWidget);
      expect(find.text('المسارات: ذهاب — مسار النور'), findsOneWidget);
    });

    testWidgets('تعديل مجموعة محفوظة يفتح النموذج معبأً ويحفظ الاسم والأعضاء', (tester) async {
      useDesktopSurface(tester);
      final group = _testGroup(
        id: 'g1',
        name: 'مجموعة النور',
        routes: [_testRoute('r1', 'مسار النور', 'go')],
        members: const [
          PassengerGroupMember(
            id: 's1',
            name: 'محمد',
            subscriberName: 'أم محمد',
            phone: '',
            tripType: 'go_and_return',
            status: 'active',
            detail: 'مدرسة النور',
            isActive: true,
          ),
          PassengerGroupMember(
            id: 's2',
            name: 'سارة',
            subscriberName: 'أبو سارة',
            phone: '',
            tripType: 'go_and_return',
            status: 'expired',
            detail: 'مدرسة النور',
            isActive: false,
          ),
        ],
      );
      final repo = _FakeManagerRepository(groups: [group], noAvailableMembers: true);
      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showViewGroupsDialog(context, repo),
                  child: const Text('فتح العرض'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح العرض'));
      await tester.pumpAndSettle();
      expect(find.text('تعديل المجموعة'), findsOneWidget);

      await tester.tap(find.text('تعديل المجموعة'));
      await tester.pumpAndSettle();
      expect(find.textContaining('عدّل اسم المجموعة وأعضاءها'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, 'مجموعة النور');
      final typeGuard = find.ancestor(
        of: find.text('موظفون'),
        matching: find.byType(AbsorbPointer),
      );
      expect(tester.widget<AbsorbPointer>(typeGuard.first).absorbing, isTrue);
      expect(find.textContaining('الاشتراك غير نشط'), findsOneWidget);
      expect(find.textContaining('تم تحديد 2 عضواً'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'مجموعة النور المحدثة');
      await tester.tap(find.text('سارة'));
      await tester.pump();
      expect(find.textContaining('تم تحديد 1 عضواً'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'حفظ التعديلات'));
      await tester.pumpAndSettle();
      expect(repo.updatedId, 'g1');
      expect(repo.updatedName, 'مجموعة النور المحدثة');
      expect(repo.updatedSubs, ['s1']);
      expect(repo.updatedWorkers, isEmpty);
      expect(find.textContaining('تم تعديل المجموعة «مجموعة النور المحدثة» بنجاح.'), findsOneWidget);
      expect(find.text('حفظ التعديلات'), findsNothing);
    });

    testWidgets('حذف مجموعة محفوظة يعرض التأكيد ويحدّث القائمة', (tester) async {
      useDesktopSurface(tester);
      final group = _testGroup(
        id: 'g1',
        name: 'مجموعة النور',
        routes: [_testRoute('r1', 'مسار النور', 'go')],
      );
      final repo = _FakeManagerRepository(groups: [group]);
      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showViewGroupsDialog(context, repo),
                  child: const Text('فتح العرض'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح العرض'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف المجموعة'));
      await tester.pumpAndSettle();
      expect(find.textContaining('هل تريد حذف مجموعة «مجموعة النور»؟'), findsOneWidget);
      expect(find.textContaining('3 رحلة'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
      await tester.pumpAndSettle();
      expect(repo.deletedId, 'g1');
      expect(find.textContaining('تم حذف المجموعة «مجموعة النور» مع 1 مسار و3 رحلة مجدولة.'), findsOneWidget);
      expect(find.text('لا توجد مجموعات بعد'), findsOneWidget);
    });

    testWidgets('رفض الخادم حذف مجموعة برحلات بدأت يظهر الخطأ دون إغلاق النافذة', (tester) async {
      useDesktopSurface(tester);
      final repo = _FakeManagerRepository(
        groups: [_testGroup(id: 'g1', name: 'مجموعة النور')],
      );
      repo.deleteErrorMessage = 'لا يمكن حذف المجموعة لوجود رحلات بدأت أو اكتملت';
      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showViewGroupsDialog(context, repo),
                  child: const Text('فتح العرض'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح العرض'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف المجموعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
      await tester.pumpAndSettle();

      expect(repo.deletedId, isNull);
      expect(find.text('لا يمكن حذف المجموعة لوجود رحلات بدأت أو اكتملت'), findsOneWidget);
      expect(find.text('عرض المجموعات'), findsOneWidget);
      expect(find.text('مجموعة النور'), findsOneWidget);
    });

    testWidgets('نموذج إضافة مجموعة لا يعرض إلا الطلاب غير المضافين إلى مجموعات', (tester) async {
      useDesktopSurface(tester);
      final repo = _FakeManagerRepository(noAvailableMembers: true);
      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showAddGroupDialog(context, repo),
                  child: const Text('فتح إضافة مجموعة'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح إضافة مجموعة'));
      await tester.pumpAndSettle();
      expect(find.textContaining('الأعضاء غير المضافين إلى أي مجموعة'), findsWidgets);
      expect(find.textContaining('الاشتراكات النشطة غير المضافة إلى أي مجموعة'), findsOneWidget);
      expect(find.text('لا توجد اشتراكات نشطة بلا مجموعة'), findsOneWidget);
      expect(find.text('محمد'), findsNothing);
      final createFinder = find.widgetWithText(FilledButton, 'إنشاء المجموعة');
      expect(tester.widget<FilledButton>(createFinder).onPressed, isNull);
    });
  });
}
