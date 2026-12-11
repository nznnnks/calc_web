import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../auth/roles.dart';
import '../ui/breakpoints.dart';

const sectionTitles = {
  'products': 'Каталог',
  'brands': 'Бренды',
  'categories': 'Категории',
  'suppliers': 'Поставщики',
  'customers': 'Покупатели',
  'orders': 'Заказы',
  'my-orders': 'Мои заказы',
  'users': 'Пользователи',
  'stats': 'Статистика',
};

const sectionIcons = {
  'products': Icons.inventory_2,
  'brands': Icons.sell,
  'categories': Icons.category,
  'suppliers': Icons.local_shipping,
  'customers': Icons.people,
  'orders': Icons.assignment,
  'my-orders': Icons.shopping_bag,
  'users': Icons.manage_accounts,
  'stats': Icons.bar_chart,
};

class HomeShell extends StatefulWidget {
  final Widget child;
  const HomeShell({super.key, required this.child});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  bool _warningShowing = false;

  String get _section {
    final path = GoRouterState.of(context).uri.path;
    final first = path.split('/').where((s) => s.isNotEmpty).firstOrNull;
    return first ?? 'products';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AuthController>().addListener(_onAuthChanged);
      HardwareKeyboard.instance.addHandler(_onKey);
    });
  }

  @override
  void dispose() {
    context.read<AuthController>().removeListener(_onAuthChanged);
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    context.read<AuthController>().activate();
    return false;
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final auth = context.read<AuthController>();
    if (auth.warningActive && !_warningShowing) {
      _warningShowing = true;
      _showInactivityWarning(auth);
    } else if (!auth.warningActive) {
      _warningShowing = false;
    }
  }

  Future<void> _showInactivityWarning(AuthController auth) async {
    final continued = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _InactivityDialog(auth: auth),
    );
    _warningShowing = false;
    if (continued == true && mounted) {
      auth.activate();
    }
  }

  Future<void> _logout() async {
    final auth = context.read<AuthController>();
    await auth.logout();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final role = auth.user?.role;
    final sections = menuSections(role);
    final section = _section;
    final size = Breakpoints.of(context);
    final selectedIndex = sections.indexOf(section);

    final appBar = AppBar(
      title: Text('ROLL · ${sectionTitles[section] ?? 'Каталог'}'),
      actions: [
        if (auth.user != null) ...[
          if (!size.isMobile) ...[
            Chip(
              avatar: const Icon(Icons.badge_outlined, size: 18),
              label: Text(auth.user!.roleLabel),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: Text(
                  auth.user!.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
          IconButton(
            tooltip: 'Выйти',
            onPressed: _logout,
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 8),
        ],
      ],
    );

    final Widget scaffold;
    if (!size.usesSideNavigation || sections.length < 2) {
      scaffold = Scaffold(
        appBar: appBar,
        bottomNavigationBar: _BottomSections(
          sections: sections,
          selected: section,
          onSelected: (value) => context.go('/$value'),
        ),
        body: widget.child,
      );
    } else {
      scaffold = Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: selectedIndex < 0 ? null : selectedIndex,
              onDestinationSelected: (index) =>
                  context.go('/${sections[index]}'),
              extended: size.usesNavigationLabels,
              labelType: size.usesNavigationLabels
                  ? null
                  : NavigationRailLabelType.none,
              destinations: [
                for (final s in sections)
                  NavigationRailDestination(
                    icon: Icon(sectionIcons[s]),
                    label: Text(sectionTitles[s]!),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: widget.child),
          ],
        ),
      );
    }

    return Listener(
      onPointerDown: (_) => auth.activate(),
      child: scaffold,
    );
  }
}

/// Нижняя навигация для узких экранов. Полоса прокручивается горизонтально,
/// чтобы все разделы оставались доступными и ничего не выходило за край.
class _BottomSections extends StatelessWidget {
  final List<String> sections;
  final String selected;
  final ValueChanged<String> onSelected;
  const _BottomSections({
    required this.sections,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 8,
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: sections.length,
            separatorBuilder: (_, _) => const SizedBox(width: 4),
            itemBuilder: (context, index) {
              final value = sections[index];
              final active = value == selected;
              final color = active ? scheme.primary : scheme.onSurfaceVariant;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onSelected(value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(sectionIcons[value], color: color),
                      const SizedBox(height: 2),
                      Text(
                        sectionTitles[value] ?? value,
                        style: TextStyle(color: color, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _InactivityDialog extends StatefulWidget {
  final AuthController auth;
  const _InactivityDialog({required this.auth});
  @override
  State<_InactivityDialog> createState() => _InactivityDialogState();
}

class _InactivityDialogState extends State<_InactivityDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!widget.auth.isLoggedIn || widget.auth.secondsToInactivityLogout <= 0) {
        Navigator.of(context).pop();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = widget.auth.secondsToInactivityLogout;
    return AlertDialog(
      title: const Text('Сессия скоро завершится'),
      content: Text(
        'Вы неактивны. Через $seconds сек. произойдёт выход из системы.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Продолжить работу'),
        ),
      ],
    );
  }
}
