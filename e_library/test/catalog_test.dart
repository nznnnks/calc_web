import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:e_library/main.dart';
import 'package:e_library/models/catalog_query.dart';
import 'package:e_library/models/product.dart';
import 'package:e_library/models/brand.dart';
import 'package:e_library/models/page_result.dart';
import 'package:e_library/repositories/product_repository.dart';
import 'package:e_library/repositories/brand_repository.dart';
import 'package:e_library/repositories/shop_seed.dart';
import 'package:e_library/state/catalog_notifier.dart';
import 'package:e_library/state/cart_notifier.dart';

void main() {
  test('seed data and combined filters', () async {
    expect(seedProducts.length, greaterThanOrEqualTo(20));
    expect(seedBrands.length, greaterThanOrEqualTo(8));
    final repo = ProductRepository(delay: Duration.zero);
    final result = await repo.find(
      const CatalogQuery(
        search: 'SK-0001',
        categoryId: 1,
        brandId: 1,
        priceFrom: 5000,
        priceTo: 6000,
      ),
    );
    expect(result.total, 1);
    expect(result.items.single.title, 'Дека Street 8.0');
    expect(
      (await repo.find(const CatalogQuery(categoryId: 7))).total,
      greaterThan(1),
    );
  });

  test('copyWith, bulk delete, restore and hard delete', () async {
    final repo = ProductRepository(delay: Duration.zero);
    final original = seedProducts.first;
    expect(original.copyWith(price: 100).price, 100);
    expect(original.price, 5900);
    expect(await repo.deleteMany([1, 2, 1, 999]), 2);
    expect((await repo.find(const CatalogQuery(search: 'SK-0001'))).total, 0);
    expect(
      (await repo.find(
        const CatalogQuery(search: 'SK-0001', includeDeleted: true),
      )).items.single.isDeleted,
      true,
    );
    await repo.restore(1);
    expect((await repo.find(const CatalogQuery(search: 'SK-0001'))).total, 1);
    await repo.hardDelete(1);
    expect(await repo.findById(1), isNull);
  });

  test('cart total returns to zero after removing the last item', () {
    final cart = CartNotifier();
    cart.add(seedProducts.first);
    expect(cart.count, 1);
    expect(cart.total, 5900);
    cart.remove(seedProducts.first);
    expect(cart.count, 0);
    expect(cart.total, 0);
    cart.dispose();
  });

  test('brands, pagination, sorting and URL round trip', () async {
    final brands = BrandRepository(delay: Duration.zero);
    expect((await brands.find(const CatalogQuery(search: 'Канада'))).total, 2);
    expect(seedBrands.first.copyWith(name: 'New').name, 'New');
    final repo = ProductRepository(delay: Duration.zero);
    final page = await repo.find(
      const CatalogQuery(page: 2, size: 10, sortField: 'price'),
    );
    expect(page.items.length, 10);
    expect(page.page, 2);
    final query = CatalogQuery.fromUri(
      Uri.parse(
        '/products?search=Дека&categoryId=1&brandId=1&priceFrom=5000&priceTo=7000&sort=price,desc&page=2&size=25',
      ),
    );
    final restored = CatalogQuery.fromUri(
      Uri.parse(query.location('/products')),
    );
    expect(restored.search, 'Дека');
    expect(restored.brandId, 1);
    expect(restored.sortAscending, false);
    expect(restored.size, 25);
  });

  test('loading, empty and error states', () async {
    final notifier = CatalogNotifier<Product>(
      ProductRepository(delay: Duration.zero),
    );
    final pending = notifier.applyQuery(
      const CatalogQuery(search: 'не существует'),
    );
    expect(notifier.status, LoadStatus.loading);
    await pending;
    expect(notifier.status, LoadStatus.success);
    expect(notifier.result.items, isEmpty);
    notifier.dispose();
    final failing = CatalogNotifier<Brand>(_FailingBrandRepository());
    await failing.load();
    expect(failing.status, LoadStatus.error);
    expect(failing.error, isNotNull);
    failing.dispose();
  });

  testWidgets('table on wide screens and cards on narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = createRouter(initialLocation: '/products?search=Дека');
    await tester.pumpWidget(SkateShopApp(router: router));
    await tester.pumpAndSettle();
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('Дека Street 8.0'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(Card), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });
}

class _FailingBrandRepository extends BrandRepository {
  _FailingBrandRepository() : super(delay: Duration.zero);
  @override
  Future<Brand?> findById(int id) async => throw StateError('Тестовая ошибка');
  @override
  Future<PageResult<Brand>> find(CatalogQuery query) async =>
      throw StateError('Тестовая ошибка');
}
