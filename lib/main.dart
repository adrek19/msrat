import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/auth/manager_auth_controller.dart';
import 'core/config/supabase_config.dart';

/// لوحة التحكم — تطبيق مدير جهة العمل (Flutter مستقل عن لوحة التحكم الأم).
///
/// يتصل بمشروع Supabase نفسه بالمفتاح العام (anon/publishable) تحت سياسات RLS
/// الخاصة بمدير جهة العمل، بلا أي مفتاح خدمة.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.anonKey,
  );
  final auth = ManagerAuthController();
  runApp(MasaratControlPanelApp(auth: auth));
}
