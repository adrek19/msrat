import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../utils/format.dart';

enum ManagerAuthStatus { loading, signedOut, mustChangePassword, ready }

/// مدير جلسة حساب مدير جهة العمل:
/// - التحقق من نوع الحساب `entity_manager` وتفعيله وتفعيل الجهة عبر `my_entity_id()`.
/// - إجبار تغيير كلمة المرور المؤقتة عند أول دخول.
/// - كل القراءات بعدها تتم بجلسة المستخدم نفسها تحت RLS.
class ManagerAuthController extends ChangeNotifier {
  ManagerAuthController() {
    _authSub = _client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedOut && _status != ManagerAuthStatus.signedOut) {
        _apply(ManagerAuthStatus.signedOut, context: null, message: null);
      }
    });
    restore();
  }

  final SupabaseClient _client = Supabase.instance.client;
  StreamSubscription<AuthState>? _authSub;

  ManagerAuthStatus _status = ManagerAuthStatus.loading;
  ManagerContext? _context;
  String? _message;
  bool _disposed = false;

  ManagerAuthStatus get status => _status;
  ManagerContext? get context => _context;
  String? get message => _message;

  void _apply(ManagerAuthStatus status, {ManagerContext? context, String? message}) {
    if (_disposed) return;
    _status = status;
    _context = context;
    _message = message;
    notifyListeners();
  }

  Future<void> restore() async {
    final session = _client.auth.currentSession;
    if (session == null) {
      _apply(ManagerAuthStatus.signedOut);
      return;
    }
    await _resolveSession();
  }

  /// يحدد الدور من قاعدة البيانات: بروفايل نشط بنوع entity_manager + جهة نشطة.
  Future<void> _resolveSession() async {
    final session = _client.auth.currentSession;
    if (session == null) {
      _apply(ManagerAuthStatus.signedOut);
      return;
    }
    try {
      final userId = session.user.id;
      final profile = await _client
          .from('profiles')
          .select('account_type,full_name,is_active')
          .eq('id', userId)
          .maybeSingle();

      final isManager = profile != null &&
          profile['account_type'] == 'entity_manager' &&
          profile['is_active'] == true;
      if (!isManager) {
        await _safeSignOut();
        _apply(
          ManagerAuthStatus.signedOut,
          message: 'هذا التطبيق مخصص لحسابات مديري جهات العمل',
        );
        return;
      }

      // my_entity_id ترجع فراغاً إذا كان المدير موقوفاً أو الجهة معطّلة.
      final entityRaw = await _client.rpc('my_entity_id');
      final entityId = entityRaw is String && entityRaw.isNotEmpty ? entityRaw : null;
      if (entityId == null) {
        await _safeSignOut();
        _apply(
          ManagerAuthStatus.signedOut,
          message: 'حساب المدير موقوف أو جهة العمل غير مفعّلة — راجع لوحة التحكم الأم',
        );
        return;
      }

      String entityName = '';
      try {
        final entity = await _client
            .from('employing_entities')
            .select('name_ar')
            .eq('id', entityId)
            .maybeSingle();
        entityName = (entity?['name_ar'] as String?) ?? '';
      } catch (_) {
        // اسم الجهة للعرض فقط؛ لا يمنع الدخول.
      }

      final ctx = ManagerContext(
        userId: userId,
        entityId: entityId,
        managerName: ((profile['full_name'] as String?) ?? '').trim(),
        entityName: entityName,
      );
      final mustChange = _client.auth.currentUser?.userMetadata?['must_change_password'] == true;
      _apply(
        mustChange ? ManagerAuthStatus.mustChangePassword : ManagerAuthStatus.ready,
        context: ctx,
      );
    } catch (_) {
      // جلسة تالفة أو RPC غير متاح: لا نُبقي جلسة غير مُتحقق منها.
      await _safeSignOut();
      _apply(
        ManagerAuthStatus.signedOut,
        message: 'تعذّر التحقق من الحساب — تحقق من الاتصال وحاول مجدداً',
      );
    }
  }

  Future<void> _safeSignOut() async {
    try {
      await _client.auth.signOut();
    } catch (_) {
      // best-effort
    }
  }

  /// يسجّل الدخول ويعيد رسالة خطأ عربية عند الفشل، أو null عند النجاح.
  Future<String?> signIn(String phone, String password) async {
    final cleanPhone = phone.trim();
    if (!kSaudiPhonePattern.hasMatch(cleanPhone)) {
      return 'رقم الجوال يجب أن يبدأ بـ 05 ويتكون من 10 أرقام';
    }
    if (password.isEmpty) return 'أدخل كلمة المرور';

    try {
      await _client.auth.signInWithPassword(
        email: masaratEmail(cleanPhone),
        password: password,
      );
    } on AuthException {
      return 'بيانات الدخول غير صحيحة';
    } catch (_) {
      return 'تعذّر الاتصال — تحقق من الشبكة وحاول مجدداً';
    }

    await _resolveSession();
    if (_status == ManagerAuthStatus.signedOut) {
      return _message ?? 'تعذّر تسجيل الدخول';
    }
    return null;
  }

  /// تغيير كلمة المرور بجلسة المدير نفسها (بلا مفتاح خدمة).
  /// يعيد رسالة خطأ عربية أو null عند النجاح.
  Future<String?> changePassword(String currentPassword, String newPassword) async {
    if (newPassword.length < 8) return 'كلمة المرور الجديدة يجب ألا تقل عن 8 أحرف';
    if (newPassword == currentPassword) return 'كلمة المرور الجديدة يجب أن تختلف عن الحالية';

    final email = _client.auth.currentUser?.email;
    if (email == null || email.isEmpty) return 'انتهت الجلسة — سجّل الدخول مجدداً';

    // التأكد من أن كلمة المرور الحالية صحيحة قبل التغيير.
    try {
      await _client.auth.signInWithPassword(email: email, password: currentPassword);
    } on AuthException {
      return 'كلمة المرور الحالية غير صحيحة';
    } catch (_) {
      return 'تعذّر التحقق من كلمة المرور الحالية — حاول مجدداً';
    }

    try {
      await _client.auth.updateUser(
        UserAttributes(
          password: newPassword,
          data: {'must_change_password': false},
        ),
      );
    } on AuthException catch (e) {
      return e.message.isEmpty ? 'تعذّر تغيير كلمة المرور — حاول مجدداً' : 'تعذّر تغيير كلمة المرور: ${e.message}';
    } catch (_) {
      return 'تعذّر تغيير كلمة المرور — حاول مجدداً';
    }

    // قد تُنهى الجلسة بعد تغيير كلمة المرور في بعض الإعدادات.
    if (_client.auth.currentSession == null) {
      _apply(
        ManagerAuthStatus.signedOut,
        message: 'تم تغيير كلمة المرور — سجّل الدخول بكلمة المرور الجديدة',
      );
      return null;
    }
    final ctx = _context;
    if (ctx != null) {
      _apply(ManagerAuthStatus.ready, context: ctx);
    }
    return null;
  }

  Future<void> signOut() async {
    await _safeSignOut();
    _apply(ManagerAuthStatus.signedOut);
  }

  @override
  void dispose() {
    _disposed = true;
    _authSub?.cancel();
    super.dispose();
  }
}
