import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'auth/auth_controller.dart';
import 'auth/roles.dart';
import 'management_app.dart';
import 'repositories/api_repository.dart';
import 'screens/denied_screen.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/orders_screen.dart';
import 'screens/register_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/users_screen.dart';
import 'shop_database.dart';

GoRouter createAppRouter(AuthController auth) {
  final managementRoutes = <RouteBase>[
    for (final type in managementTypes)
      GoRoute(
        path: '/$type',
        builder: (context, state) => ManagementList(type: type, uri: state.uri),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) => RecordForm(type: type),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) =>
                RecordDetail(type: type, id: state.pathParameters['id']!),
          ),
          GoRoute(
            path: ':id/edit',
            builder: (context, state) =>
                RecordForm(type: type, id: state.pathParameters['id']),
          ),
        ],
      ),
  ];

  return GoRouter(
    initialLocation: '/',
    refreshListenable: auth,
    redirect: (context, state) => _redirect(auth, state),
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) =>
            LoginScreen(redirect: state.uri.queryParameters['redirect']),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) =>
            RegisterScreen(redirect: state.uri.queryParameters['redirect']),
      ),
      GoRoute(path: '/denied', builder: (context, state) => const DeniedScreen()),
      GoRoute(path: '/', redirect: (context, state) => '/products'),
      ShellRoute(
        builder: (context, state, child) => HomeShell(child: child),
        routes: [
          ...managementRoutes,
          GoRoute(path: '/my-orders', builder: (context, state) => const MyOrdersScreen()),
          GoRoute(path: '/orders', builder: (context, state) => const OrdersScreen()),
          GoRoute(path: '/users', builder: (context, state) => const UsersScreen()),
          GoRoute(path: '/stats', builder: (context, state) => const StatsScreen()),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Страница не найдена'),
            TextButton(
              onPressed: () => context.go('/'),
              child: const Text('На главную'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Защита маршрутов через redirect (пункт 9): не вошедшего пользователя —
/// на вход (с возвратом на исходный адрес, пункт 11), вошедшего на чужой
/// раздел — на экран отказа.
String? _redirect(AuthController auth, GoRouterState state) {
  final path = state.uri.path;
  final role = auth.user?.role;

  if (path == '/login' || path == '/register') {
    return auth.isLoggedIn ? homeForRole(role) : null;
  }
  if (path == '/denied') return null;

  if (!auth.isLoggedIn) {
    return path == '/'
        ? '/login'
        : '/login?redirect=${Uri.encodeComponent(state.uri.toString())}';
  }

  if (path == '/') return homeForRole(role);

  final segments = path.split('/').where((s) => s.isNotEmpty).toList();
  final section = segments.isEmpty ? '/products' : '/${segments.first}';
  if (!allowedSections(role).contains(section)) return '/denied';
  final last = segments.last;
  if ((last == 'new' || last == 'edit') && !canManage(role)) return '/denied';
  return null;
}

class RollApp extends StatefulWidget {
  final AuthController auth;
  const RollApp({super.key, required this.auth});
  @override
  State<RollApp> createState() => _RollAppState();
}

class _RollAppState extends State<RollApp> {
  late final GoRouter _router = createAppRouter(widget.auth);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>.value(value: widget.auth),
        Provider<ApiRepository>.value(value: widget.auth.api),
        ChangeNotifierProvider<ShopDatabase>(
          create: (_) => ShopDatabase(repository: widget.auth.api),
        ),
      ],
      child: MaterialApp.router(
        title: 'ROLL — магазин',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF193B30)),
          scaffoldBackgroundColor: const Color(0xFFF7F7F2),
          useMaterial3: true,
        ),
        routerConfig: _router,
      ),
    );
  }
}
