import 'package:flutter/material.dart';

import '../../core/auth/manager_auth_controller.dart';
import '../../core/data/manager_repository.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../clients/clients_page.dart';
import '../fleet/fleet_page.dart';
import '../home/home_page.dart';
import '../operations/operations_page.dart';
import '../reports/reports_page.dart';
import '../requests/requests_page.dart';
import '../settings/settings_page.dart';
import '../subscriptions/subscriptions_page.dart';

class _NavItem {
  const _NavItem(this.label, this.icon);

  final String label;
  final IconData icon;
}

const List<_NavItem> _kNavItems = [
  _NavItem('الرئيسية', Icons.dashboard_rounded),
  _NavItem('الطلبات', Icons.fact_check_rounded),
  _NavItem('العملاء', Icons.people_alt_rounded),
  _NavItem('الاشتراكات', Icons.receipt_long_rounded),
  _NavItem('التشغيل', Icons.directions_bus_filled_rounded),
  _NavItem('الأسطول', Icons.garage_rounded),
  _NavItem('التقارير', Icons.bar_chart_rounded),
  _NavItem('الإعدادات', Icons.settings_rounded),
];

/// الهيكل الرئيسي للوحة: تنقل جانبي على الشاشات الواسعة، وقائمة جانبية على الجوال.
/// الصفحات تُبنى عند أول زيارة فقط ثم تبقى حالتها محفوظة.
class ManagerShell extends StatefulWidget {
  const ManagerShell({super.key, required this.auth, required this.context_});

  final ManagerAuthController auth;
  final ManagerContext context_;

  @override
  State<ManagerShell> createState() => _ManagerShellState();
}

class _ManagerShellState extends State<ManagerShell> {
  final ManagerRepository _repository = ManagerRepository();
  final Set<int> _visited = {0};
  int _index = 0;

  static const double _desktopBreakpoint = 1000;
  static const double _navWidth = 256;

  void _select(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      _visited.add(index);
    });
  }

  Widget _pageAt(int index) {
    if (!_visited.contains(index)) return const SizedBox.shrink();
    final ctx = widget.context_;
    switch (index) {
      case 0:
        return HomePage(context_: ctx, repository: _repository);
      case 1:
        return RequestsPage(repository: _repository);
      case 2:
        return ClientsPage(context_: ctx, repository: _repository, auth: widget.auth);
      case 3:
        return SubscriptionsPage(repository: _repository);
      case 4:
        return OperationsPage(repository: _repository);
      case 5:
        return FleetPage(context_: ctx, repository: _repository);
      case 6:
        return ReportsPage(context_: ctx, repository: _repository);
      case 7:
        return SettingsPage(context_: ctx, repository: _repository, auth: widget.auth);
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = IndexedStack(
      index: _index,
      children: [for (var i = 0; i < _kNavItems.length; i++) _pageAt(i)],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= _desktopBreakpoint;

        if (isDesktop) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: Row(
              children: [
                SizedBox(
                  width: _navWidth,
                  child: _SidePanel(
                    auth: widget.auth,
                    context_: widget.context_,
                    selectedIndex: _index,
                    onSelect: _select,
                  ),
                ),
                Expanded(child: content),
              ],
            ),
          );
        }

        final isCompact = constraints.maxWidth < 420;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_kNavItems[_index].label),
                if (widget.context_.entityName.isNotEmpty)
                  Text(
                    widget.context_.entityName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            actions: [
              if (!isCompact && widget.context_.managerName.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: Center(
                    child: Text(
                      widget.context_.managerName,
                      style: const TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'تسجيل الخروج',
                onPressed: widget.auth.signOut,
                icon: const Icon(Icons.logout_rounded),
              ),
              const SizedBox(width: 4),
            ],
          ),
          drawer: Drawer(
            backgroundColor: AppColors.surface,
            child: _SidePanel(
              auth: widget.auth,
              context_: widget.context_,
              selectedIndex: _index,
              onSelect: (index) {
                Navigator.of(context).pop();
                _select(index);
              },
            ),
          ),
          body: content,
        );
      },
    );
  }
}

/// لوحة التنقل الجانبية: هوية اللوحة + اسم الجهة + الأقسام + حساب المدير.
class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.auth,
    required this.context_,
    required this.selectedIndex,
    required this.onSelect,
  });

  final ManagerAuthController auth;
  final ManagerContext context_;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: BorderDirectional(end: BorderSide(color: AppColors.outlineVariant)),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'م',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'لوحة التحكم',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'مدير جهة العمل',
                            style: TextStyle(
                              color: AppColors.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (context_.entityName.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.apartment_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context_.entityName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 6, 18, 8),
                child: Divider(),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  itemCount: _kNavItems.length,
                  itemBuilder: (context, index) => _NavTile(
                    item: _kNavItems[index],
                    selected: index == selectedIndex,
                    onTap: () => onSelect(index),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 18),
                child: Divider(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 10, 14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 19,
                      backgroundColor: AppColors.primarySoft,
                      child: Text(
                        _initial(context_.managerName),
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context_.managerName.isEmpty ? 'مدير الجهة' : context_.managerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 1),
                          const Text(
                            'مدير جهة العمل',
                            style: TextStyle(
                              color: AppColors.onSurfaceVariant,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'تسجيل الخروج',
                      onPressed: auth.signOut,
                      icon: const Icon(Icons.logout_rounded, color: AppColors.onSurfaceVariant),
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

  static String _initial(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? '؟' : trimmed[0];
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.item, required this.selected, required this.onTap});

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: selected ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(item.icon, size: 21, color: fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.onSurface,
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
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
