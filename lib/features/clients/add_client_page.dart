import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data/manager_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';

/// نموذج إضافة حساب عميل جديد لجهة المدير: ولي أمر أو مؤسسة.
/// ينشئ الحساب عبر RPC آمنة (`manager_create_client`) تربطه بجهة المدير تلقائياً،
/// ويدخل المستخدم لاحقاً برقم جواله وكلمة المرور نفسها.
class AddClientPage extends StatefulWidget {
  const AddClientPage({
    super.key,
    required this.repository,
    required this.accountType,
  });

  final ManagerRepository repository;
  final String accountType; // parent | institution

  @override
  State<AddClientPage> createState() => _AddClientPageState();
}

class _AddClientPageState extends State<AddClientPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();

  bool _obscure = true;
  bool _submitting = false;
  String? _error;

  bool get _isInstitution => widget.accountType == 'institution';
  String get _title => _isInstitution ? 'إضافة مؤسسة' : 'إضافة ولي أمر';

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final created = await widget.repository.createClient(
        accountType: widget.accountType,
        fullName: collapseName(_nameCtrl.text),
        phone: normalizeDigits(_phoneCtrl.text).trim(),
        password: _passwordCtrl.text,
        locationLink: _locationCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleLabel = _isInstitution ? 'المؤسسة' : 'ولي الأمر';
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: _isInstitution
                                        ? AppColors.accentSoft
                                        : AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    _isInstitution
                                        ? Icons.apartment_rounded
                                        : Icons.family_restroom_rounded,
                                    color: _isInstitution ? AppColors.accent : AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _title,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'سيُنسب $roleLabel تلقائياً إلى جهة العمل الحالية وتظهر له طلباته وفواتيره فقط.',
                                        style: const TextStyle(
                                          color: AppColors.onSurfaceVariant,
                                          fontSize: 12.5,
                                          height: 1.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            if (_error != null) ...[
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: AppColors.errorSoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      color: AppColors.error,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: const TextStyle(
                                          color: AppColors.error,
                                          fontSize: 13,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            TextFormField(
                              controller: _nameCtrl,
                              enabled: !_submitting,
                              textInputAction: TextInputAction.next,
                              maxLength: 100,
                              validator: (value) => validateClientName(value ?? ''),
                              decoration: InputDecoration(
                                labelText: _isInstitution ? 'اسم المؤسسة' : 'اسم ولي الأمر',
                                prefixIcon: const Icon(Icons.person_outline_rounded),
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _phoneCtrl,
                              enabled: !_submitting,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
                              textDirection: TextDirection.ltr,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]')),
                                LengthLimitingTextInputFormatter(10),
                              ],
                              validator: (value) => validateClientPhone(value ?? ''),
                              decoration: const InputDecoration(
                                labelText: 'رقم الجوال',
                                hintText: '05xxxxxxxx',
                                prefixIcon: Icon(Icons.phone_iphone_rounded),
                                helperText: '10 أرقام تبدأ بـ 05 — يُستخدم للدخول إلى المنصة',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _locationCtrl,
                              enabled: !_submitting,
                              keyboardType: TextInputType.url,
                              textInputAction: TextInputAction.next,
                              textDirection: TextDirection.ltr,
                              maxLength: 500,
                              validator: (value) => validateLocationLink(value ?? ''),
                              decoration: InputDecoration(
                                labelText: _isInstitution
                                    ? 'رابط موقع المؤسسة (اختياري)'
                                    : 'رابط موقع البيت (اختياري)',
                                hintText: 'https://maps.app.goo.gl/...',
                                prefixIcon: const Icon(Icons.location_on_outlined),
                                helperText: 'الصق رابط الموقع من خرائط Google',
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _passwordCtrl,
                              enabled: !_submitting,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.next,
                              validator: (value) => validateClientPassword(value ?? ''),
                              decoration: InputDecoration(
                                labelText: 'كلمة المرور',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                helperText: '8 أحرف على الأقل',
                                suffixIcon: IconButton(
                                  tooltip: _obscure ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _confirmCtrl,
                              enabled: !_submitting,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'تأكيد كلمة المرور مطلوب';
                                }
                                if (value != _passwordCtrl.text) {
                                  return 'كلمتا المرور غير متطابقتين';
                                }
                                return null;
                              },
                              decoration: const InputDecoration(
                                labelText: 'تأكيد كلمة المرور',
                                prefixIcon: Icon(Icons.lock_reset_rounded),
                              ),
                            ),
                            const SizedBox(height: 18),
                            SizedBox(
                              height: 50,
                              child: FilledButton.icon(
                                onPressed: _submitting ? null : _submit,
                                icon: _submitting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        _isInstitution
                                            ? Icons.add_business_rounded
                                            : Icons.person_add_alt_1_rounded,
                                      ),
                                label: Text(_submitting ? 'جارٍ إنشاء الحساب...' : 'إضافة $roleLabel'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const NoticeBanner(
                        text:
                            'يدخل المستخدم إلى تطبيق مسارات برقم الجوال وكلمة المرور اللذين تحددهما هنا، لذا شاركهما معه بعد الإضافة. لن يستطيع تسجيل الدخول قبل ذلك.',
                        icon: Icons.key_rounded,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
