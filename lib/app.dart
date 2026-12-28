import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/auth/manager_auth_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/change_password.dart';
import 'features/auth/login_page.dart';
import 'features/shell/manager_shell.dart';

/// جذر تطبيق «لوحة التحكم»: يوجّه المستخدم حسب حالة جلسته:
/// تحميل → تسجيل دخول → تغيير كلمة المرور المؤقتة → لوحة المدير.
class MasaratControlPanelApp extends StatelessWidget {
  const MasaratControlPanelApp({super.key, required this.auth});

  final ManagerAuthController auth;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'لوحة التحكم',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          switch (auth.status) {
            case ManagerAuthStatus.loading:
              return const _SplashPage();
            case ManagerAuthStatus.signedOut:
              return LoginPage(controller: auth);
            case ManagerAuthStatus.mustChangePassword:
              return ForcedPasswordPage(controller: auth);
            case ManagerAuthStatus.ready:
              final ctx = auth.context;
              if (ctx == null) return LoginPage(controller: auth);
              return ManagerShell(auth: auth, context_: ctx);
          }
        },
      ),
    );
  }
}

class _SplashPage extends StatelessWidget {
  const _SplashPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.primaryDeep, AppColors.primary],
          ),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _BrandMark(),
              SizedBox(height: 16),
              Text(
                'لوحة التحكم',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'جاري التحقق من الجلسة...',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              SizedBox(height: 22),
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 72,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: const Text(
        'م',
        style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800),
      ),
    );
  }
}
