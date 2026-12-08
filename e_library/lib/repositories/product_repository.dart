import '../models/product.dart';
import '../models/catalog_query.dart';
import 'entity_repository.dart';
import 'shop_seed.dart';

class ProductRepository extends InMemoryRepository<Product> {
  ProductRepository({List<Product>? seed, super.delay})
    : super(seed ?? seedProducts);

  @override
  Product copy(
    Product p, {
    int? id,
    DateTime? deletedAt,
    bool restore = false,
  }) => p.copyWith(id: id, deletedAt: deletedAt, clearDeletedAt: restore);

  @override
  bool matches(Product p, CatalogQuery q) {
    final text = q.search.trim().toLowerCase();
    return (p.title.toLowerCase().contains(text) ||
            p.sku.toLowerCase().contains(text)) &&
        (q.categoryId == null || p.categoryId == q.categoryId) &&
        (q.brandId == null || p.brandId == q.brandId) &&
        (q.priceFrom == null || p.price >= q.priceFrom!) &&
        (q.priceTo == null || p.price <= q.priceTo!);
  }

  @override
  int compare(Product a, Product b, String field) => switch (field) {
    'price' => a.price.compareTo(b.price),
    'stock' => a.stock.compareTo(b.stock),
    'year' => a.year.compareTo(b.year),
    _ => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
  };
}
