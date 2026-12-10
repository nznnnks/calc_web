import 'entity.dart';

class Product implements Entity {
  @override
  final int id;
  final String title, sku, description;
  final int price, stock, brandId, categoryId, year;
  @override
  final DateTime? deletedAt;

  const Product({
    required this.id,
    required this.title,
    required this.sku,
    required this.price,
    required this.stock,
    required this.brandId,
    required this.categoryId,
    required this.year,
    this.description = '',
    this.deletedAt,
  });

  @override
  String get label => title;
  @override
  bool get isDeleted => deletedAt != null;

  Product copyWith({
    int? id,
    String? title,
    String? sku,
    String? description,
    int? price,
    int? stock,
    int? brandId,
    int? categoryId,
    int? year,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => Product(
    id: id ?? this.id,
    title: title ?? this.title,
    sku: sku ?? this.sku,
    description: description ?? this.description,
    price: price ?? this.price,
    stock: stock ?? this.stock,
    brandId: brandId ?? this.brandId,
    categoryId: categoryId ?? this.categoryId,
    year: year ?? this.year,
    deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
  );
}
