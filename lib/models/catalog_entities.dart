import '../shop_database.dart';

class CatalogProduct extends ShopRecord {
  CatalogProduct(super.id, super.data, {super.deleted});
  factory CatalogProduct.fromJson(Map<String, dynamic> json) {
    final record = ShopRecord.fromJson(json);
    return CatalogProduct(record.id, record.data, deleted: record.deleted);
  }
  @override
  CatalogProduct copyWith({Map<String, dynamic>? data, bool? deleted}) =>
      CatalogProduct(id, data ?? this.data, deleted: deleted ?? this.deleted);
}

class CatalogBrand extends ShopRecord {
  CatalogBrand(super.id, super.data, {super.deleted});
  factory CatalogBrand.fromJson(Map<String, dynamic> json) {
    final record = ShopRecord.fromJson(json);
    return CatalogBrand(record.id, record.data, deleted: record.deleted);
  }
  @override
  CatalogBrand copyWith({Map<String, dynamic>? data, bool? deleted}) =>
      CatalogBrand(id, data ?? this.data, deleted: deleted ?? this.deleted);
}

class Category extends ShopRecord {
  Category(super.id, super.data, {super.deleted});
  factory Category.fromJson(Map<String, dynamic> json) {
    final record = ShopRecord.fromJson(json);
    return Category(record.id, record.data, deleted: record.deleted);
  }
  @override
  Category copyWith({Map<String, dynamic>? data, bool? deleted}) =>
      Category(id, data ?? this.data, deleted: deleted ?? this.deleted);
}

class Supplier extends ShopRecord {
  Supplier(super.id, super.data, {super.deleted});
  factory Supplier.fromJson(Map<String, dynamic> json) {
    final record = ShopRecord.fromJson(json);
    return Supplier(record.id, record.data, deleted: record.deleted);
  }
  @override
  Supplier copyWith({Map<String, dynamic>? data, bool? deleted}) =>
      Supplier(id, data ?? this.data, deleted: deleted ?? this.deleted);
}

class Customer extends ShopRecord {
  Customer(super.id, super.data, {super.deleted});
  factory Customer.fromJson(Map<String, dynamic> json) {
    final record = ShopRecord.fromJson(json);
    return Customer(record.id, record.data, deleted: record.deleted);
  }
  @override
  Customer copyWith({Map<String, dynamic>? data, bool? deleted}) =>
      Customer(id, data ?? this.data, deleted: deleted ?? this.deleted);
}
