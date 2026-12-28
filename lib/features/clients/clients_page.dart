import 'package:flutter/material.dart';

import '../../core/auth/manager_auth_controller.dart';
import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../requests/subscription_detail_page.dart';
import 'add_client_page.dart';

/// قائمة عملاء الجهة (أولياء الأمور والمؤسسات) مع بحث وترقيم وإضافة حسابات جديدة.
class ClientsPage extends StatefulWidget {
  const ClientsPage({
    super.key,
    required this.context_,
    required this.repository,
    required this.auth,
  });

  final ManagerContext context_;
  final ManagerRepository repository;
  final ManagerAuthController auth;

  @override
  State<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends State<ClientsPage> {
  final _searchCtrl = TextEditingController();
  String _q = '';
  String? _accountType; // null = الكل
  int _page = 1;
  late Future<ClientPage> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _load() {
    _future = widget.repository.listClients(
      widget.context_.entityId,
      page: _page,
      q: _q,
      accountType: _accountType,
    );
  }

  void _selectAccountType(String? type) {
    if (_accountType == type) return;
    setState(() {
      _accountType = type;
      _page = 1;
      _load();
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addClient(String accountType) async {
    final created = await Navigator.of(context).push<CreatedClient>(
      MaterialPageRoute<CreatedClient>(
        builder: (_) => AddClientPage(
          repository: widget.repository,
          accountType: accountType,
        ),
      ),
    );
    if (!mounted || created == null) return;
    final typeLabel = statusLabel(kAccountTypeLabel, created.accountType, fallback: created.accountType);
    _showMessage(
      'تمت إضافة «${created.fullName}» كـ$typeLabel. بيانات الدخول: ${created.phone} / كلمة المرور التي حددتها.',
    );
    _searchCtrl.clear();
    setState(() {
      _q = '';
      _accountType = accountType;
      _page = 1;
      _load();
    });
  }

  void _applySearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      _q = _searchCtrl.text.trim();
      _page = 1;
      _load();
    });
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() {
      _q = '';
      _page = 1;
      _load();
    });
  }

  void _goToPage(int page) {
    setState(() {
      _page = page;
      _load();
    });
  }

  void _retry() {
    setState(_load);
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {
      // يظهر الخطأ في AsyncView.
    }
  }

  Future<void> _openClient(ClientRow client) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClientDetailPage(
          clientId: client.id,
          context_: widget.context_,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted) _retry();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeading(
                    title: 'العملاء',
                    subtitle: 'أولياء أمور ومؤسسات جهة ${widget.context_.entityName}',
                    actions: [
                      PopupMenuButton<String>(
                        tooltip: 'إضافة حساب عميل',
                        onSelected: _addClient,
                        itemBuilder: (context) => const [
                          PopupMenuItem<String>(
                            value: 'parent',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.family_restroom_rounded),
                              title: Text('إضافة ولي أمر'),
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'institution',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.apartment_rounded),
                              title: Text('إضافة مؤسسة'),
                            ),
                          ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.person_add_alt_1_rounded, color: Colors.white, size: 19),
                              SizedBox(width: 6),
                              Text(
                                'إضافة',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(width: 2),
                              Icon(Icons.arrow_drop_down_rounded, color: Colors.white, size: 20),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _applySearch(),
                          decoration: InputDecoration(
                            hintText: 'ابحث بالاسم أو رقم الجوال...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchCtrl.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'مسح البحث',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: _clearSearch,
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: _applySearch,
                        icon: const Icon(Icons.search_rounded, size: 18),
                        label: const Text('بحث'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final option in const <({String? value, String label})>[
                          (value: null, label: 'الكل'),
                          (value: 'parent', label: 'أولياء الأمور'),
                          (value: 'institution', label: 'المؤسسات'),
                        ]) ...[
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ChoiceChip(
                              label: Text(option.label),
                              selected: _accountType == option.value,
                              onSelected: (_) => _selectAccountType(option.value),
                              selectedColor: AppColors.primary,
                              labelStyle: TextStyle(
                                color: _accountType == option.value ? Colors.white : AppColors.onSurface,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                              showCheckmark: false,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: AsyncView<ClientPage>(
            future: _future,
            onRetry: _retry,
            builder: (context, page) {
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1180),
                        child: page.rows.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.only(top: 30),
                                child: EmptyState(
                                  title: _q.isEmpty ? 'لا يوجد عملاء بعد' : 'لا توجد نتائج مطابقة',
                                  description: _q.isEmpty
                                      ? 'أولياء الأمور والمؤسسات التابعون لجهتك يظهرون هنا — يمكنك إضافتهم من زر «إضافة» أعلاه.'
                                      : 'جرّب البحث باسم آخر أو جزء من رقم الجوال.',
                                  icon: Icons.people_outline_rounded,
                                ),
                              )
                            : Column(
                                children: [
                                  for (final row in page.rows) ...[
                                    _ClientCard(
                                      client: row,
                                      onTap: () => _openClient(row),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  const SizedBox(height: 6),
                                  _Pager(
                                    page: page.page,
                                    totalPages: page.totalPages,
                                    total: page.total,
                                    onPrev: page.page > 1 ? () => _goToPage(page.page - 1) : null,
                                    onNext: page.page < page.totalPages
                                        ? () => _goToPage(page.page + 1)
                                        : null,
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client, required this.onTap});

  final ClientRow client;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final initial = client.fullName.trim().isEmpty ? '؟' : client.fullName.trim()[0];
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: client.isInstitution ? AppColors.accentSoft : AppColors.primarySoft,
                child: client.isInstitution
                    ? const Icon(Icons.apartment_rounded, color: AppColors.accent, size: 22)
                    : Text(
                        initial,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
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
                          client.fullName,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        StatusChip(
                          label: statusLabel(kAccountTypeLabel, client.accountType, fallback: 'عميل'),
                          tone: client.isInstitution ? StatusTone.info : StatusTone.neutral,
                        ),
                        StatusChip(
                          label: client.isActive ? 'نشط' : 'موقوف',
                          tone: client.isActive ? StatusTone.success : StatusTone.error,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      client.phone.isEmpty ? '—' : client.phone,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        if (client.isInstitution)
                          _MiniStat(
                            icon: Icons.badge_outlined,
                            text: 'العمال: ${client.workersCount}',
                          )
                        else
                          _MiniStat(
                            icon: Icons.child_care_rounded,
                            text: 'الأبناء: ${client.childrenCount}',
                          ),
                        _MiniStat(
                          icon: Icons.verified_rounded,
                          text: 'اشتراكات نشطة: ${client.activeSubscriptions}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_left_rounded, color: AppColors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
        ),
      ],
    );
  }
}

class _Pager extends StatelessWidget {
  const _Pager({
    required this.page,
    required this.totalPages,
    required this.total,
    this.onPrev,
    this.onNext,
  });

  final int page;
  final int totalPages;
  final int total;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'صفحة $page من $totalPages • الإجمالي: $total',
          style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13),
        ),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: onPrev,
              icon: const Icon(Icons.chevron_right_rounded, size: 20),
              label: const Text('السابق'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: onNext,
              icon: const Icon(Icons.chevron_left_rounded, size: 20),
              label: const Text('التالي'),
            ),
          ],
        ),
      ],
    );
  }
}

/// ملف العميل: بياناته + أبناؤه أو عماله + اشتراكاته (مع فتح تفاصيل أي اشتراك).
class ClientDetailPage extends StatefulWidget {
  const ClientDetailPage({
    super.key,
    required this.clientId,
    required this.context_,
    required this.repository,
  });

  final String clientId;
  final ManagerContext context_;
  final ManagerRepository repository;

  @override
  State<ClientDetailPage> createState() => _ClientDetailPageState();
}

class _ClientDetailPageState extends State<ClientDetailPage> {
  late Future<ClientDetail?> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.getClient(widget.context_.entityId, widget.clientId);
  }

  void _retry() {
    setState(_load);
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {
      // يظهر في AsyncView.
    }
  }

  Future<void> _openSubscription(SubscriptionRow row) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SubscriptionDetailPage(
          subscriptionId: row.id,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted) _retry();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ملف العميل')),
      body: AsyncView<ClientDetail?>(
        future: _future,
        onRetry: _retry,
        builder: (context, detail) {
          if (detail == null) {
            return const EmptyState(
              title: 'العميل غير موجود',
              description: 'هذا الحساب غير موجود أو لا يتبع جهتك.',
              icon: Icons.person_off_outlined,
            );
          }
          final client = detail.client;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(18),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 26,
                                    backgroundColor: AppColors.primarySoft,
                                    child: Text(
                                      client.fullName.trim().isEmpty ? '؟' : client.fullName.trim()[0],
                                      style: const TextStyle(
                                        color: AppColors.primary,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          client.fullName,
                                          style: const TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            StatusChip(
                                              label: statusLabel(
                                                kAccountTypeLabel,
                                                client.accountType,
                                                fallback: 'عميل',
                                              ),
                                              tone: client.isInstitution
                                                  ? StatusTone.info
                                                  : StatusTone.neutral,
                                            ),
                                            StatusChip(
                                              label: client.isActive ? 'نشط' : 'موقوف',
                                              tone: client.isActive
                                                  ? StatusTone.success
                                                  : StatusTone.error,
                                            ),
                                            StatusChip(
                                              label: client.isInstitution
                                                  ? 'العمال: ${detail.workers.length}'
                                                  : 'الأبناء: ${detail.children.length}',
                                              tone: StatusTone.info,
                                            ),
                                            StatusChip(
                                              label: 'اشتراكات نشطة: ${client.activeSubscriptions}',
                                              tone: StatusTone.success,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Divider(),
                              const SizedBox(height: 4),
                              InfoRow(label: 'رقم الجوال', value: client.phone, ltr: true),
                              InfoRow(
                                label: 'تاريخ التسجيل',
                                value: client.createdAt == null ? '—' : client.createdAt!.substring(0, 10),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (client.isInstitution) ...[
                          SectionCard(
                            title: 'عمال المؤسسة (${detail.workers.length})',
                            hint: 'العمال المضافون من حساب المؤسسة على المنصة',
                            child: detail.workers.isEmpty
                                ? const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 10),
                                    child: EmptyState(
                                      title: 'لا يوجد عمال مسجّلون',
                                      description: 'تُضاف بيانات العمال من حساب المؤسسة في تطبيق مسارات.',
                                      icon: Icons.badge_outlined,
                                    ),
                                  )
                                : Column(
                                    children: [
                                      for (var i = 0; i < detail.workers.length; i++) ...[
                                        if (i > 0) const Divider(),
                                        _WorkerSummary(worker: detail.workers[i]),
                                      ],
                                    ],
                                  ),
                          ),
                          const SizedBox(height: 14),
                        ] else ...[
                          SectionCard(
                            title: 'الأبناء (${detail.children.length})',
                            hint: 'أبناء هذا العميل المضافون على المنصة',
                            child: detail.children.isEmpty
                                ? const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 10),
                                    child: EmptyState(
                                      title: 'لا يوجد أبناء مسجّلون',
                                      description: 'تُضاف بيانات الأبناء من حساب ولي الأمر في تطبيق مسارات.',
                                      icon: Icons.child_care_outlined,
                                    ),
                                  )
                                : Column(
                                    children: [
                                      for (var i = 0; i < detail.children.length; i++) ...[
                                        if (i > 0) const Divider(),
                                        _ChildRow(child: detail.children[i]),
                                      ],
                                    ],
                                  ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        SectionCard(
                          title: 'الاشتراكات (${detail.subscriptions.length})',
                          hint: 'اضغط على أي اشتراك لعرض تفاصيله وطلباته وفواتيره',
                          child: detail.subscriptions.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: EmptyState(
                                    title: 'لا توجد اشتراكات',
                                    description:
                                        '${client.isInstitution ? 'اشتراكات المؤسسة وعمالها' : 'اشتراكات ولي الأمر وأبنائه'} ستظهر هنا فور تقديمها من تطبيق مسارات.',
                                    icon: Icons.receipt_long_outlined,
                                  ),
                                )
                              : Column(
                                  children: [
                                    for (var i = 0; i < detail.subscriptions.length; i++) ...[
                                      if (i > 0) const Divider(),
                                      _SubscriptionSummary(
                                        row: detail.subscriptions[i],
                                        onTap: () => _openSubscription(detail.subscriptions[i]),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ChildRow extends StatelessWidget {
  const _ChildRow({required this.child});

  final ChildRow child;

  @override
  Widget build(BuildContext context) {
    final gender = statusLabel(kGenderLabel, child.gender, fallback: '');
    final parts = <String>[
      if (gender.isNotEmpty) gender,
      if (child.dateOfBirth != null) 'الميلاد: ${child.dateOfBirth!.substring(0, 10)}',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.school_outlined, color: AppColors.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  child.fullName,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
                if (parts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      parts.join(' • '),
                      style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SubscriptionSummary extends StatelessWidget {
  const _SubscriptionSummary({required this.row, required this.onTap});

  final SubscriptionRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = row.tripType == null
        ? null
        : statusLabel(kTripTypeLabel, row.tripType, fallback: row.tripType!);
    final lines = <String>[
      if (row.childName != null) 'الابن: ${row.childName}',
      if (type != null) 'النوع: $type',
      if (row.startDate != null || row.endDate != null)
        'الفترة: ${row.startDate?.substring(0, 10) ?? '—'} ← ${row.endDate?.substring(0, 10) ?? '—'}',
    ];
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.subscriberName,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                  if (lines.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      lines.join(' • '),
                      style: const TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusChip(
              label: statusLabel(kSubscriptionStatusLabel, row.status),
              tone: subscriptionTone(row.status),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_left_rounded, color: AppColors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _WorkerSummary extends StatelessWidget {
  const _WorkerSummary({required this.worker});

  final InstitutionWorkerRow worker;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (worker.phone != null && worker.phone!.isNotEmpty) worker.phone!,
      if (worker.groupName != null && worker.groupName!.isNotEmpty) 'المجموعة: ${worker.groupName}',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.badge_outlined, color: AppColors.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  worker.workerName,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
                if (parts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      parts.join(' • '),
                      style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
