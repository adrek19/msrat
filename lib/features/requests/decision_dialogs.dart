import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data/manager_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

/// نوافذ القرارات المشتركة بين قسم الطلبات وصفحات التفاصيل:
/// كل نافذة تنفذ الإجراء عبر RPC آمنة وتعرض الخطأ العربي داخلها عند الفشل،
/// وتعيد رسالة نجاح عند الإتمام أو null عند الإلغاء.

Future<String?> showApproveSubscriptionDialog(
  BuildContext context,
  ManagerRepository repository, {
  required String subscriptionId,
  String? subscriberName,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ApproveSubscriptionDialog(
      repository: repository,
      subscriptionId: subscriptionId,
      subscriberName: subscriberName,
    ),
  );
}

Future<String?> showRejectSubscriptionDialog(
  BuildContext context,
  ManagerRepository repository, {
  required String subscriptionId,
  String? subscriberName,
}) {
  final who = (subscriberName ?? '').trim();
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: 'رفض طلب الاشتراك',
      description:
          'اكتب سبب رفض الطلب${who.isEmpty ? '' : ' «$who»'} — سيصل السبب للعميل في إشعار.',
      label: 'سبب الرفض',
      hint: 'مثال: الطلب خارج نطاق الخدمة في هذه المنطقة',
      confirmLabel: 'رفض الطلب',
      onSubmit: (reason) async {
        final res = await repository.rejectSubscription(subscriptionId, reason);
        return res['already'] == true
            ? 'هذا الطلب مرفوض مسبقاً.'
            : 'تم رفض طلب الاشتراك وإشعار العميل بالسبب.';
      },
    ),
  );
}

Future<String?> showApproveRegistrationRequestDialog(
  BuildContext context,
  ManagerRepository repository, {
  required String requestId,
  String? parentName,
  String? parentPhone,
  String? childName,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ApproveRegistrationRequestDialog(
      repository: repository,
      requestId: requestId,
      parentName: parentName,
      parentPhone: parentPhone,
      childName: childName,
    ),
  );
}

Future<String?> showRejectRegistrationRequestDialog(
  BuildContext context,
  ManagerRepository repository, {
  required String requestId,
  String? parentName,
}) {
  final who = (parentName ?? '').trim();
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: 'رفض طلب التسجيل',
      description:
          'اكتب سبب رفض طلب التسجيل${who.isEmpty ? '' : ' «$who»'} — لن يُنشأ أي حساب ولن يصل إشعار (لا حساب بعد لإرساله إليه).',
      label: 'سبب الرفض',
      hint: 'مثال: بيانات غير مكتملة أو خارج نطاق الخدمة',
      confirmLabel: 'رفض الطلب',
      onSubmit: (reason) async {
        await repository.rejectRegistrationRequest(requestId, reason);
        return 'تم رفض طلب التسجيل.';
      },
    ),
  );
}

Future<String?> showApproveReceiptDialog(
  BuildContext context,
  ManagerRepository repository, {
  required String invoiceId,
  required String invoiceNumber,
  required double amount,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ConfirmDialog(
      title: 'اعتماد الدفع',
      description:
          'تأكيد اعتماد دفع الفاتورة $invoiceNumber بمبلغ ${formatMoney(amount)}؟\n'
          'ستصبح الفاتورة «مدفوعة» ويُفعَّل اشتراك العميل تلقائياً.',
      confirmLabel: 'اعتماد وتفعيل الاشتراك',
      onSubmit: () async {
        final res = await repository.approveReceipt(invoiceId);
        return res['already'] == true
            ? 'هذه الفاتورة معتمدة ومدفوعة مسبقاً.'
            : 'تم اعتماد الدفع وتفعيل الاشتراك.';
      },
    ),
  );
}

Future<String?> showRejectReceiptDialog(
  BuildContext context,
  ManagerRepository repository, {
  required String invoiceId,
  required String invoiceNumber,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: 'رفض الإيصال',
      description:
          'اكتب سبب رفض إيصال الفاتورة $invoiceNumber — سيبقى الاشتراك بانتظار الدفع ويمكن للعميل رفع إيصال جديد.',
      label: 'سبب رفض الإيصال',
      hint: 'مثال: المبلغ المحوّل أقل من قيمة الفاتورة',
      confirmLabel: 'رفض الإيصال',
      onSubmit: (reason) async {
        final res = await repository.rejectReceipt(invoiceId, reason);
        return res['already'] == true
            ? 'تم رفض هذا الإيصال مسبقاً.'
            : 'تم رفض الإيصال وإشعار العميل بالسبب.';
      },
    ),
  );
}

Future<String?> showUpdateInvoiceDialog(
  BuildContext context,
  ManagerRepository repository, {
  required String invoiceId,
  required String invoiceNumber,
  required double currentAmount,
  String? currentDueDate,
  String? currentPeriodStart,
  String? currentPeriodEnd,
  int? periodDays,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _UpdateInvoiceDialog(
      repository: repository,
      invoiceId: invoiceId,
      invoiceNumber: invoiceNumber,
      currentAmount: currentAmount,
      currentDueDate: currentDueDate,
      currentPeriodStart: currentPeriodStart,
      currentPeriodEnd: currentPeriodEnd,
      periodDays: periodDays,
    ),
  );
}

Future<String?> showDeleteInvoiceDialog(
  BuildContext context,
  ManagerRepository repository, {
  required String invoiceId,
  required String invoiceNumber,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: 'حذف الفاتورة',
      description:
          'سيتم حذف الفاتورة $invoiceNumber وإعادة طلب الاشتراك إلى قائمة المراجعة من جديد. اكتب سبب الحذف:',
      label: 'سبب الحذف',
      hint: 'مثال: المبلغ غير صحيح ويحتاج إعادة تسعير',
      confirmLabel: 'حذف الفاتورة',
      onSubmit: (reason) async {
        await repository.deleteInvoice(invoiceId, reason);
        return 'تم حذف الفاتورة وإعادة الطلب إلى المراجعة.';
      },
    ),
  );
}

// ── التنفيذ الداخلي ────────────────────────────────────────────────────────────

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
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
              message,
              style: const TextStyle(color: AppColors.error, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _DialogActions extends StatelessWidget {
  const _DialogActions({
    required this.onCancel,
    required this.onConfirm,
    required this.confirmLabel,
    required this.submitting,
    this.destructive = false,
  });

  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final String confirmLabel;
  final bool submitting;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(
          onPressed: submitting ? null : onCancel,
          child: const Text('إلغاء'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: submitting ? null : onConfirm,
          style: destructive ? FilledButton.styleFrom(backgroundColor: AppColors.error) : null,
          child: submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                )
              : Text(confirmLabel),
        ),
      ],
    );
  }
}

class _ApproveSubscriptionDialog extends StatefulWidget {
  const _ApproveSubscriptionDialog({
    required this.repository,
    required this.subscriptionId,
    required this.subscriberName,
  });

  final ManagerRepository repository;
  final String subscriptionId;
  final String? subscriberName;

  @override
  State<_ApproveSubscriptionDialog> createState() => _ApproveSubscriptionDialogState();
}

class _ApproveSubscriptionDialogState extends State<_ApproveSubscriptionDialog> {
  final _amountCtrl = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final parsed = parseInvoiceAmount(_amountCtrl.text);
    if (parsed.error != null) {
      setState(() => _error = parsed.error);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await widget.repository.approveSubscription(
        widget.subscriptionId,
        parsed.value!,
      );
      if (!mounted) return;
      final number = '${res['invoice_number'] ?? ''}';
      final already = res['already'] == true;
      final msg = already
          ? 'تم قبول هذا الطلب مسبقاً — الفاتورة ${number.isEmpty ? 'مصدرة' : number}.'
          : 'تم قبول الطلب وإصدار الفاتورة${number.isEmpty ? '' : ' $number'} بمبلغ ${formatMoney(parsed.value!)}.';
      Navigator.of(context).pop(msg);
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
    final who = (widget.subscriberName ?? '').trim();
    return AlertDialog(
      title: const Text('قبول الطلب وإصدار فاتورة'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (who.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'الطلب: $who',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                ),
              const Text(
                'حدد مبلغ الفاتورة بالريال السعودي. بعد القبول يتحول الطلب إلى «مقبول بانتظار الدفع» ويصدر النظام فاتورة تلقائياً بانتظار دفع العميل.',
                style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 14),
              if (_error != null) _ErrorBox(_error!),
              TextField(
                controller: _amountCtrl,
                autofocus: true,
                enabled: !_submitting,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹.]')),
                ],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'مبلغ الفاتورة (ر.س)',
                  hintText: 'مثال: 300',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
              const SizedBox(height: 18),
              _DialogActions(
                onCancel: () => Navigator.of(context).pop(),
                onConfirm: _submit,
                confirmLabel: 'قبول وإصدار الفاتورة',
                submitting: _submitting,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApproveRegistrationRequestDialog extends StatefulWidget {
  const _ApproveRegistrationRequestDialog({
    required this.repository,
    required this.requestId,
    required this.parentName,
    required this.parentPhone,
    required this.childName,
  });

  final ManagerRepository repository;
  final String requestId;
  final String? parentName;
  final String? parentPhone;
  final String? childName;

  @override
  State<_ApproveRegistrationRequestDialog> createState() => _ApproveRegistrationRequestDialogState();
}

class _ApproveRegistrationRequestDialogState extends State<_ApproveRegistrationRequestDialog> {
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _useParentPhoneAsPassword() {
    final phone = (widget.parentPhone ?? '').trim();
    if (phone.isEmpty) return;
    setState(() {
      _passwordCtrl.text = phone;
      _confirmCtrl.text = phone;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final passwordError = validateClientPassword(_passwordCtrl.text);
    if (passwordError != null) {
      setState(() => _error = passwordError);
      return;
    }
    if (_confirmCtrl.text != _passwordCtrl.text) {
      setState(() => _error = 'كلمتا المرور غير متطابقتين');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.approveRegistrationRequest(widget.requestId, _passwordCtrl.text);
      if (!mounted) return;
      Navigator.of(context).pop(
        'تم إنشاء الحساب والاشتراك — شارك رقم الجوال وكلمة المرور مع ولي الأمر؛ سيظهر الاشتراك الآن ضمن طلبات الاشتراك للتسعير.',
      );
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
    final parent = (widget.parentName ?? '').trim();
    final child = (widget.childName ?? '').trim();
    return AlertDialog(
      title: const Text('قبول طلب التسجيل'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (parent.isNotEmpty || child.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    [if (parent.isNotEmpty) 'ولي الأمر: $parent', if (child.isNotEmpty) 'الابن: $child']
                        .join(' — '),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                ),
              const Text(
                'حدد كلمة مرور لحساب ولي الأمر الجديد. سيُنشأ الحساب فوراً، ويُضاف الابن، ويظهر طلب الاشتراك في قسم «طلبات الاشتراك» لتحديد السعر وإصدار الفاتورة.',
                style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 14),
              if (_error != null) _ErrorBox(_error!),
              if ((widget.parentPhone ?? '').trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OutlinedButton.icon(
                    onPressed: _submitting ? null : _useParentPhoneAsPassword,
                    icon: const Icon(Icons.phone_iphone_rounded, size: 18),
                    label: Text('اجعل رقم الجوال (${widget.parentPhone}) هو كلمة المرور'),
                  ),
                ),
              TextField(
                controller: _passwordCtrl,
                autofocus: true,
                enabled: !_submitting,
                obscureText: _obscure,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'كلمة المرور',
                  helperText: '8 أحرف على الأقل',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirmCtrl,
                enabled: !_submitting,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'تأكيد كلمة المرور',
                  prefixIcon: Icon(Icons.lock_reset_rounded),
                ),
              ),
              const SizedBox(height: 18),
              _DialogActions(
                onCancel: () => Navigator.of(context).pop(),
                onConfirm: _submit,
                confirmLabel: 'قبول وإنشاء الحساب',
                submitting: _submitting,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.description,
    required this.label,
    required this.confirmLabel,
    required this.onSubmit,
    this.hint,
  });

  final String title;
  final String description;
  final String label;
  final String? hint;
  final String confirmLabel;
  final Future<String> Function(String reason) onSubmit;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reasonCtrl = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final validation = validateRejectReason(_reasonCtrl.text, label: widget.label);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final msg = await widget.onSubmit(_reasonCtrl.text.trim());
      if (!mounted) return;
      Navigator.of(context).pop(msg);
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
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.description,
                style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 14),
              if (_error != null) _ErrorBox(_error!),
              TextField(
                controller: _reasonCtrl,
                autofocus: true,
                enabled: !_submitting,
                minLines: 3,
                maxLines: 4,
                maxLength: 300,
                decoration: InputDecoration(
                  labelText: widget.label,
                  hintText: widget.hint,
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              _DialogActions(
                onCancel: () => Navigator.of(context).pop(),
                onConfirm: _submit,
                confirmLabel: widget.confirmLabel,
                submitting: _submitting,
                destructive: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({
    required this.title,
    required this.description,
    required this.confirmLabel,
    required this.onSubmit,
  });

  final String title;
  final String description;
  final String confirmLabel;
  final Future<String> Function() onSubmit;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  String? _error;
  bool _submitting = false;

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final msg = await widget.onSubmit();
      if (!mounted) return;
      Navigator.of(context).pop(msg);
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
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) _ErrorBox(_error!),
              Text(
                widget.description,
                style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13.5, height: 1.6),
              ),
              const SizedBox(height: 18),
              _DialogActions(
                onCancel: () => Navigator.of(context).pop(),
                onConfirm: _submit,
                confirmLabel: widget.confirmLabel,
                submitting: _submitting,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpdateInvoiceDialog extends StatefulWidget {
  const _UpdateInvoiceDialog({
    required this.repository,
    required this.invoiceId,
    required this.invoiceNumber,
    required this.currentAmount,
    required this.currentDueDate,
    this.currentPeriodStart,
    this.currentPeriodEnd,
    this.periodDays,
  });

  final ManagerRepository repository;
  final String invoiceId;
  final String invoiceNumber;
  final double currentAmount;
  final String? currentDueDate;
  final String? currentPeriodStart;
  final String? currentPeriodEnd;
  final int? periodDays;

  @override
  State<_UpdateInvoiceDialog> createState() => _UpdateInvoiceDialogState();
}

class _UpdateInvoiceDialogState extends State<_UpdateInvoiceDialog> {
  late final TextEditingController _amountCtrl;
  late String _dueDate;
  String? _periodStart;
  String? _periodEnd;
  String? _error;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final amount = widget.currentAmount;
    _amountCtrl = TextEditingController(
      text: amount == amount.roundToDouble()
          ? amount.toStringAsFixed(0)
          : amount.toStringAsFixed(2),
    );
    final raw = widget.currentDueDate;
    if (raw != null && raw.length >= 10 && DateTime.tryParse(raw.substring(0, 10)) != null) {
      _dueDate = raw.substring(0, 10);
    } else {
      _dueDate = _addDays(riyadhToday(), 7);
    }
    _periodStart = _validDateOrNull(widget.currentPeriodStart);
    _periodEnd = _periodStart == null ? null : _addDays(_periodStart!, _periodDays);
  }

  int get _periodDays => widget.periodDays ?? 30;

  static String? _validDateOrNull(String? raw) {
    if (raw == null || raw.length < 10 || DateTime.tryParse(raw.substring(0, 10)) == null) {
      return null;
    }
    return raw.substring(0, 10);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  static String _addDays(String yyyyMmDd, int days) {
    final base = DateTime.tryParse(yyyyMmDd) ?? DateTime.now();
    final d = base.add(Duration(days: days));
    return '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';
  }

  Future<void> _pickDate() async {
    final today = DateTime.parse(riyadhToday());
    final initial = DateTime.tryParse(_dueDate) ?? today.add(const Duration(days: 7));
    final clamped = initial.isBefore(today)
        ? today
        : initial.isAfter(today.add(const Duration(days: 365)))
            ? today.add(const Duration(days: 365))
            : initial;
    final picked = await showDatePicker(
      context: context,
      initialDate: clamped,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      locale: const Locale('ar'),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _dueDate = '${picked.year}-${twoDigits(picked.month)}-${twoDigits(picked.day)}';
    });
  }

  /// يختار تاريخ بداية الفترة فقط، ويحسب تاريخ النهاية تلقائياً بإضافة مدة
  /// الاشتراك (مثلاً 30 يوماً للاشتراك الشهري) بدل اختيار تاريخين منفصلين.
  Future<void> _pickPeriodStart() async {
    final initial = DateTime.tryParse(_periodStart ?? '') ?? DateTime.parse(riyadhToday());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
      locale: const Locale('ar'),
    );
    if (!mounted || picked == null) return;
    final value = '${picked.year}-${twoDigits(picked.month)}-${twoDigits(picked.day)}';
    setState(() {
      _periodStart = value;
      _periodEnd = _addDays(value, _periodDays);
    });
  }

  Future<void> _submit() async {
    final parsed = parseInvoiceAmount(_amountCtrl.text);
    if (parsed.error != null) {
      setState(() => _error = parsed.error);
      return;
    }
    if (_dueDate.compareTo(riyadhToday()) < 0) {
      setState(() => _error = 'تاريخ الاستحقاق يجب ألا يكون في الماضي');
      return;
    }
    if (_periodStart != null && _periodEnd != null && _periodEnd!.compareTo(_periodStart!) < 0) {
      setState(() => _error = 'تاريخ نهاية فترة الاشتراك يجب ألا يسبق تاريخ بدايتها');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.updateInvoice(
        widget.invoiceId,
        parsed.value!,
        _dueDate,
        periodStart: _periodStart,
        periodEnd: _periodEnd,
      );
      if (!mounted) return;
      Navigator.of(context).pop('تم تحديث الفاتورة ${widget.invoiceNumber} بنجاح.');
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
    return AlertDialog(
      title: Text('تعديل الفاتورة ${widget.invoiceNumber}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'يمكن تعديل المبلغ وتاريخ الاستحقاق وفترة الاشتراك للفواتير غير المدفوعة التي لم يُرفع عليها إيصال بعد.',
                style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 14),
              if (_error != null) _ErrorBox(_error!),
              TextField(
                controller: _amountCtrl,
                enabled: !_submitting,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹.]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'المبلغ (ر.س)',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _submitting ? null : _pickDate,
                icon: const Icon(Icons.event_outlined, size: 19),
                label: Text('تاريخ الاستحقاق: ${formatDate(_dueDate)}'),
              ),
              const SizedBox(height: 18),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('فترة الاشتراك', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _submitting ? null : _pickPeriodStart,
                icon: const Icon(Icons.event_outlined, size: 19),
                label: Text(_periodStart != null ? 'البداية: ${formatDate(_periodStart!)}' : 'اختر تاريخ البداية'),
              ),
              if (_periodEnd != null) ...[
                const SizedBox(height: 6),
                Text(
                  'تُحسب نهاية الفترة تلقائياً ($_periodDays يوماً): ${formatDate(_periodEnd!)}',
                  style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
                ),
              ],
              const SizedBox(height: 18),
              _DialogActions(
                onCancel: () => Navigator.of(context).pop(),
                onConfirm: _submit,
                confirmLabel: 'حفظ التعديلات',
                submitting: _submitting,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
