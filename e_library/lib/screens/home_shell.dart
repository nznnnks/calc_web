import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../auth/roles.dart';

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
    return Listener(
      onPointerDown: (_) => auth.activate(),
      child: Scaffold(
        appBar: AppBar(
          title: Text('ROLL · ${sectionTitles[section] ?? 'Каталог'}'),
          actions: [
            if (auth.user != null) ...[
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
              IconButton(
                tooltip: 'Выйти',
                onPressed: _logout,
                icon: const Icon(Icons.logout),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
        drawer: Drawer(
          child: SafeArea(
            child: ListView(
              children: [
                DrawerHeader(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        auth.user?.displayName ?? '',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(auth.user?.roleLabel ?? ''),
                    ],
                  ),
                ),
                for (final s in sections)
                  ListTile(
                    leading: Icon(sectionIcons[s]),
                    title: Text(sectionTitles[s]!),
                    selected: s == section,
                    onTap: () {
                      context.go('/$s');
                      Navigator.pop(context);
                    },
                  ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Выйти'),
                  onTap: () {
                    Navigator.pop(context);
                    _logout();
                  },
                ),
              ],
            ),
          ),
        ),
        body: widget.child,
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
