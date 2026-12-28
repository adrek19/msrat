import 'package:flutter/material.dart';

import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';

/// نتيجة إنشاء مجموعة جديدة: المعرّف والاسم ورسالة النجاح.
class GroupDialogResult {
  const GroupDialogResult({
    required this.id,
    required this.groupName,
    required this.message,
  });

  final String id;
  final String groupName;
  final String message;
}

// ── الواجهات العامة ─────────────────────────────────────────────────────────

/// نافذة «إضافة مجموعة جديدة» أو «تعديل المجموعة» (عند تمرير [group]):
/// اسم المجموعة + النوع (طلاب/موظفون) + اختيار الأعضاء.
Future<GroupDialogResult?> showAddGroupDialog(
  BuildContext context,
  ManagerRepository repository, {
  PassengerGroup? group,
}) {
  return showDialog<GroupDialogResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AddGroupDialog(repository: repository, group: group),
  );
}

/// نافذة «عرض المجموعات»: جميع مجموعات الجهة مع أعضائها ومساراتها (ذهاب/عودة).
Future<void> showViewGroupsDialog(
  BuildContext context,
  ManagerRepository repository,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ViewGroupsDialog(repository: repository),
  );
}

/// نافذة اختيار مجموعة أو أكثر لجدولة رحلة لها (الخطوة الأولى من معالج إضافة الرحلة).
/// كل المجموعات المختارة يجب أن تكون من النوع نفسه (طلاب أو موظفون).
Future<List<PassengerGroup>?> showGroupPickerDialog(
  BuildContext context,
  ManagerRepository repository, {
  List<String> selectedGroupIds = const [],
}) {
  return showDialog<List<PassengerGroup>>(
    context: context,
    builder: (_) => _GroupPickerDialog(
      repository: repository,
      selectedGroupIds: selectedGroupIds,
    ),
  );
}

// ── نافذة إضافة مجموعة جديدة ────────────────────────────────────────────────

class _AddGroupDialog extends StatefulWidget {
  const _AddGroupDialog({required this.repository, this.group});

  final ManagerRepository repository;
  final PassengerGroup? group;

  @override
  State<_AddGroupDialog> createState() => _AddGroupDialogState();
}

class _AddGroupDialogState extends State<_AddGroupDialog> {
  late Future<TripOptions> _optionsFuture;
  final TextEditingController _nameCtrl = TextEditingController();
  String _type = 'students'; // students | employees
  final Set<String> _selectedSubs = {};
  final Set<String> _selectedWorkers = {};
  final Set<String> _inactiveMemberIds = {};
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.group != null;

  @override
  void initState() {
    super.initState();
    _optionsFuture = widget.repository.tripOptions();
    final group = widget.group;
    if (group != null) {
      _nameCtrl.text = group.groupName;
      _type = group.isStudents ? 'students' : 'employees';
      final memberIds = group.members.map((m) => m.id);
      if (group.isStudents) {
        _selectedSubs.addAll({...group.subscriptionIds, ...memberIds});
      } else {
        _selectedWorkers.addAll({...group.workerIds, ...memberIds});
      }
      for (final member in group.members) {
        if (!member.isActive) _inactiveMemberIds.add(member.id);
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  int get _selectedCount => _type == 'students' ? _selectedSubs.length : _selectedWorkers.length;

  bool get _canSubmit {
    final name = _nameCtrl.text.trim();
    return !_submitting && name.length >= 2 && name.length <= 100 && _selectedCount > 0;
  }

  void _reloadOptions() {
    setState(() {
      _error = null;
      _optionsFuture = widget.repository.tripOptions();
    });
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    final name = _nameCtrl.text.trim();
    final isStudents = _type == 'students';
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final groupId = widget.group?.id;
      final id = _isEdit
          ? await widget.repository.updatePassengerGroup(
              groupId: groupId!,
              groupName: name,
              subscriptionIds: isStudents ? _selectedSubs.toList() : const [],
              workerIds: isStudents ? const [] : _selectedWorkers.toList(),
            )
          : await widget.repository.createPassengerGroup(
              groupName: name,
              groupType: _type,
              subscriptionIds: isStudents ? _selectedSubs.toList() : const [],
              workerIds: isStudents ? const [] : _selectedWorkers.toList(),
            );
      if (!mounted) return;
      Navigator.of(context).pop(
        GroupDialogResult(
          id: id,
          groupName: name,
          message: _isEdit
              ? 'تم تعديل المجموعة «$name» بنجاح.'
              : 'تم إنشاء المجموعة «$name» (${statusLabel(kGroupTypeLabel, _type)}) بنجاح.',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = friendlyError(e);
      });
    }
  }

  /// الطلاب المتاحون للاختيار: الخيارات النشطة + أي أعضاء حاليين غير موجودين فيها
  /// (مثل الاشتراكات المنتهية) عند تعديل مجموعة قائمة.
  List<TripSubscriptionOption> _subsFor(TripOptions options) {
    final list = [...options.subscriptions];
    final group = widget.group;
    if (group != null && group.isStudents) {
      final known = list.map((e) => e.id).toSet();
      for (final member in group.members) {
        if (known.contains(member.id)) continue;
        list.add(
          TripSubscriptionOption(
            id: member.id,
            subscriberName: member.subscriberName,
            childName: member.name == '—' ? '' : member.name,
            schoolName: member.detail,
            neighborhoodName: '',
            tripType: member.tripType,
            pickupLat: 0,
            pickupLng: 0,
          ),
        );
      }
    }
    return list;
  }

  /// الموظفون المتاحون للاختيار مع أعضاء الموظفين الحاليين عند التعديل.
  List<TripWorkerOption> _workersFor(TripOptions options) {
    final list = [...options.workers];
    final group = widget.group;
    if (group != null && !group.isStudents) {
      final known = list.map((e) => e.id).toSet();
      for (final member in group.members) {
        if (known.contains(member.id)) continue;
        list.add(
          TripWorkerOption(
            id: member.id,
            workerName: member.name,
            phone: member.phone,
            groupName: '',
            subscriptionId: null,
          ),
        );
      }
    }
    return list;
  }

  void _toggleSelectAll(TripOptions options) {
    final isStudents = _type == 'students';
    setState(() {
      if (isStudents) {
        final subs = _subsFor(options);
        if (subs.isNotEmpty && subs.every((e) => _selectedSubs.contains(e.id))) {
          _selectedSubs.clear();
        } else {
          _selectedSubs
            ..clear()
            ..addAll(subs.map((e) => e.id));
        }
      } else {
        final workers = _workersFor(options);
        if (workers.isNotEmpty && workers.every((e) => _selectedWorkers.contains(e.id))) {
          _selectedWorkers.clear();
        } else {
          _selectedWorkers
            ..clear()
            ..addAll(workers.map((e) => e.id));
        }
      }
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.92;
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 600,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                child: _DialogHeader(
                  icon: _isEdit ? Icons.edit_rounded : Icons.group_add_rounded,
                  title: _isEdit ? 'تعديل المجموعة' : 'إضافة مجموعة جديدة',
                  subtitle: _isEdit
                      ? 'عدّل اسم المجموعة وأعضاءها — تظهر أعضاؤها الحاليون والأعضاء غير المضافين إلى مجموعة أخرى، وتبقى مساراتها ورحلاتها كما هي'
                      : 'أنشئ مجموعة طلاب أو موظفين من الأعضاء غير المضافين إلى أي مجموعة — ويمكن لكل مجموعة رحلة ذهاب ورحلة عودة كحد أقصى',
                  actions: [
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: FutureBuilder<TripOptions>(
                  future: _optionsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 56),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.cloud_off_rounded,
                              size: 44,
                              color: AppColors.onSurfaceVariant,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              friendlyError(snapshot.error!),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.onSurfaceVariant,
                                fontSize: 13.5,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: _reloadOptions,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('إعادة المحاولة'),
                            ),
                          ],
                        ),
                      );
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                      child: _formContent(snapshot.data!),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: _ResponsiveFooter(
                  hint: _isEdit
                      ? 'تُحفظ التغييرات على المجموعة فقط؛ الرحلات المجدولة سابقاً تبقى كما هي.'
                      : 'بعد إنشاء المجموعة يمكنك إضافة رحلة ذهاب ورحلة عودة لها من «إضافة رحلة».',
                  actions: [
                    TextButton(
                      onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                      child: const Text('إلغاء'),
                    ),
                    FilledButton.icon(
                      onPressed: _canSubmit ? _submit : null,
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                            )
                          : Icon(_isEdit ? Icons.save_rounded : Icons.group_add_rounded, size: 19),
                      label: Text(
                        _submitting
                            ? (_isEdit ? 'جارٍ حفظ التعديلات...' : 'جارٍ إنشاء المجموعة...')
                            : (_isEdit ? 'حفظ التعديلات' : 'إنشاء المجموعة'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _formContent(TripOptions options) {
    final isStudents = _type == 'students';
    final subs = _subsFor(options);
    final workers = _workersFor(options);
    final listCount = isStudents ? subs.length : workers.length;
    final selectedCount = _selectedCount;
    final allSelected = listCount > 0 &&
        (isStudents
            ? subs.every((e) => _selectedSubs.contains(e.id))
            : workers.every((e) => _selectedWorkers.contains(e.id)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel(
          title: 'اسم المجموعة',
          hint: 'اسم واضح يظهر في شاشة التشغيل ونافذة عرض المجموعات',
        ),
        TextField(
          controller: _nameCtrl,
          autofocus: true,
          onChanged: (_) => setState(() {
            _error = null;
          }),
          maxLength: 100,
          decoration: const InputDecoration(
            labelText: 'اسم المجموعة',
            hintText: 'مثال: مجموعة مدرسة النور — صباحي',
            prefixIcon: Icon(Icons.groups_rounded),
            counterText: '',
          ),
        ),
        const SizedBox(height: 14),
        _SectionLabel(
          title: 'نوع المجموعة',
          hint: _isEdit ? 'لا يمكن تغيير نوع المجموعة بعد إنشائها' : null,
        ),
        AbsorbPointer(
          absorbing: _isEdit,
          child: Opacity(
            opacity: _isEdit ? 0.85 : 1,
            child: Wrap(
              spacing: 8,
              children: [
                _ChoiceChipButton(
                  label: 'طلاب',
                  selected: _type == 'students',
                  onTap: () => setState(() {
                    _type = 'students';
                    _error = null;
                  }),
                ),
                _ChoiceChipButton(
                  label: 'موظفون',
                  selected: _type == 'employees',
                  onTap: () => setState(() {
                    _type = 'employees';
                    _error = null;
                  }),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _SectionLabel(
                title: isStudents ? 'مشتركو المجموعة' : 'موظفو المجموعة',
                hint: _isEdit
                    ? (isStudents
                        ? 'تظهر أعضاء هذه المجموعة والاشتراكات النشطة غير المضافة إلى مجموعة أخرى'
                        : 'يظهر أعضاء هذه المجموعة والموظفون غير المضافين إلى مجموعة أخرى')
                    : (isStudents
                        ? 'تظهر فقط الاشتراكات النشطة غير المضافة إلى أي مجموعة'
                        : 'يظهر فقط الموظفون غير المضافين إلى أي مجموعة'),
              ),
            ),
            if (listCount > 0)
              TextButton(
                onPressed: _submitting ? null : () => _toggleSelectAll(options),
                child: Text(allSelected ? 'إلغاء تحديد الكل' : 'تحديد الكل'),
              ),
          ],
        ),
        if (isStudents)
          subs.isEmpty
              ? const _InlineEmpty(
                  icon: Icons.people_outline_rounded,
                  title: 'لا توجد اشتراكات نشطة بلا مجموعة',
                  description:
                      'تظهر هنا فقط اشتراكات الطلاب النشطة التابعة لجهتك والذين ليسوا أعضاء في أي مجموعة. إذا لم يظهر أي طالب فجميع الطلاب النشطين مضافون بالفعل إلى مجموعات.',
                )
              : Column(
                  children: [
                    for (final sub in subs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _SubscriberTile(
                          subscription: sub,
                          selected: _selectedSubs.contains(sub.id),
                          inactive: _inactiveMemberIds.contains(sub.id),
                          onTap: _submitting
                              ? null
                              : () => setState(() {
                                    if (_selectedSubs.contains(sub.id)) {
                                      _selectedSubs.remove(sub.id);
                                    } else {
                                      _selectedSubs.add(sub.id);
                                    }
                                    _error = null;
                                  }),
                        ),
                      ),
                  ],
                )
        else
          workers.isEmpty
              ? const _InlineEmpty(
                  icon: Icons.badge_outlined,
                  title: 'لا يوجد موظفون بلا مجموعة',
                  description:
                      'يظهر هنا فقط موظفو جهتك الذين ليسوا أعضاء في أي مجموعة. لإضافة موظفين جدد استخدم تطبيق المؤسسة أو لوحة التحكم الأم.',
                )
              : Column(
                  children: [
                    for (final worker in workers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _GroupWorkerTile(
                          worker: worker,
                          selected: _selectedWorkers.contains(worker.id),
                          inactive: _inactiveMemberIds.contains(worker.id),
                          onTap: _submitting
                              ? null
                              : () => setState(() {
                                    if (_selectedWorkers.contains(worker.id)) {
                                      _selectedWorkers.remove(worker.id);
                                    } else {
                                      _selectedWorkers.add(worker.id);
                                    }
                                    _error = null;
                                  }),
                        ),
                      ),
                  ],
                ),
        const SizedBox(height: 4),
        _NoticeBox(
          text: selectedCount == 0
              ? 'لم يتم تحديد أي عضو بعد — اختر اسماً للمجموعة وعضواً واحداً على الأقل للمتابعة.'
              : _isEdit && _inactiveMemberIds.isNotEmpty
                  ? 'تم تحديد $selectedCount عضواً من أصل $listCount في القائمة (يشمل أعضاء حاليين غير نشطين يمكن الإبقاء عليهم أو إزالتهم).'
                  : 'تم تحديد $selectedCount عضواً من أصل $listCount متاحاً بلا مجموعة.',
          icon: selectedCount == 0 ? Icons.info_outline_rounded : Icons.check_circle_outline_rounded,
          tone: selectedCount == 0 ? StatusTone.info : StatusTone.success,
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBox(message: _error!),
        ],
      ],
    );
  }
}

// ── نافذة اختيار مجموعة قائمة ───────────────────────────────────────────────

class _GroupPickerDialog extends StatefulWidget {
  const _GroupPickerDialog({required this.repository, this.selectedGroupIds = const []});

  final ManagerRepository repository;
  final List<String> selectedGroupIds;

  @override
  State<_GroupPickerDialog> createState() => _GroupPickerDialogState();
}

class _GroupPickerDialogState extends State<_GroupPickerDialog> {
  late Future<List<PassengerGroup>> _future;
  bool _creating = false;
  late final Set<String> _selectedIds = {...widget.selectedGroupIds};

  @override
  void initState() {
    super.initState();
    _future = widget.repository.passengerGroups();
  }

  /// يُحدَّد نوع المجموعات من أول اختيار؛ لا يُسمح بخلطها بين طلاب وموظفين.
  String? _selectedType(List<PassengerGroup> groups) {
    for (final group in groups) {
      if (_selectedIds.contains(group.id)) return group.type;
    }
    return null;
  }

  void _toggle(PassengerGroup group) {
    setState(() {
      if (_selectedIds.contains(group.id)) {
        _selectedIds.remove(group.id);
      } else {
        _selectedIds.add(group.id);
      }
    });
  }

  Future<void> _confirm() async {
    final groups = await _future;
    if (!mounted) return;
    final picked = [
      for (final group in groups)
        if (_selectedIds.contains(group.id)) group,
    ];
    if (picked.isEmpty) return;
    Navigator.of(context).pop(picked);
  }

  void _reload() {
    setState(() {
      _future = widget.repository.passengerGroups();
    });
  }

  Future<void> _createNew() async {
    if (_creating) return;
    final result = await showAddGroupDialog(context, widget.repository);
    if (!mounted || result == null) return;
    setState(() {
      _creating = true;
      _future = widget.repository.passengerGroups();
    });
    try {
      final groups = await _future;
      if (!mounted) return;
      PassengerGroup? created;
      for (final group in groups) {
        if (group.id == result.id) {
          created = group;
          break;
        }
      }
      if (created != null) {
        // المجموعة الجديدة تُضاف إلى الاختيار الحالي بدلاً من إغلاق النافذة.
        setState(() {
          _selectedIds.add(created!.id);
          _creating = false;
        });
      } else {
        setState(() => _creating = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message)));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.92;
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 620,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                child: _DialogHeader(
                  icon: Icons.groups_rounded,
                  title: 'اختيار المجموعة',
                  subtitle: 'اختر مجموعة أو أكثر لتضمينها في المسار نفسه — كل مجموعة تقبل رحلة ذهاب ورحلة عودة كحد أقصى',
                  actions: [
                    IconButton(
                      tooltip: 'تحديث',
                      onPressed: _creating ? null : _reload,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: _creating ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: FutureBuilder<List<PassengerGroup>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LoadingView();
                    }
                    if (snapshot.hasError) {
                      return ErrorView(
                        message: 'تعذّر تحميل المجموعات — تحقق من الاتصال وحاول مجدداً',
                        onRetry: _reload,
                      );
                    }
                    final groups = snapshot.data ?? const <PassengerGroup>[];
                    if (groups.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const EmptyState(
                              title: 'لا توجد مجموعات بعد',
                              description:
                                  'أنشئ مجموعة طلاب أو موظفين أولاً، ثم اخترها من هنا لجدولة رحلة ذهاب أو عودة لها.',
                              icon: Icons.groups_outlined,
                            ),
                            FilledButton.icon(
                              onPressed: _creating ? null : _createNew,
                              icon: const Icon(Icons.group_add_rounded, size: 19),
                              label: const Text('إضافة مجموعة جديدة'),
                            ),
                          ],
                        ),
                      );
                    }
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      shrinkWrap: true,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: OutlinedButton.icon(
                            onPressed: _creating ? null : _createNew,
                            icon: const Icon(Icons.group_add_rounded, size: 19),
                            label: const Text('إضافة مجموعة جديدة'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final group in groups)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _GroupPickerTile(
                              group: group,
                              selected: _selectedIds.contains(group.id),
                              enabled: group.canAddAnyDirection &&
                                  !_creating &&
                                  (_selectedType(groups) == null ||
                                      _selectedType(groups) == group.type),
                              onTap: () => _toggle(group),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: _ResponsiveFooter(
                  hint: 'المختار: ${_selectedIds.length} مجموعة. المجموعة المكتملة (ذهاب وعودة) لا تقبل رحلة ثالثة، ورحلة العودة تستبعد الطلاب ذوي الاشتراك «ذهاب فقط».',
                  actions: [
                    TextButton(
                      onPressed: _creating ? null : () => Navigator.of(context).pop(),
                      child: const Text('إلغاء'),
                    ),
                    FilledButton(
                      onPressed: _creating || _selectedIds.isEmpty ? null : _confirm,
                      child: Text('تأكيد (${_selectedIds.length})'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupPickerTile extends StatelessWidget {
  const _GroupPickerTile({
    required this.group,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final PassengerGroup group;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reason = group.unavailableReason;
    final available = enabled && reason == null;
    final typeLabel = statusLabel(kGroupTypeLabel, group.type, fallback: group.type);

    return Opacity(
      opacity: available ? 1 : 0.6,
      child: Material(
        color: selected ? AppColors.primarySoft : AppColors.background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: available ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.outlineVariant,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: group.isStudents ? AppColors.primarySoft : AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    group.isStudents ? Icons.school_rounded : Icons.badge_rounded,
                    color: group.isStudents ? AppColors.primary : AppColors.accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            group.groupName,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                          _SmallPill(text: typeLabel, color: AppColors.primary, background: AppColors.primarySoft),
                          _DirectionPill(direction: 'go', active: group.hasGoRoute),
                          _DirectionPill(direction: 'return', active: group.hasReturnRoute),
                        ],
                      ),
                      const SizedBox(height: 5),
                      _MetaLine(
                        icon: Icons.people_alt_outlined,
                        text: [
                          '${group.activeMembersCount} عضواً نشطاً',
                          if (group.excludedOnReturnCount > 0) '${group.excludedOnReturnCount} «ذهاب فقط»',
                          if (group.activeMembersCount < group.members.length)
                            'الإجمالي: ${group.members.length}',
                        ].join(' • '),
                      ),
                      if (group.routes.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        _MetaLine(
                          icon: Icons.route_rounded,
                          text: group.routes
                              .map((r) => '${statusLabel(kTripDirectionLabel, r.direction, fallback: r.direction)} — ${r.name}')
                              .join(' • '),
                        ),
                      ],
                      if (reason != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          reason,
                          style: const TextStyle(
                            color: AppColors.warning,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : (available ? Icons.chevron_left_rounded : Icons.block_rounded),
                    size: 22,
                    color: selected
                        ? AppColors.primary
                        : (available ? AppColors.onSurfaceVariant : AppColors.outline),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── نافذة عرض المجموعات ─────────────────────────────────────────────────────

class _ViewGroupsDialog extends StatefulWidget {
  const _ViewGroupsDialog({required this.repository});

  final ManagerRepository repository;

  @override
  State<_ViewGroupsDialog> createState() => _ViewGroupsDialogState();
}

class _ViewGroupsDialogState extends State<_ViewGroupsDialog> {
  late Future<List<PassengerGroup>> _future;
  final Set<String> _expanded = {};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.passengerGroups();
  }

  void _reload() {
    setState(() {
      _error = null;
      _future = widget.repository.passengerGroups();
    });
  }

  Future<void> _addGroup() async {
    final result = await showAddGroupDialog(context, widget.repository);
    if (!mounted || result == null) return;
    setState(() {
      _error = null;
      _expanded.add(result.id);
      _future = widget.repository.passengerGroups();
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message)));
  }

  Future<void> _editGroup(PassengerGroup group) async {
    if (_busy) return;
    final result = await showAddGroupDialog(context, widget.repository, group: group);
    if (!mounted || result == null) return;
    setState(() {
      _error = null;
      _expanded.add(result.id);
      _future = widget.repository.passengerGroups();
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message)));
  }

  Future<void> _deleteGroup(PassengerGroup group) async {
    if (_busy) return;
    final routesCount = group.routes.length;
    final tripsCount = group.routes.fold<int>(0, (sum, r) => sum + r.tripsCount);
    final details = routesCount == 0 && tripsCount == 0
        ? 'سيتم حذف المجموعة نهائياً.'
        : 'سيتم حذف المجموعة مع مساراتها ($routesCount) ورحلاتها المجدولة القادمة ($tripsCount رحلة) ومحطاتها وبيانات المشتركين المرتبطة بها.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المجموعة'),
        content: Text(
          'هل تريد حذف مجموعة «${group.groupName}»؟\n'
          '$details\n'
          'لن تتمكن من حذف المجموعة إذا كانت تحتوي رحلات بدأت أو اكتملت أو مرتبطة بشكاوى أو طلبات عرض مسار. لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.repository.deletePassengerGroup(group.id);
      if (!mounted) return;
      final deletedRoutes = (res['deleted_routes'] as num?)?.toInt() ?? routesCount;
      final deletedTrips = (res['deleted_trips'] as num?)?.toInt() ?? tripsCount;
      final message = (deletedRoutes > 0 || deletedTrips > 0)
          ? 'تم حذف المجموعة «${group.groupName}» مع $deletedRoutes مسار و$deletedTrips رحلة مجدولة.'
          : 'تم حذف المجموعة «${group.groupName}» بنجاح.';
      setState(() {
        _busy = false;
        _expanded.remove(group.id);
        _future = widget.repository.passengerGroups();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(e);
      });
    }
  }

  void _toggle(String id) {
    setState(() {
      if (!_expanded.add(id)) _expanded.remove(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.92;
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 760,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                child: _DialogHeader(
                  icon: Icons.groups_rounded,
                  title: 'عرض المجموعات',
                  subtitle:
                      'مجموعات جهتك وأعضاؤها ومساراتها — اضغط على المجموعة لعرض التفاصيل، أو عدّلها واحذفها من بطاقتها',
                  actions: [
                    IconButton(
                      tooltip: 'تحديث',
                      onPressed: _busy ? null : _reload,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: FutureBuilder<List<PassengerGroup>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LoadingView();
                    }
                    if (snapshot.hasError) {
                      return ErrorView(
                        message: 'تعذّر تحميل المجموعات — تحقق من الاتصال وحاول مجدداً',
                        onRetry: _reload,
                      );
                    }
                    final groups = snapshot.data ?? const <PassengerGroup>[];
                    if (groups.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const EmptyState(
                              title: 'لا توجد مجموعات بعد',
                              description:
                                  'أنشئ مجموعة طلاب أو موظفين أولاً، ثم أضف لها رحلة ذهاب ورحلة عودة كحد أقصى.',
                              icon: Icons.groups_outlined,
                            ),
                            FilledButton.icon(
                              onPressed: _busy ? null : _addGroup,
                              icon: const Icon(Icons.group_add_rounded, size: 19),
                              label: const Text('إضافة مجموعة جديدة'),
                            ),
                          ],
                        ),
                      );
                    }
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      shrinkWrap: true,
                      children: [
                        for (final group in groups)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _GroupCard(
                              group: group,
                              expanded: _expanded.contains(group.id),
                              busy: _busy,
                              onToggle: () => _toggle(group.id),
                              onEdit: () => _editGroup(group),
                              onDelete: () => _deleteGroup(group),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: _ErrorBox(message: _error!),
                ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: _ResponsiveFooter(
                  hint: 'كل مجموعة تقبل رحلتين كحد أقصى: رحلة ذهاب ورحلة عودة. رحلة العودة تستبعد الطلاب ذوي الاشتراك «ذهاب فقط» دون حذفهم من المجموعة.',
                  actions: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _addGroup,
                      icon: const Icon(Icons.group_add_rounded, size: 18),
                      label: const Text('إضافة مجموعة جديدة'),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      child: const Text('إغلاق'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.expanded,
    required this.busy,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final PassengerGroup group;
  final bool expanded;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final typeLabel = statusLabel(kGroupTypeLabel, group.type, fallback: group.type);
    final active = group.activeMembersCount;
    final total = group.members.length;
    final routes = group.routes;
    final routeNames = routes.isEmpty
        ? 'لا توجد مسارات بعد'
        : routes
            .map((r) => '${statusLabel(kTripDirectionLabel, r.direction, fallback: r.direction)} — ${r.name}')
            .join(' • ');

    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: group.isStudents ? AppColors.primarySoft : AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      group.isStudents ? Icons.school_rounded : Icons.badge_rounded,
                      color: group.isStudents ? AppColors.primary : AppColors.accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              group.groupName,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                            _SmallPill(
                              text: typeLabel,
                              color: group.isStudents ? AppColors.primary : AppColors.accent,
                              background: group.isStudents ? AppColors.primarySoft : AppColors.accentSoft,
                            ),
                            _DirectionPill(direction: 'go', active: group.hasGoRoute),
                            _DirectionPill(direction: 'return', active: group.hasReturnRoute),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _MetaLine(
                          icon: Icons.people_alt_outlined,
                          text: [
                            'الأعضاء النشطون: $active من $total',
                            if (group.excludedOnReturnCount > 0)
                              '«ذهاب فقط»: ${group.excludedOnReturnCount} (يُستبعدون من العودة)',
                          ].join(' • '),
                        ),
                        const SizedBox(height: 3),
                        _MetaLine(icon: Icons.route_rounded, text: 'المسارات: $routeNames'),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton.icon(
                              onPressed: busy ? null : onEdit,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(Icons.edit_rounded, size: 16),
                              label: const Text('تعديل المجموعة'),
                            ),
                            TextButton.icon(
                              onPressed: busy ? null : onDelete,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.error,
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(Icons.delete_outline_rounded, size: 16),
                              label: const Text('حذف المجموعة'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: AppColors.onSurfaceVariant,
                      ),
                      Text(
                        expanded ? 'إخفاء' : 'عرض التفاصيل',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionLabel(
                    title: 'المسارات (${routes.length} من 2 كحد أقصى)',
                    hint: 'رحلة ذهاب واحدة ورحلة عودة واحدة لكل مجموعة',
                  ),
                  if (routes.isEmpty)
                    const _ExpandedEmpty(text: 'لم تُضف رحلات لهذه المجموعة بعد — أضف رحلة ذهاب أو عودة من زر «إضافة رحلة».')
                  else
                    for (final route in routes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _RouteRow(route: route),
                      ),
                  const SizedBox(height: 8),
                  _SectionLabel(
                    title: 'الأعضاء ($active نشط من $total)',
                    hint: group.type == 'students'
                        ? 'الطلاب المشتركون في المجموعة وحالة اشتراكهم'
                        : 'الموظفون الأعضاء في المجموعة',
                  ),
                  if (group.members.isEmpty)
                    const _ExpandedEmpty(text: 'لا يوجد أعضاء في هذه المجموعة.')
                  else
                    for (final member in group.members)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _MemberRow(member: member, isStudents: group.isStudents),
                      ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({required this.route});

  final PassengerGroupRoute route;

  @override
  Widget build(BuildContext context) {
    final dirLabel = statusLabel(kTripDirectionLabel, route.direction, fallback: route.direction);
    final isGo = route.direction == 'go';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isGo ? AppColors.primarySoft : AppColors.accentSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isGo ? Icons.wb_sunny_outlined : Icons.nightlight_round,
              size: 18,
              color: isGo ? AppColors.primary : AppColors.accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '$dirLabel — ${route.name}',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    if (!route.isActive)
                      const _SmallPill(text: 'غير نشط', color: AppColors.warning, background: AppColors.warningSoft),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    'المحطات: ${route.stopsCount}',
                    'الرحلات المجدولة: ${route.tripsCount}',
                    if (route.destination.isNotEmpty) 'الوجهة: ${route.destination}',
                  ].join(' • '),
                  style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.isStudents});

  final PassengerGroupMember member;
  final bool isStudents;

  @override
  Widget build(BuildContext context) {
    final name = member.displayName;
    final initial = name.isEmpty ? '؟' : name[0];
    final tripType = member.tripType.isEmpty
        ? ''
        : statusLabel(kTripTypeLabel, member.tripType, fallback: member.tripType);
    final statusText = member.isActive
        ? 'نشط'
        : (member.status == 'expired'
            ? 'منتهي'
            : statusLabel(kSubscriptionStatusLabel, member.status, fallback: member.status.isEmpty ? 'غير نشط' : member.status));

    return Opacity(
      opacity: member.isActive ? 1 : 0.65,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: isStudents ? AppColors.primarySoft : AppColors.accentSoft,
              child: Text(
                initial,
                style: TextStyle(
                  color: isStudents ? AppColors.primary : AppColors.accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        name.isEmpty ? '—' : name,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      _SmallPill(
                        text: statusText,
                        color: member.isActive ? AppColors.success : AppColors.onSurfaceVariant,
                        background: member.isActive ? AppColors.successSoft : AppColors.neutralSoft,
                      ),
                      if (member.isGoOnly)
                        const _SmallPill(
                          text: 'يُستبعد من رحلة العودة',
                          color: AppColors.warning,
                          background: AppColors.warningSoft,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 10,
                    runSpacing: 3,
                    children: [
                      if (isStudents && member.guardianDisplayName.isNotEmpty)
                        _Meta(icon: Icons.person_outline_rounded, text: 'ولي الأمر: ${member.guardianDisplayName}'),
                      if (!isStudents && member.phone.trim().isNotEmpty)
                        _Meta(icon: Icons.phone_outlined, text: member.phone.trim()),
                      if (tripType.isNotEmpty) _Meta(icon: Icons.route_outlined, text: tripType),
                      if (member.detail.trim().isNotEmpty)
                        _Meta(
                          icon: isStudents ? Icons.school_outlined : Icons.place_outlined,
                          text: member.detail.trim(),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── عناصر مشتركة داخل النوافذ ───────────────────────────────────────────────

/// تذييل متجاوب للنوافذ: يبقى النص والأزرار في صف واحد على الشاشات الواسعة،
/// وينتقلان إلى عمود (نص ثم أزرار) على الشاشات الضيقة.
class _ResponsiveFooter extends StatelessWidget {
  const _ResponsiveFooter({required this.hint, required this.actions});

  final String hint;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final hintText = Text(
      hint,
      style: const TextStyle(fontSize: 11.5, color: AppColors.onSurfaceVariant, height: 1.4),
    );
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 540) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              hintText,
              const SizedBox(height: 10),
              buttons,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: hintText),
            const SizedBox(width: 10),
            buttons,
          ],
        );
      },
    );
  }
}

class _DialogHeader extends StatelessWidget {
  const _DialogHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: AppColors.primary, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5, height: 1.4),
              ),
            ],
          ),
        ),
        ...actions,
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                hint!,
                style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant, height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChoiceChipButton extends StatelessWidget {
  const _ChoiceChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.primary,
      showCheckmark: false,
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.onSurface,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
    );
  }
}

class _SmallPill extends StatelessWidget {
  const _SmallPill({required this.text, required this.color, required this.background});

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _DirectionPill extends StatelessWidget {
  const _DirectionPill({required this.direction, required this.active});

  final String direction;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final label = statusLabel(kTripDirectionLabel, direction, fallback: direction);
    if (active) {
      return _SmallPill(
        text: '$label ✓',
        color: direction == 'go' ? AppColors.primary : AppColors.accent,
        background: direction == 'go' ? AppColors.primarySoft : AppColors.accentSoft,
      );
    }
    return _SmallPill(
      text: '$label —',
      color: AppColors.onSurfaceVariant,
      background: AppColors.neutralSoft,
    );
  }
}

class _SubscriberTile extends StatelessWidget {
  const _SubscriberTile({
    required this.subscription,
    required this.selected,
    required this.onTap,
    this.inactive = false,
  });

  final TripSubscriptionOption subscription;
  final bool selected;
  final VoidCallback? onTap;
  final bool inactive;

  @override
  Widget build(BuildContext context) {
    final name = subscription.displayName.trim();
    final tripType = statusLabel(kTripTypeLabel, subscription.tripType, fallback: subscription.tripType);
    return _SelectableTile(
      selected: selected,
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: AppColors.primarySoft,
            child: Text(
              name.isEmpty ? '؟' : name[0],
              style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? '—' : name,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  children: [
                    if (subscription.subscriberName.trim().isNotEmpty &&
                        subscription.subscriberName.trim() != name)
                      _Meta(
                        icon: Icons.person_outline_rounded,
                        text: 'ولي الأمر: ${subscription.subscriberName.trim()}',
                      ),
                    if (subscription.schoolName.isNotEmpty)
                      _Meta(icon: Icons.school_outlined, text: subscription.schoolName),
                    if (subscription.neighborhoodName.isNotEmpty)
                      _Meta(icon: Icons.place_outlined, text: subscription.neighborhoodName),
                    if (tripType.isNotEmpty)
                      _Meta(icon: Icons.route_outlined, text: tripType),
                    if (inactive)
                      const _SmallPill(
                        text: 'الاشتراك غير نشط — يمكن الإبقاء عليه أو إزالته',
                        color: AppColors.warning,
                        background: AppColors.warningSoft,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupWorkerTile extends StatelessWidget {
  const _GroupWorkerTile({
    required this.worker,
    required this.selected,
    required this.onTap,
    this.inactive = false,
  });

  final TripWorkerOption worker;
  final bool selected;
  final VoidCallback? onTap;
  final bool inactive;

  @override
  Widget build(BuildContext context) {
    final name = worker.workerName.trim();
    final initial = name.isEmpty ? '؟' : name[0];
    return _SelectableTile(
      selected: selected,
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: AppColors.accentSoft,
            child: Text(
              initial,
              style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  worker.workerName,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  children: [
                    if (worker.phone.isNotEmpty)
                      _Meta(icon: Icons.phone_outlined, text: worker.phone),
                    if (worker.groupName.isNotEmpty)
                      _Meta(icon: Icons.groups_outlined, text: worker.groupName),
                    if (inactive)
                      const _SmallPill(
                        text: 'الحساب غير نشط — يمكن الإبقاء عليه أو إزالته',
                        color: AppColors.warning,
                        background: AppColors.warningSoft,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectableTile extends StatelessWidget {
  const _SelectableTile({
    required this.selected,
    required this.child,
    this.onTap,
  });

  final bool selected;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.6 : 1,
      child: Material(
        color: selected ? AppColors.primarySoft : AppColors.background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.outlineVariant,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(child: child),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  size: 21,
                  color: selected ? AppColors.primary : AppColors.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.onSurfaceVariant),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 14, color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12, height: 1.4),
          ),
        ),
      ],
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.icon, required this.title, required this.description});

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(icon, size: 34, color: AppColors.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.onSurfaceVariant, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _ExpandedEmpty extends StatelessWidget {
  const _ExpandedEmpty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, color: AppColors.onSurfaceVariant, height: 1.4),
      ),
    );
  }
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.tone = StatusTone.info,
  });

  final String text;
  final IconData icon;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    late final Color fg;
    late final Color bg;
    switch (tone) {
      case StatusTone.success:
        fg = AppColors.success;
        bg = AppColors.successSoft;
      case StatusTone.warning:
        fg = AppColors.warning;
        bg = AppColors.warningSoft;
      case StatusTone.error:
        fg = AppColors.error;
        bg = AppColors.errorSoft;
      case StatusTone.neutral:
        fg = AppColors.neutral;
        bg = AppColors.neutralSoft;
      case StatusTone.info:
        fg = AppColors.primary;
        bg = AppColors.primarySoft;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: fg, fontSize: 12.5, height: 1.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: AppColors.errorSoft, borderRadius: BorderRadius.circular(12)),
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
