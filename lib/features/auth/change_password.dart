import 'package:flutter/material.dart';

import '../../core/auth/manager_auth_controller.dart';
import '../../core/theme/app_theme.dart';

/// نموذج تغيير كلمة المرور — يُستخدم في الصفحة الإجبارية أول دخول وفي الإعدادات.
class ChangePasswordForm extends StatefulWidget {
  const ChangePasswordForm({super.key, required this.controller, this.forced = false});

  final ManagerAuthController controller;
  final bool forced;

  @override
  State<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<ChangePasswordForm> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final error = await widget.controller.changePassword(_currentCtrl.text, _newCtrl.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _loading = false;
        _error = error;
      });
      return;
    }
    if (widget.controller.status == ManagerAuthStatus.signedOut) return;
    _currentCtrl.clear();
    _newCtrl.clear();
    _confirmCtrl.clear();
    setState(() => _loading = false);
    if (!widget.forced) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تغيير كلمة المرور بنجاح')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _currentCtrl,
            obscureText: _obscure,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'كلمة المرور الحالية',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
            validator: (v) => (v ?? '').isEmpty ? 'أدخل كلمة المرور الحالية' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _newCtrl,
            obscureText: _obscure,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'كلمة المرور الجديدة',
              helperText: '8 أحرف على الأقل',
              prefixIcon: Icon(Icons.lock_reset_rounded),
            ),
            validator: (v) {
              final value = v ?? '';
              if (value.length < 8) return 'كلمة المرور يجب ألا تقل عن 8 أحرف';
              if (value == _currentCtrl.text) return 'اختر كلمة مرور مختلفة عن الحالية';
              return null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _confirmCtrl,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!_loading) _submit();
            },
            decoration: const InputDecoration(
              labelText: 'تأكيد كلمة المرور الجديدة',
              prefixIcon: Icon(Icons.verified_user_outlined),
            ),
            validator: (v) =>
                (v ?? '') != _newCtrl.text ? 'كلمة المرور وتأكيدها غير متطابقين' : null,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 18,
              ),
              label: Text(_obscure ? 'إظهار كلمات المرور' : 'إخفاء كلمات المرور'),
            ),
          ),
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.errorSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.error, fontSize: 13, height: 1.5),
              ),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _loading ? null : _submit,
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                  )
                : const Text('حفظ كلمة المرور الجديدة'),
          ),
        ],
      ),
    );
  }
}

/// صفحة إجبارية تظهر عند أول دخول بكلمة مرور مؤقتة.
class ForcedPasswordPage extends StatelessWidget {
  const ForcedPasswordPage({super.key, required this.controller});

  final ManagerAuthController controller;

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
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.lock_reset_rounded, size: 44, color: AppColors.primary),
                      const SizedBox(height: 10),
                      const Text(
                        'تغيير كلمة المرور',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'تدخل للمرة الأولى بكلمة مرور مؤقتة. اختر كلمة مرور جديدة لحسابك للمتابعة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13, height: 1.5),
                      ),
                      const SizedBox(height: 20),
                      ChangePasswordForm(controller: controller, forced: true),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: controller.signOut,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('تسجيل الخروج'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
