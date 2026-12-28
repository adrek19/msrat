// أدوات تنسيق وتواريخ مشتركة في لوحة التحكم.

String twoDigits(int value) => value.toString().padLeft(2, '0');

/// الوقت الحالي بتوقيت الرياض (UTC+3 بلا توقيت صيفي).
DateTime riyadhNow() => DateTime.now().toUtc().add(const Duration(hours: 3));

/// تاريخ اليوم بصيغة yyyy-MM-dd بتوقيت الرياض.
String riyadhToday() {
  final now = riyadhNow();
  return '${now.year}-${twoDigits(now.month)}-${twoDigits(now.day)}';
}

/// الشهر الحالي بصيغة yyyy-MM بتوقيت الرياض.
String riyadhMonth() {
  final now = riyadhNow();
  return '${now.year}-${twoDigits(now.month)}';
}

/// بريد الدخول الموحّد للمنصة: الجوال@masarat.app (مطابق للوحة الأم وتطبيق العميل).
String masaratEmail(String phone) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  return '$digits@masarat.app';
}

final RegExp kSaudiPhonePattern = RegExp(r'^05\d{8}$');

const List<String> kArabicMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// yyyy-MM → «ديسمبر 2026».
String monthLabel(String yearMonth) {
  final parts = yearMonth.split('-');
  if (parts.length != 2) return yearMonth;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) return yearMonth;
  return '${kArabicMonths[month - 1]} $year';
}

/// إزاحة شهر بصيغة yyyy-MM (delta = -1 للسابق، +1 للتالي).
String shiftMonth(String yearMonth, int delta) {
  final parts = yearMonth.split('-');
  final year = int.tryParse(parts[0]) ?? 2000;
  final month = int.tryParse(parts[1]) ?? 1;
  final total = year * 12 + (month - 1) + delta;
  final newYear = total ~/ 12;
  final newMonth = total % 12 + 1;
  return '$newYear-${twoDigits(newMonth)}';
}

/// حدود شهر yyyy-MM: البداية والبداية التالية.
({String start, String nextStart}) monthRange(String yearMonth) {
  final start = '$yearMonth-01';
  return (start: start, nextStart: '${shiftMonth(yearMonth, 1)}-01');
}

/// تاريخ ووقت مقروء من طابع زمني ISO.
String formatDateTime(String? iso) {
  if (iso == null || iso.isEmpty) return '—';
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  final d = parsed.toLocal();
  return '${d.year}/${twoDigits(d.month)}/${twoDigits(d.day)} ${twoDigits(d.hour)}:${twoDigits(d.minute)}';
}

/// تاريخ فقط من طابع زمني ISO.
String formatDate(String? iso) {
  if (iso == null || iso.isEmpty) return '—';
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso.length >= 10 ? iso.substring(0, 10) : iso;
  final d = parsed.toLocal();
  return '${d.year}/${twoDigits(d.month)}/${twoDigits(d.day)}';
}

/// تنسيق مبلغ بالريال.
String formatMoney(num value) {
  final rounded = value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
  return '$rounded ر.س';
}

/// «HH:mm» من عمود time.
String formatTime(String? time) {
  if (time == null || time.isEmpty) return '—';
  return time.length >= 5 ? time.substring(0, 5) : time;
}

// ── تسميات الحالات (مطابقة لـ lib/status-labels.ts في اللوحة الأم) ──────────

const Map<String, String> kSubscriptionStatusLabel = {
  'active': 'نشط',
  'under_review': 'قيد المراجعة',
  'accepted_pending_payment': 'مقبول بانتظار الدفع',
  'pending_payment': 'بانتظار الدفع',
  'expired': 'منتهي',
  'rejected': 'مرفوض',
  'cancelled': 'ملغي',
  'deleted': 'محذوف',
  'pending_deletion': 'بانتظار الحذف',
};

const Map<String, String> kComplaintStatusLabel = {
  'open': 'مفتوحة',
  'in_review': 'قيد المراجعة',
  'resolved': 'تم الحل',
  'closed': 'مغلقة',
};

const Map<String, String> kTripStatusLabel = {
  'not_started': 'لم تبدأ',
  'pending': 'بانتظار الانطلاق',
  'departed': 'انطلقت',
  'journey_started': 'بدأت الرحلة',
  'en_route': 'في الطريق',
  'in_progress': 'جارية',
  'on_the_way': 'في الطريق',
  'on_the_way_to_you': 'في الطريق إليك',
  'arrived_at_location': 'وصل للموقع',
  'on_board': 'على متن الحافلة',
  'boarded': 'تم الصعود',
  'collection_finished': 'انتهى التجميع',
  'arrived': 'وصلت',
  'completed': 'مكتملة',
  'suspended': 'معلّقة',
  'cancelled': 'ملغاة',
};

const Map<String, String> kVehicleStatusLabel = {
  'active': 'نشطة',
  'maintenance': 'في الصيانة',
  'inactive': 'غير نشطة',
  'retired': 'متقاعدة',
  'unknown': 'غير معروفة',
};

const Map<String, String> kVehicleTypeLabel = {
  'mini_bus': 'حافلة صغيرة',
  'large_bus': 'حافلة كبيرة',
  'van': 'فان',
  'car': 'سيارة',
};

const Map<String, String> kTripDirectionLabel = {
  'go': 'ذهاب',
  'return': 'عودة',
};

/// نوع مجموعة الركاب (طلاب / موظفون) كما تخزنه `passenger_groups.type`.
const Map<String, String> kGroupTypeLabel = {
  'students': 'طلاب',
  'employees': 'موظفون',
};

const Map<String, String> kTripTypeLabel = {
  'morning': 'صباحي',
  'evening': 'مسائي',
  'go': 'ذهاب',
  'return': 'عودة',
  'round_trip': 'ذهاب وعودة',
  'go_only': 'ذهاب فقط',
  'return_only': 'عودة فقط',
  'go_and_return': 'ذهاب وعودة',
};

const Map<String, String> kGenderLabel = {
  'male': 'ذكر',
  'female': 'أنثى',
};

const Map<String, String> kAccountTypeLabel = {
  'parent': 'ولي أمر',
  'institution': 'مؤسسة',
  'driver': 'سائق',
  'employee': 'موظف',
  'owner': 'مالك',
  'entity_manager': 'مدير جهة',
  'admin': 'مدير النظام',
};

const Map<String, String> kInvoiceStatusLabel = {
  'pending': 'بانتظار الدفع',
  'under_review': 'قيد مراجعة الإيصال',
  'paid': 'مدفوعة',
  'rejected': 'مرفوضة',
};

StatusTone invoiceTone(String? status) {
  switch (status) {
    case 'paid':
      return StatusTone.success;
    case 'under_review':
      return StatusTone.info;
    case 'pending':
      return StatusTone.warning;
    case 'rejected':
      return StatusTone.error;
    default:
      return StatusTone.neutral;
  }
}

String statusLabel(Map<String, String> map, String? code, {String fallback = '—'}) {
  if (code == null || code.isEmpty) return fallback;
  return map[code] ?? code;
}

// ── تحقق النماذج (مطابق لقواعد اللوحة الأم) ─────────────────────────────────

const double kMaxInvoiceAmount = 1000000;

/// تحويل الأرقام العربية-الهندية والفارسية إلى أرقام لاتينية.
String normalizeDigits(String input) {
  final buf = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buf.writeCharCode(0x30 + (rune - 0x0660));
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buf.writeCharCode(0x30 + (rune - 0x06F0));
    } else if (rune == 0x066B) {
      // الفاصلة العشرية العربية «٫»
      buf.writeCharCode(0x2E);
    } else {
      buf.writeCharCode(rune);
    }
  }
  return buf.toString();
}

/// التحقق من مبلغ الفاتورة: رقم أكبر من صفر، منزلتان عشريتان كحد أقصى، وبحد أعلى.
({double? value, String? error}) parseInvoiceAmount(String raw) {
  final s = normalizeDigits(raw).trim();
  if (s.isEmpty) return (value: null, error: 'مبلغ الفاتورة مطلوب');
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(s)) {
    return (value: null, error: 'المبلغ يجب أن يكون رقماً صحيحاً أكبر من صفر');
  }
  final parts = s.split('.');
  if (parts.length == 2 && parts[1].length > 2) {
    return (value: null, error: 'المبلغ يجب ألا يتجاوز منزلتين عشريتين');
  }
  final value = double.tryParse(s);
  if (value == null || value <= 0) {
    return (value: null, error: 'المبلغ يجب أن يكون رقماً صحيحاً أكبر من صفر');
  }
  if (value > kMaxInvoiceAmount) {
    return (value: null, error: 'المبلغ يتجاوز الحد المسموح');
  }
  return (value: double.parse(value.toStringAsFixed(2)), error: null);
}

/// التحقق من سبب الرفض/الحذف: مطلوب و10 أحرف على الأقل.
String? validateRejectReason(String raw, {String label = 'سبب الرفض'}) {
  final s = raw.trim();
  if (s.isEmpty) return '$label مطلوب';
  if (s.length < 10) return '$label يجب ألا يقل عن 10 أحرف';
  return null;
}

/// دمج المسافات الزائدة في الاسم.
String collapseName(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');

String? validateClientName(String raw) {
  final s = collapseName(raw);
  if (s.isEmpty) return 'الاسم مطلوب';
  if (s.length > 100) return 'الاسم يجب ألا يتجاوز 100 حرف';
  return null;
}

String? validateClientPhone(String raw) {
  final s = normalizeDigits(raw).trim();
  if (s.isEmpty) return 'رقم الهاتف مطلوب';
  if (!kSaudiPhonePattern.hasMatch(s)) {
    return 'رقم الهاتف يجب أن يبدأ بـ 05 ويتكون من 10 أرقام';
  }
  return null;
}

/// رابط الموقع (اختياري): يجب أن يكون رابط http(s) بلا مسافات، حتى 500 حرف.
String? validateLocationLink(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  if (s.length > 500) return 'رابط الموقع طويل جداً';
  if (!RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(s)) {
    return 'الصق رابطاً صحيحاً يبدأ بـ https://';
  }
  return null;
}

String? validateClientPassword(String raw) {
  if (raw.isEmpty) return 'كلمة المرور مطلوبة';
  if (raw.length < 8) return 'كلمة المرور يجب ألا تقل عن 8 أحرف';
  return null;
}

/// استخراج مفتاح التخزين من قيمة `receipt_image_url` سواء كانت مفتاحاً مباشراً
/// أو رابطاً موقّعاً كاملاً (كما يخزّنه تطبيق العميل).
String toReceiptKey(String stored) {
  final raw = stored.trim();
  var key = raw;
  if (raw.startsWith('http://') || raw.startsWith('https://')) {
    final uri = Uri.tryParse(raw);
    if (uri != null) {
      final m = RegExp(
        r'/storage/v1/object/(?:sign|public|authenticated)/subscription-files/(.+)$',
      ).firstMatch(uri.path);
      if (m != null) key = Uri.decodeComponent(m.group(1)!);
    }
    return key;
  }
  key = key.replaceFirst(RegExp(r'^/+'), '');
  key = key.replaceFirst(RegExp(r'^subscription-files/'), '');
  return key;
}

/// لون شريحة الحالة حسب القيمة.
enum StatusTone { success, warning, error, neutral, info }

StatusTone subscriptionTone(String? status) {
  switch (status) {
    case 'active':
      return StatusTone.success;
    case 'under_review':
    case 'accepted_pending_payment':
    case 'pending_payment':
    case 'pending_deletion':
      return StatusTone.warning;
    case 'expired':
    case 'rejected':
    case 'deleted':
      return StatusTone.error;
    default:
      return StatusTone.neutral;
  }
}

StatusTone complaintTone(String? status) {
  switch (status) {
    case 'resolved':
      return StatusTone.success;
    case 'closed':
      return StatusTone.neutral;
    case 'in_review':
      return StatusTone.warning;
    case 'open':
    default:
      return StatusTone.info;
  }
}

StatusTone tripTone(String? status) {
  switch (status) {
    case 'completed':
    case 'arrived':
      return StatusTone.success;
    case 'cancelled':
      return StatusTone.error;
    case 'suspended':
      return StatusTone.warning;
    default:
      return StatusTone.info;
  }
}

StatusTone vehicleTone(String? status) {
  switch (status) {
    case 'active':
      return StatusTone.success;
    case 'maintenance':
      return StatusTone.warning;
    case 'retired':
      return StatusTone.error;
    default:
      return StatusTone.neutral;
  }
}
