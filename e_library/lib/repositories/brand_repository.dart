import '../models/brand.dart';
import '../models/catalog_query.dart';
import 'entity_repository.dart';
import 'shop_seed.dart';

class BrandRepository extends InMemoryRepository<Brand> {
  BrandRepository({List<Brand>? seed, super.delay}) : super(seed ?? seedBrands);
  @override
  Brand copy(Brand b, {int? id, DateTime? deletedAt, bool restore = false}) =>
      b.copyWith(id: id, deletedAt: deletedAt, clearDeletedAt: restore);
  @override
  bool matches(Brand b, CatalogQuery q) {
    final text = q.search.trim().toLowerCase();
    return (b.name.toLowerCase().contains(text) ||
            b.country.toLowerCase().contains(text)) &&
        (q.country == null || b.country == q.country);
  }

  @override
  int compare(Brand a, Brand b, String field) => switch (field) {
    'country' => a.country.compareTo(b.country),
    'foundedYear' => a.foundedYear.compareTo(b.foundedYear),
    _ => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
  };
}
