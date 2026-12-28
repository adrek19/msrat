import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/auth/manager_auth_controller.dart';
import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../auth/change_password.dart';

/// الإعدادات: بيانات الحساب المقفلة (تُعدَّل من اللوحة الأم) + نموذج بيانات
/// المؤسسة الكاملة (الشعار/الختم/الضريبي/البنك) التي تظهر على التقارير
/// والسندات والفواتير حين يطبعها المدير + تغيير كلمة المرور + الخروج.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.context_,
    required this.repository,
    required this.auth,
  });

  final ManagerContext context_;
  final ManagerRepository repository;
  final ManagerAuthController auth;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Future<EntityInfo?> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.fetchEntityInfo(widget.context_.entityId);
  }

  void _retry() {
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PageHeading(
                  title: 'الإعدادات',
                  subtitle: 'بيانات جهتك وكلمة المرور',
                ),
                const SizedBox(height: 14),
                AsyncView<EntityInfo?>(
                  future: _future,
                  onRetry: _retry,
                  builder: (context, info) {
                    if (info == null) {
                      return const SectionCard(
                        title: 'بيانات الجهة',
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: EmptyState(
                            title: 'تعذّر العثور على بيانات الجهة',
                            icon: Icons.apartment_outlined,
                          ),
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LockedIdentityCard(info: info),
                        const SizedBox(height: 14),
                        _EntityProfileForm(
                          repository: widget.repository,
                          entityId: widget.context_.entityId,
                          info: info,
                          onSaved: _retry,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                SectionCard(
                  title: 'تغيير كلمة المرور',
                  hint: '8 أحرف على الأقل، وتختلف عن كلمة المرور الحالية',
                  child: ChangePasswordForm(controller: widget.auth),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: widget.auth.signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('تسجيل الخروج'),
                ),
                const SizedBox(height: 18),
                const Text(
                  'لوحة التحكم — مسارات\nحساب مدير جهة العمل',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12, height: 1.6),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// بيانات الحساب الأساسية التي لا يعدّلها مدير الجهة — تُدخل من اللوحة الأم.
class _LockedIdentityCard extends StatelessWidget {
  const _LockedIdentityCard({required this.info});

  final EntityInfo info;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'بيانات الحساب',
      hint: 'اسم الجهة والمالك والجوال والتفعيل — تُدخل وتُعدَّل من لوحة التحكم الأم',
      trailing: StatusChip(
        label: info.isActive ? 'نشطة' : 'موقوفة',
        tone: info.isActive ? StatusTone.success : StatusTone.error,
      ),
      child: Column(
        children: [
          InfoRow(label: 'اسم الجهة', value: info.name),
          InfoRow(label: 'المالك', value: info.ownerName),
          InfoRow(label: 'الجوال', value: info.phone, ltr: true),
          if (info.notes != null) InfoRow(label: 'ملاحظات', value: info.notes!),
        ],
      ),
    );
  }
}

/// نموذج تعديل بيانات المؤسسة الكاملة (الهوية والمستندات)، يحفظها عبر RPC
/// آمنة. هذه البيانات تُستخدم تلقائياً في تصدير التقارير وطباعة الفواتير
/// بشعار الجهة ومعلوماتها الضريبية والبنكية.
class _EntityProfileForm extends StatefulWidget {
  const _EntityProfileForm({
    required this.repository,
    required this.entityId,
    required this.info,
    required this.onSaved,
  });

  final ManagerRepository repository;
  final String entityId;
  final EntityInfo info;
  final VoidCallback onSaved;

  @override
  State<_EntityProfileForm> createState() => _EntityProfileFormState();
}

class _EntityProfileFormState extends State<_EntityProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _legalNameEnCtrl;
  late final TextEditingController _brandNameArCtrl;
  late final TextEditingController _crNumberCtrl;
  late final TextEditingController _vatNumberCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _websiteCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _bankNameCtrl;
  late final TextEditingController _bankAccountNameCtrl;
  late final TextEditingController _ibanCtrl;
  late final TextEditingController _signatoryNameCtrl;
  late final TextEditingController _signatoryTitleCtrl;
  late final TextEditingController _footerNoteCtrl;

  String? _logoPath;
  String? _stampPath;
  String? _signaturePath;
  Uint8List? _logoPreview;
  Uint8List? _stampPreview;
  Uint8List? _signaturePreview;
  Uint8List? _newLogoBytes;
  String? _newLogoExt;
  Uint8List? _newStampBytes;
  String? _newStampExt;
  Uint8List? _newSignatureBytes;
  String? _newSignatureExt;

  bool _loadingPreviews = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final info = widget.info;
    _legalNameEnCtrl = TextEditingController(text: info.legalNameEn ?? '');
    _brandNameArCtrl = TextEditingController(text: info.brandNameAr ?? '');
    _crNumberCtrl = TextEditingController(text: info.crNumber ?? '');
    _vatNumberCtrl = TextEditingController(text: info.vatNumber ?? '');
    _emailCtrl = TextEditingController(text: info.email ?? '');
    _websiteCtrl = TextEditingController(text: info.website ?? '');
    _cityCtrl = TextEditingController(text: info.city ?? '');
    _addressCtrl = TextEditingController(text: info.address ?? '');
    _bankNameCtrl = TextEditingController(text: info.bankName ?? '');
    _bankAccountNameCtrl = TextEditingController(text: info.bankAccountName ?? '');
    _ibanCtrl = TextEditingController(text: info.iban ?? '');
    _signatoryNameCtrl = TextEditingController(text: info.signatoryName ?? '');
    _signatoryTitleCtrl = TextEditingController(text: info.signatoryTitle ?? '');
    _footerNoteCtrl = TextEditingController(text: info.footerNote ?? '');
    _logoPath = info.logoPath;
    _stampPath = info.stampPath;
    _signaturePath = info.signaturePath;
    _loadPreviews();
  }

  Future<void> _loadPreviews() async {
    final logo = await widget.repository.downloadEntityAsset(_logoPath);
    final stamp = await widget.repository.downloadEntityAsset(_stampPath);
    final signature = await widget.repository.downloadEntityAsset(_signaturePath);
    if (!mounted) return;
    setState(() {
      _logoPreview = logo;
      _stampPreview = stamp;
      _signaturePreview = signature;
      _loadingPreviews = false;
    });
  }

  @override
  void dispose() {
    _legalNameEnCtrl.dispose();
    _brandNameArCtrl.dispose();
    _crNumberCtrl.dispose();
    _vatNumberCtrl.dispose();
    _emailCtrl.dispose();
    _websiteCtrl.dispose();
    _cityCtrl.dispose();
    _addressCtrl.dispose();
    _bankNameCtrl.dispose();
    _bankAccountNameCtrl.dispose();
    _ibanCtrl.dispose();
    _signatoryNameCtrl.dispose();
    _signatoryTitleCtrl.dispose();
    _footerNoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required String kind}) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null) return;
    if (bytes.length > 2 * 1024 * 1024) {
      _showMessage('حجم الصورة يجب ألا يتجاوز 2 ميقابايت');
      return;
    }
    final ext = (file.extension ?? 'png').toLowerCase();
    setState(() {
      switch (kind) {
        case 'logo':
          _newLogoBytes = bytes;
          _newLogoExt = ext;
          _logoPreview = bytes;
          break;
        case 'stamp':
          _newStampBytes = bytes;
          _newStampExt = ext;
          _stampPreview = bytes;
          break;
        case 'signature':
          _newSignatureBytes = bytes;
          _newSignatureExt = ext;
          _signaturePreview = bytes;
          break;
      }
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      var logoPath = _logoPath;
      if (_newLogoBytes != null) {
        logoPath = await widget.repository.uploadEntityAsset(
          entityId: widget.entityId,
          kind: 'logo',
          bytes: _newLogoBytes!,
          fileExt: _newLogoExt ?? 'png',
        );
      }
      var stampPath = _stampPath;
      if (_newStampBytes != null) {
        stampPath = await widget.repository.uploadEntityAsset(
          entityId: widget.entityId,
          kind: 'stamp',
          bytes: _newStampBytes!,
          fileExt: _newStampExt ?? 'png',
        );
      }
      var signaturePath = _signaturePath;
      if (_newSignatureBytes != null) {
        signaturePath = await widget.repository.uploadEntityAsset(
          entityId: widget.entityId,
          kind: 'signature',
          bytes: _newSignatureBytes!,
          fileExt: _newSignatureExt ?? 'png',
        );
      }
      await widget.repository.updateEntityProfile(
        legalNameEn: _legalNameEnCtrl.text.trim(),
        brandNameAr: _brandNameArCtrl.text.trim(),
        crNumber: _crNumberCtrl.text.trim(),
        vatNumber: _vatNumberCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        website: _websiteCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        logoPath: logoPath,
        stampPath: stampPath,
        signaturePath: signaturePath,
        signatoryName: _signatoryNameCtrl.text.trim(),
        signatoryTitle: _signatoryTitleCtrl.text.trim(),
        footerNote: _footerNoteCtrl.text.trim(),
        bankName: _bankNameCtrl.text.trim(),
        bankAccountName: _bankAccountNameCtrl.text.trim(),
        iban: _ibanCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _logoPath = logoPath;
        _stampPath = stampPath;
        _signaturePath = signaturePath;
        _newLogoBytes = null;
        _newStampBytes = null;
        _newSignatureBytes = null;
      });
      _showMessage('تم حفظ بيانات المؤسسة');
      widget.onSaved();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'بيانات المؤسسة الكاملة',
      hint: 'تظهر هذه البيانات والشعار في تصدير التقارير وعند طباعة الفواتير والسندات',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                    const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error, fontSize: 13, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _AssetPicker(
                  label: 'شعار المؤسسة',
                  bytes: _logoPreview,
                  loading: _loadingPreviews,
                  onTap: _saving ? null : () => _pickImage(kind: 'logo'),
                ),
                const SizedBox(width: 14),
                _AssetPicker(
                  label: 'الختم',
                  bytes: _stampPreview,
                  loading: _loadingPreviews,
                  onTap: _saving ? null : () => _pickImage(kind: 'stamp'),
                ),
                const SizedBox(width: 14),
                _AssetPicker(
                  label: 'التوقيع',
                  bytes: _signaturePreview,
                  loading: _loadingPreviews,
                  onTap: _saving ? null : () => _pickImage(kind: 'signature'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'التوقيع يُوضع تلقائياً فوق الختم (الربع العلوي الأيمن من الدائرة) عند طباعة الفواتير والسندات.',
              style: TextStyle(fontSize: 11.5, color: AppColors.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 16),
            _twoCol(
              TextFormField(
                controller: _brandNameArCtrl,
                enabled: !_saving,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'الاسم التجاري', counterText: ''),
              ),
              TextFormField(
                controller: _legalNameEnCtrl,
                enabled: !_saving,
                maxLength: 160,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الاسم القانوني (إنجليزي)', counterText: ''),
              ),
            ),
            const SizedBox(height: 12),
            _twoCol(
              TextFormField(
                controller: _crNumberCtrl,
                enabled: !_saving,
                maxLength: 30,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'السجل التجاري', counterText: ''),
              ),
              TextFormField(
                controller: _vatNumberCtrl,
                enabled: !_saving,
                maxLength: 30,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الرقم الضريبي', counterText: ''),
              ),
            ),
            const SizedBox(height: 12),
            _twoCol(
              TextFormField(
                controller: _emailCtrl,
                enabled: !_saving,
                maxLength: 160,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.emailAddress,
                validator: (v) {
                  final value = (v ?? '').trim();
                  if (value.isEmpty) return null;
                  if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(value)) return 'صيغة البريد غير صحيحة';
                  return null;
                },
                decoration: const InputDecoration(labelText: 'البريد الإلكتروني', counterText: ''),
              ),
              TextFormField(
                controller: _websiteCtrl,
                enabled: !_saving,
                maxLength: 160,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الموقع الإلكتروني', counterText: ''),
              ),
            ),
            const SizedBox(height: 12),
            _twoCol(
              TextFormField(
                controller: _cityCtrl,
                enabled: !_saving,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'المدينة', counterText: ''),
              ),
              TextFormField(
                controller: _addressCtrl,
                enabled: !_saving,
                maxLength: 240,
                decoration: const InputDecoration(labelText: 'العنوان', counterText: ''),
              ),
            ),
            const SizedBox(height: 18),
            const Align(
              alignment: Alignment.centerRight,
              child: Text('بيانات البنك', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            ),
            const SizedBox(height: 10),
            _twoCol(
              TextFormField(
                controller: _bankNameCtrl,
                enabled: !_saving,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'اسم البنك', counterText: ''),
              ),
              TextFormField(
                controller: _bankAccountNameCtrl,
                enabled: !_saving,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'اسم صاحب الحساب', counterText: ''),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _ibanCtrl,
              enabled: !_saving,
              maxLength: 40,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الآيبان (IBAN)', counterText: ''),
            ),
            const SizedBox(height: 18),
            const Align(
              alignment: Alignment.centerRight,
              child: Text('التوقيع والتذييل', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            ),
            const SizedBox(height: 10),
            _twoCol(
              TextFormField(
                controller: _signatoryNameCtrl,
                enabled: !_saving,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'اسم المفوّض بالتوقيع', counterText: ''),
              ),
              TextFormField(
                controller: _signatoryTitleCtrl,
                enabled: !_saving,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'مسمّى المفوّض', counterText: ''),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _footerNoteCtrl,
              enabled: !_saving,
              maxLength: 160,
              decoration: const InputDecoration(labelText: 'ملاحظة التذييل (تظهر أسفل المستندات)', counterText: ''),
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save_rounded, size: 19),
                label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ بيانات المؤسسة'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _twoCol(Widget a, Widget b) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Column(children: [a, const SizedBox(height: 12), b]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: 12),
            Expanded(child: b),
          ],
        );
      },
    );
  }
}

class _AssetPicker extends StatelessWidget {
  const _AssetPicker({
    required this.label,
    required this.bytes,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final Uint8List? bytes;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: loading
                ? const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : bytes != null
                    ? Image.memory(bytes!, fit: BoxFit.contain)
                    : const Center(
                        child: Icon(Icons.add_photo_alternate_outlined,
                            color: AppColors.onSurfaceVariant, size: 26),
                      ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.onSurfaceVariant)),
      ],
    );
  }
}
