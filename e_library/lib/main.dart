import 'package:material_ui/material_ui.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'auth/auth_controller.dart';
import 'models/product.dart';
import 'models/brand.dart';
import 'models/catalog_query.dart';
import 'repositories/product_repository.dart';
import 'repositories/brand_repository.dart';
import 'state/catalog_notifier.dart';
import 'state/cart_notifier.dart';
import 'screens/catalog_screen.dart';
import 'screens/detail_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  final auth = AuthController();
  // Восстанавливаем сессию до построения интерфейса: если токены сохранены,
  // пользователь сразу остаётся в системе (пункт 4).
  await auth.restore();
  runApp(RollApp(auth: auth));
}

// ---------------------------------------------------------------------------
// Демонстрационный каталог на памяти (первая часть задания) сохраняется для
// тестов catalog_test.dart.
// ---------------------------------------------------------------------------

GoRouter createRouter({String? initialLocation}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(path: '/', redirect: (_, _) => '/products'),
    GoRoute(
      path: '/products',
      builder: (context, state) => ChangeNotifierProvider(
        key: ValueKey(state.uri.toString()),
        create: (_) =>
            CatalogNotifier<Product>(context.read<ProductRepository>())
              ..applyQuery(CatalogQuery.fromUri(state.uri)),
        child: CatalogScreen<Product>(brands: false, uri: state.uri),
      ),
    ),
    GoRoute(
      path: '/brands',
      builder: (context, state) => ChangeNotifierProvider(
        key: ValueKey(state.uri.toString()),
        create: (_) =>
            CatalogNotifier<Brand>(context.read<BrandRepository>())
              ..applyQuery(CatalogQuery.fromUri(state.uri, brands: true)),
        child: CatalogScreen<Brand>(brands: true, uri: state.uri),
      ),
    ),
    GoRoute(
      path: '/products/:id',
      builder: (context, state) => ChangeNotifierProvider(
        key: ValueKey(state.uri.toString()),
        create: (_) => DetailNotifier<Product>(
          context.read<ProductRepository>(),
          int.tryParse(state.pathParameters['id']!) ?? -1,
        )..load(),
        child: DetailScreen<Product>(
          backLocation: Uri(
            path: '/products',
            queryParameters: state.uri.queryParameters,
          ).toString(),
        ),
      ),
    ),
    GoRoute(
      path: '/brands/:id',
      builder: (context, state) => ChangeNotifierProvider(
        key: ValueKey(state.uri.toString()),
        create: (_) => DetailNotifier<Brand>(
          context.read<BrandRepository>(),
          int.tryParse(state.pathParameters['id']!) ?? -1,
        )..load(),
        child: DetailScreen<Brand>(
          backLocation: Uri(
            path: '/brands',
            queryParameters: state.uri.queryParameters,
          ).toString(),
        ),
      ),
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => context.go('/products'),
        child: const Text('Страница не найдена. Открыть каталог'),
      ),
    ),
  ),
);

class SkateShopApp extends StatefulWidget {
  final GoRouter? router;
  const SkateShopApp({super.key, this.router});
  @override
  State<SkateShopApp> createState() => _SkateShopAppState();
}

class _SkateShopAppState extends State<SkateShopApp> {
  late final GoRouter _router = widget.router ?? createRouter();
  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<ProductRepository>(create: (_) => ProductRepository()),
      Provider<BrandRepository>(create: (_) => BrandRepository()),
      ChangeNotifierProvider<CartNotifier>(create: (_) => CartNotifier()),
    ],
    child: MaterialApp.router(
      title: 'ROLL — скейтшоп',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF193B30)),
        scaffoldBackgroundColor: const Color(0xFFF7F7F2),
        useMaterial3: true,
      ),
      routerConfig: _router,
    ),
  );
  @override
  void dispose() {
    if (widget.router == null) _router.dispose();
    super.dispose();
  }
}
