// نماذج البيانات المستخدمة في شاشات لوحة التحكم.

class ManagerContext {
  const ManagerContext({
    required this.userId,
    required this.entityId,
    required this.managerName,
    required this.entityName,
  });

  final String userId;
  final String entityId;
  final String managerName;
  final String entityName;
}

class HomeStats {
  const HomeStats({
    required this.clients,
    required this.activeSubscriptions,
    required this.tripsToday,
    required this.lateTrips,
    required this.unpaidInvoices,
    required this.unpaidInvoicesTotal,
    this.openComplaints = 0,
    this.pendingSubscriptionRequests = 0,
    this.overdueInvoices = 0,
  });

  final int clients;
  final int activeSubscriptions;
  final int tripsToday;
  final int lateTrips;
  final int unpaidInvoices;
  final double unpaidInvoicesTotal;
  final int openComplaints;
  final int pendingSubscriptionRequests;
  final int overdueInvoices;
}

/// عنصر نشاط حديث (إشعار) يُعرض في الرئيسية.
class ActivityItem {
  const ActivityItem({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final String? createdAt;
}

class TodayTrip {
  const TodayTrip({
    required this.id,
    required this.startTime,
    required this.status,
    required this.direction,
    required this.vehicleName,
    required this.plateNumber,
    required this.subscribersCount,
    required this.startedLate,
    this.routeName = '',
    this.groupName = '',
    this.tripDate = '',
    this.driverName = '',
    this.driverPhone = '',
    this.capacity = 0,
    this.lateReason = '',
    this.routeId = '',
    this.routeDirection = '',
    this.groupId = '',
    this.driverId = '',
    this.vehicleId = '',
    this.canEdit = false,
    this.canDelete = false,
  });

  final String id;
  final String startTime;
  final String status;
  final String direction;
  final String vehicleName;
  final String plateNumber;
  final int subscribersCount;
  final bool startedLate;
  final String routeName;
  final String groupName;
  final String tripDate;
  final String driverName;
  final String driverPhone;
  final int capacity;
  final String lateReason;
  final String routeId;
  final String routeDirection;
  final String groupId;
  final String driverId;
  final String vehicleId;
  final bool canEdit;
  final bool canDelete;

  /// اتجاه المسار يسمح باختيار الاتجاه في التعديل (both = الذهاب والعودة).
  bool directionAllowed(String value) {
    if (routeDirection.isEmpty || routeDirection == 'both') return true;
    return routeDirection == value;
  }
}

/// خيار مسار/مجموعة متاح لجدولة رحلة ضمن جهة المدير.
class TripRouteOption {
  const TripRouteOption({
    required this.id,
    required this.name,
    required this.routeType,
    required this.tripDirection,
    required this.groupId,
    required this.groupName,
    required this.destination,
    required this.stopsCount,
  });

  final String id;
  final String name;
  final String routeType;
  final String tripDirection;
  final String? groupId;
  final String groupName;
  final String destination;
  final int stopsCount;

  bool get allowsBothDirections => tripDirection == 'both';
}

class TripDriverOption {
  const TripDriverOption({
    required this.id,
    required this.name,
    required this.phone,
    required this.driverNumber,
    required this.scope,
  });

  final String id;
  final String name;
  final String phone;
  final String driverNumber;
  final String scope;
}

class TripVehicleOption {
  const TripVehicleOption({
    required this.id,
    required this.name,
    required this.plateNumber,
    required this.vehicleType,
    required this.capacity,
    required this.status,
    required this.approvalStatus,
  });

  final String id;
  final String name;
  final String plateNumber;
  final String vehicleType;
  final int capacity;
  final String status;
  final String approvalStatus;

  bool get isApproved => approvalStatus == 'approved' || approvalStatus == 'contracted';
}

/// اشتراك نشط تابع لعميل جهة، يُستخدم لبناء مجموعة الرحلة.
class TripSubscriptionOption {
  const TripSubscriptionOption({
    required this.id,
    required this.subscriberName,
    required this.childName,
    required this.schoolName,
    required this.neighborhoodName,
    required this.tripType,
    required this.pickupLat,
    required this.pickupLng,
  });

  final String id;
  final String subscriberName;
  final String childName;
  final String schoolName;
  final String neighborhoodName;
  final String tripType;
  final double pickupLat;
  final double pickupLng;

  String get displayName => childName.isNotEmpty ? childName : subscriberName;
}

/// موظف تابع لمؤسسة عميل جهة، يُستخدم لبناء مجموعة الموظفين.
class TripWorkerOption {
  const TripWorkerOption({
    required this.id,
    required this.workerName,
    required this.phone,
    required this.groupName,
    required this.subscriptionId,
  });

  final String id;
  final String workerName;
  final String phone;
  final String groupName;
  final String? subscriptionId;
}

/// خيارات نموذج جدولة الرحلة القادمة من قاعدة البيانات
/// (مسارات + سائقون + حافلات + اشتراكات وعمال الجهة لإنشاء المجموعة).
class TripOptions {
  const TripOptions({
    required this.today,
    required this.routes,
    required this.drivers,
    required this.vehicles,
    this.subscriptions = const [],
    this.workers = const [],
  });

  final String today;
  final List<TripRouteOption> routes;
  final List<TripDriverOption> drivers;
  final List<TripVehicleOption> vehicles;
  final List<TripSubscriptionOption> subscriptions;
  final List<TripWorkerOption> workers;
}

/// عضو ضمن مجموعة ركاب (طالب أو موظف) كما ترجعه `manager_passenger_groups`.
class PassengerGroupMember {
  const PassengerGroupMember({
    required this.id,
    required this.name,
    required this.subscriberName,
    this.guardianName = '',
    required this.phone,
    required this.tripType,
    required this.status,
    required this.detail,
    required this.isActive,
    this.neighborhoodName = '',
    this.locationLink = '',
    this.pickupLat,
    this.pickupLng,
  });

  final String id;
  final String name;
  final String subscriberName;
  /// اسم ولي الأمر الحقيقي (من ملف المشترك الشخصي)، ويعود للاسم المسجل إن لم يتوفر.
  final String guardianName;
  final String phone;
  final String tripType;
  final String status;
  final String detail;
  final bool isActive;

  /// اسم حي المنزل (من `manager_passenger_groups`).
  final String neighborhoodName;

  /// رابط موقع المنزل المحفوظ (قد يكون فارغاً).
  final String locationLink;

  /// إحداثيات موقع المنزل (بديل عند عدم وجود رابط).
  final double? pickupLat;
  final double? pickupLng;

  /// اسم العرض: اسم الطالب/الموظف ثم اسم ولي الأمر عند عدم توفر الاسم.
  String get displayName {
    final primary = name.trim();
    if (primary.isNotEmpty && primary != '—') return primary;
    return guardianDisplayName;
  }

  /// اسم ولي الأمر الحقيقي، ويعود إلى اسم المشترك إن لم يتوفر.
  String get guardianDisplayName {
    final guardian = guardianName.trim();
    if (guardian.isNotEmpty) return guardian;
    return subscriberName.trim();
  }

  /// رابط خريطة موقع المنزل: الرابط المحفوظ إن وُجد، وإلا رابط Google Maps
  /// من الإحداثيات. يعيد null إذا لم يتوفر أي منهما.
  String? get mapUrl {
    final link = locationLink.trim();
    if (link.startsWith('http://') || link.startsWith('https://')) return link;
    final lat = pickupLat;
    final lng = pickupLng;
    if (lat != null && lng != null && (lat != 0 || lng != 0)) {
      return 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
    }
    return null;
  }

  bool get hasMapLocation => mapUrl != null;

  bool get isGoOnly => isActive && tripType == 'go_only';

  bool get isReturnOnly => isActive && tripType == 'return_only';

  /// رحلة «العودة» تستبعد «ذهاب فقط»، ورحلة «الذهاب» تستبعد «عودة فقط»
  /// (نفس القاعدة في قاعدة البيانات دون حذف الطالب من المجموعة).
  bool excludedForDirection(String direction) => direction == 'return'
      ? isGoOnly
      : isReturnOnly;
}

/// مسار (رحلة ذهاب أو عودة) مرتبط بمجموعة ركاب.
class PassengerGroupRoute {
  const PassengerGroupRoute({
    required this.id,
    required this.name,
    required this.direction,
    required this.routeType,
    required this.destination,
    required this.stopsCount,
    required this.tripsCount,
    required this.isActive,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String direction;
  final String routeType;
  final String destination;
  final int stopsCount;
  final int tripsCount;
  final bool isActive;
  final String createdAt;

  bool get isGoRoute => direction == 'go' || direction == 'both';
  bool get isReturnRoute => direction == 'return' || direction == 'both';
}

/// مجموعة ركاب (طلاب أو موظفون) مع أعضائها ومساراتها.
/// كل مجموعة تقبل رحلتين كحد أقصى: رحلة ذهاب واحدة ورحلة عودة واحدة.
class PassengerGroup {
  const PassengerGroup({
    required this.id,
    required this.groupName,
    required this.type,
    required this.notes,
    required this.createdAt,
    required this.employingEntityId,
    required this.subscriptionIds,
    required this.workerIds,
    required this.members,
    required this.routes,
    required this.hasGoRoute,
    required this.hasReturnRoute,
  });

  final String id;
  final String groupName;
  final String type;
  final String notes;
  final String createdAt;
  final String employingEntityId;
  final List<String> subscriptionIds;
  final List<String> workerIds;
  final List<PassengerGroupMember> members;
  final List<PassengerGroupRoute> routes;
  final bool hasGoRoute;
  final bool hasReturnRoute;

  bool get isStudents => type == 'students';

  bool get isFull => hasGoRoute && hasReturnRoute;

  List<PassengerGroupMember> get activeMembers =>
      members.where((m) => m.isActive).toList();

  int get activeMembersCount => activeMembers.length;

  /// الأعضاء المؤهلون لاتجاه محدد: «العودة» تستبعد «ذهاب فقط».
  List<PassengerGroupMember> eligibleMembers(String direction) =>
      activeMembers.where((m) => !m.excludedForDirection(direction)).toList();

  int eligibleMembersCount(String direction) => eligibleMembers(direction).length;

  /// الأعضاء النشطون المستبعدون من رحلة الاتجاه المحدد مع أسمائهم.
  List<PassengerGroupMember> excludedMembers(String direction) =>
      activeMembers.where((m) => m.excludedForDirection(direction)).toList();

  List<PassengerGroupMember> get excludedOnReturn => excludedMembers('return');

  int get excludedOnReturnCount => excludedOnReturn.length;

  bool directionTaken(String direction) =>
      direction == 'return' ? hasReturnRoute : hasGoRoute;

  bool canAddDirection(String direction) =>
      !directionTaken(direction) && eligibleMembersCount(direction) > 0;

  bool get canAddAnyDirection => canAddDirection('go') || canAddDirection('return');

  PassengerGroupRoute? routeForDirection(String direction) {
    for (final route in routes) {
      if (direction == 'return' ? route.isReturnRoute : route.isGoRoute) return route;
    }
    return null;
  }

  /// سبب عدم إمكانية إضافة رحلة بالاتجاه المحدد (null إذا كان متاحاً).
  String? directionUnavailableReason(String direction) {
    final dirName = direction == 'return' ? 'العودة' : 'الذهاب';
    if (directionTaken(direction)) return 'رحلة $dirName مضافة بالفعل لهذه المجموعة';
    if (eligibleMembersCount(direction) == 0) {
      if (direction == 'return' && excludedOnReturnCount > 0) {
        return 'جميع الأعضاء النشطين باشتراك «ذهاب فقط» — لا يوجد طلاب مؤهلون للعودة';
      }
      return 'لا يوجد أعضاء نشطون في المجموعة';
    }
    return null;
  }

  /// سبب تعذّر إضافة أي رحلة للمجموعة (null إذا كانت تقبل رحلة جديدة).
  String? get unavailableReason {
    if (isFull) return 'مكتملة — لديها رحلة ذهاب ورحلة عودة';
    if (activeMembersCount == 0) return 'لا يوجد أعضاء نشطون';
    if (!canAddAnyDirection) return 'لا يوجد أعضاء مؤهلون للاتجاه المتبقي (ذهاب فقط)';
    return null;
  }
}

class HomeData {
  const HomeData({required this.stats, required this.trips, this.recentActivity = const []});

  final HomeStats stats;
  final List<TodayTrip> trips;
  final List<ActivityItem> recentActivity;
}

class ClientRow {
  const ClientRow({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.isActive,
    required this.createdAt,
    required this.childrenCount,
    required this.activeSubscriptions,
    this.accountType = 'parent',
    this.workersCount = 0,
  });

  final String id;
  final String fullName;
  final String phone;
  final bool isActive;
  final String? createdAt;
  final int childrenCount;
  final int activeSubscriptions;
  final String accountType;
  final int workersCount;

  bool get isInstitution => accountType == 'institution';
}

class ClientPage {
  const ClientPage({
    required this.rows,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<ClientRow> rows;
  final int total;
  final int page;
  final int pageSize;

  int get totalPages => total <= 0 ? 1 : ((total - 1) ~/ pageSize) + 1;
}

class ChildRow {
  const ChildRow({
    required this.id,
    required this.fullName,
    required this.gender,
    required this.dateOfBirth,
    required this.customSchoolName,
  });

  final String id;
  final String fullName;
  final String? gender;
  final String? dateOfBirth;
  final String? customSchoolName;
}

/// صفّ طلب تسجيل جديد (ولي أمر + ابن + طلب اشتراك مبدئي) من صفحة عامة خاصة
/// بجهة عمل، قبل أن يكون لمُقدِّمه حساب — بانتظار قرار مدير الجهة.
class RegistrationRequestRow {
  const RegistrationRequestRow({
    required this.id,
    required this.parentFullName,
    required this.parentPhone,
    required this.childFullName,
    required this.createdAt,
    this.childGender,
    this.childStageLabel,
    this.tripType,
    this.periodName,
    this.customSchoolName,
    this.scheduleFileUrl,
    this.notes,
  });

  final String id;
  final String parentFullName;
  final String parentPhone;
  final String childFullName;
  final String? createdAt;
  final String? childGender;
  final String? childStageLabel;
  final String? tripType;
  final String? periodName;
  final String? customSchoolName;
  final String? scheduleFileUrl;
  final String? notes;
}

class SubscriptionRow {
  const SubscriptionRow({
    required this.id,
    required this.userId,
    required this.clientName,
    required this.childId,
    required this.childName,
    required this.subscriberName,
    required this.status,
    required this.tripType,
    required this.startDate,
    required this.endDate,
    required this.createdAt,
    this.periodName,
    this.periodPrice,
    this.periodDays,
    this.customerPhone,
    this.customerAccountType,
  });

  final String id;
  final String userId;
  final String clientName;
  final String? childId;
  final String? childName;
  final String subscriberName;
  final String status;
  final String? tripType;
  final String? startDate;
  final String? endDate;
  final String? createdAt;
  final String? periodName;
  final double? periodPrice;
  final int? periodDays;
  final String? customerPhone;
  final String? customerAccountType;
}

class SubscriptionPage {
  const SubscriptionPage({
    required this.rows,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<SubscriptionRow> rows;
  final int total;
  final int page;
  final int pageSize;

  int get totalPages => total <= 0 ? 1 : ((total - 1) ~/ pageSize) + 1;
}

class ClientDetail {
  const ClientDetail({
    required this.client,
    required this.children,
    required this.subscriptions,
    this.workers = const [],
  });

  final ClientRow client;
  final List<ChildRow> children;
  final List<SubscriptionRow> subscriptions;
  final List<InstitutionWorkerRow> workers;
}

class InstitutionWorkerRow {
  const InstitutionWorkerRow({
    required this.id,
    required this.workerName,
    required this.phone,
    required this.groupName,
  });

  final String id;
  final String workerName;
  final String? phone;
  final String? groupName;
}

class InvoiceRow {
  const InvoiceRow({
    required this.id,
    required this.invoiceNumber,
    required this.amount,
    required this.status,
    required this.dueDate,
    required this.createdAt,
    required this.hasReceipt,
    required this.bankName,
    required this.subscriberName,
    required this.subscriptionId,
    this.customerName,
    this.customerPhone,
    this.subscriptionStatus,
  });

  final String id;
  final String invoiceNumber;
  final double amount;
  final String status;
  final String? dueDate;
  final String? createdAt;
  final bool hasReceipt;
  final String? bankName;
  final String subscriberName;
  final String? subscriptionId;
  final String? customerName;
  final String? customerPhone;
  final String? subscriptionStatus;
}

class InvoicePage {
  const InvoicePage({
    required this.rows,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<InvoiceRow> rows;
  final int total;
  final int page;
  final int pageSize;

  int get totalPages => total <= 0 ? 1 : ((total - 1) ~/ pageSize) + 1;
}

class InvoiceDetail {
  const InvoiceDetail({
    required this.id,
    required this.invoiceNumber,
    required this.amount,
    required this.status,
    required this.dueDate,
    required this.paymentDate,
    required this.periodStart,
    required this.periodEnd,
    required this.createdAt,
    required this.rejectionReason,
    required this.reviewedAt,
    required this.receiptImageUrl,
    required this.receiptUrl,
    required this.bankName,
    required this.subscriptionId,
    required this.subscriberName,
    required this.subscriptionStatus,
    required this.periodName,
    required this.periodDays,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.customerAccountType,
  });

  final String id;
  final String invoiceNumber;
  final double amount;
  final String status;
  final String? dueDate;
  final String? paymentDate;
  final String? periodStart;
  final String? periodEnd;
  final String? createdAt;
  final String? rejectionReason;
  final String? reviewedAt;
  final String? receiptImageUrl;
  final String? receiptUrl;
  final String? bankName;
  final String? subscriptionId;
  final String subscriberName;
  final String? subscriptionStatus;
  final String? periodName;
  final int? periodDays;
  final String? customerId;
  final String? customerName;
  final String? customerPhone;
  final String? customerAccountType;

  bool get hasReceipt => receiptImageUrl != null && receiptImageUrl!.trim().isNotEmpty;
  bool get awaitingPayment =>
      subscriptionStatus == 'pending_payment' || subscriptionStatus == 'accepted_pending_payment';
}

class SubscriptionDetail {
  const SubscriptionDetail({
    required this.id,
    required this.userId,
    required this.subscriberName,
    required this.status,
    required this.rejectionReason,
    required this.reviewedAt,
    required this.createdAt,
    required this.startDate,
    required this.endDate,
    required this.tripType,
    required this.goTime,
    required this.returnTime,
    required this.periodName,
    required this.periodPrice,
    required this.periodDays,
    required this.customerName,
    required this.customerPhone,
    required this.customerAccountType,
    required this.homeLink,
    required this.homeArea,
    required this.destinationName,
    required this.destinationLink,
    required this.childName,
    required this.childGender,
    required this.childSchool,
    required this.childGrade,
    required this.workers,
    required this.invoices,
  });

  final String id;
  final String userId;
  final String subscriberName;
  final String status;
  final String? rejectionReason;
  final String? reviewedAt;
  final String? createdAt;
  final String? startDate;
  final String? endDate;
  final String? tripType;
  final String? goTime;
  final String? returnTime;
  final String? periodName;
  final double? periodPrice;
  final int? periodDays;
  final String? customerName;
  final String? customerPhone;
  final String? customerAccountType;
  final String? homeLink;
  final String? homeArea;
  final String? destinationName;
  final String? destinationLink;
  final String? childName;
  final String? childGender;
  final String? childSchool;
  final String? childGrade;
  final List<InstitutionWorkerRow> workers;
  final List<InvoiceRow> invoices;
}

class RequestsData {
  const RequestsData({
    required this.subscriptionRequests,
    required this.receiptRequests,
    this.registrationRequests = const [],
  });

  final List<SubscriptionRow> subscriptionRequests;
  final List<InvoiceRow> receiptRequests;
  final List<RegistrationRequestRow> registrationRequests;
}

class CreatedClient {
  const CreatedClient({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.accountType,
  });

  final String id;
  final String fullName;
  final String phone;
  final String accountType;
}

class ComplaintRow {
  const ComplaintRow({
    required this.id,
    required this.userId,
    required this.clientName,
    required this.type,
    required this.description,
    required this.status,
    required this.adminReply,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String clientName;
  final String type;
  final String description;
  final String status;
  final String? adminReply;
  final String? createdAt;
}

class VehicleImageRow {
  const VehicleImageRow({
    required this.id,
    required this.path,
    required this.sortOrder,
    this.url,
    this.view = '',
  });

  final String id;
  final String path;
  final int sortOrder;
  final String? url;
  final String view;
}

class VehicleRow {
  const VehicleRow({
    required this.id,
    required this.name,
    required this.plateNumber,
    required this.vehicleType,
    required this.capacity,
    required this.status,
    required this.model,
    required this.year,
    this.color = '',
    this.manufacturer = '',
    this.chassisNumber = '',
    this.approvalStatus = 'registered',
    this.notes = '',
    this.createdAt,
    this.upcomingTrips = 0,
    this.images = const [],
  });

  final String id;
  final String name;
  final String plateNumber;
  final String? vehicleType;
  final int capacity;
  final String status;
  final String? model;
  final int? year;
  final String color;
  final String manufacturer;
  final String chassisNumber;
  final String approvalStatus;
  final String notes;
  final String? createdAt;
  final int upcomingTrips;
  final List<VehicleImageRow> images;

  String? get coverImageUrl {
    for (final image in images) {
      if (image.url != null && image.url!.isNotEmpty) return image.url;
    }
    return null;
  }
}

class DriverRow {
  const DriverRow({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.driverNumber,
    required this.isActive,
    this.licenseNumber = '',
    this.scope = '',
    this.avatarUrl,
    this.createdAt,
    this.upcomingTrips = 0,
  });

  final String id;
  final String fullName;
  final String phone;
  final String? driverNumber;
  final bool isActive;
  final String licenseNumber;
  final String scope;
  final String? avatarUrl;
  final String? createdAt;
  final int upcomingTrips;
}

class FleetData {
  const FleetData({required this.vehicles, required this.drivers});

  final List<VehicleRow> vehicles;
  final List<DriverRow> drivers;
}

class MonthlyReport {
  const MonthlyReport({
    required this.month,
    required this.clients,
    required this.totalSubscriptions,
    required this.subscriptionsByStatus,
    required this.tripsCompleted,
    required this.tripsCancelled,
    required this.tripsOther,
    required this.complaintsTotal,
    required this.complaintsOpen,
    required this.invoicesPaidCount,
    required this.invoicesPaidTotal,
    required this.invoicesUnpaidCount,
    required this.invoicesUnpaidTotal,
  });

  final String month;
  final int clients;
  final int totalSubscriptions;
  final Map<String, int> subscriptionsByStatus;
  final int tripsCompleted;
  final int tripsCancelled;
  final int tripsOther;
  final int complaintsTotal;
  final int complaintsOpen;
  final int invoicesPaidCount;
  final double invoicesPaidTotal;
  final int invoicesUnpaidCount;
  final double invoicesUnpaidTotal;

  int statusCount(String status) => subscriptionsByStatus[status] ?? 0;
}

class EntityInfo {
  const EntityInfo({
    required this.name,
    required this.ownerName,
    required this.phone,
    required this.email,
    required this.website,
    required this.city,
    required this.address,
    required this.crNumber,
    required this.vatNumber,
    required this.bankName,
    required this.bankAccountName,
    required this.iban,
    required this.signatoryName,
    required this.signatoryTitle,
    required this.isActive,
    required this.notes,
    this.legalNameEn,
    this.brandNameAr,
    this.footerNote,
    this.logoPath,
    this.stampPath,
    this.signaturePath,
  });

  final String name;
  final String ownerName;
  final String phone;
  final String? email;
  final String? website;
  final String? city;
  final String? address;
  final String? crNumber;
  final String? vatNumber;
  final String? bankName;
  final String? bankAccountName;
  final String? iban;
  final String? signatoryName;
  final String? signatoryTitle;
  final bool isActive;
  final String? notes;
  final String? legalNameEn;
  final String? brandNameAr;
  final String? footerNote;
  final String? logoPath;
  final String? stampPath;
  final String? signaturePath;

  /// اسم العرض: التجاري إن وُجد وإلا القانوني.
  String get displayName => (brandNameAr != null && brandNameAr!.isNotEmpty) ? brandNameAr! : name;
}
