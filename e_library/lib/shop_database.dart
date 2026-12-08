import 'repositories/api_repository.dart';

import 'package:flutter/foundation.dart' hide Category;

import 'models/catalog_entities.dart';

ShopRecord decodeRecord(String type, Map<String, dynamic> json) =>
    switch (type) {
      'products' => CatalogProduct.fromJson(json),
      'brands' => CatalogBrand.fromJson(json),
      'categories' => Category.fromJson(json),
      'suppliers' => Supplier.fromJson(json),
      _ => Customer.fromJson(json),
    };

const entityNames = {
  'products': 'Товары',
  'brands': 'Бренды',
  'categories': 'Категории',
  'suppliers': 'Поставщики',
  'customers': 'Покупатели',
};

class ShopRecord {
  final String id;
  final Map<String, dynamic> data;
  final bool deleted;
  ShopRecord(this.id, this.data, {this.deleted = false});
  factory ShopRecord.fromJson(Map<String, dynamic> json) => ShopRecord(
    (json['id'] ?? '').toString(),
    json['data'] is Map ? Map<String, dynamic>.from(json['data']) : {},
    deleted: json['deleted'] == true,
  );
  Map<String, dynamic> toJson() => {'id': id, 'data': data, 'deleted': deleted};
  ShopRecord copyWith({Map<String, dynamic>? data, bool? deleted}) =>
      ShopRecord(id, data ?? this.data, deleted: deleted ?? this.deleted);
  String get name => (data['name'] ?? '').toString();
}

class ShopDatabase extends ChangeNotifier {
  final ApiRepository api;
  ShopDatabase({ApiRepository? repository})
    : api = repository ?? ApiRepository();
  Map<String, List<ShopRecord>> rows = {
    for (final key in entityNames.keys) key: [],
  };
  Map<String, List<ShopRecord>> refs = {};
  List<ShopRecord> current = [];
  int total = 0, page = 1, size = 10;
  bool loading = false;
  String? error, notice;
  String _type = 'products';
  Map<String, String> _query = {};
  int _generation = 0;
  Future<void> load() => loadPage(_type, _query);
  Future<void> loadPage(String type, Map<String, String> query) async {
    if (!entityNames.containsKey(type)) return;
    _type = type;
    _query = {...query};
    final generation = ++_generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await api.list(type, query);
      if (generation != _generation) return;
      current = (result['items'] as List)
          .map((e) => decodeRecord(type, Map<String, dynamic>.from(e)))
          .toList();
      for (final key in rows.keys) {
        rows[key] = refs[key] ?? [];
      }
      rows[type] = current;
      total = result['total'] as int;
      page = result['page'] as int;
      size = result['size'] as int;
    } on ApiFailure catch (e) {
      if (generation != _generation || e.cancelled) return;
      error = e.message;
      current = [];
    } catch (e) {
      // Любая неожиданная ошибка (например, разбор ответа) должна попадать
      // в состояние ошибки, а не выглядеть как пустой список.
      if (generation != _generation) return;
      error = 'Не удалось загрузить данные: $e';
      current = [];
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> references() async {
    for (final type in ['suppliers', 'brands', 'categories']) {
      refs[type] = (await api.references(type))
          .map((e) => decodeRecord(type, e))
          .toList();
      if (type != _type) rows[type] = refs[type]!;
    }
    notifyListeners();
  }

  Future<ShopRecord> getRecord(String type, String id) async =>
      decodeRecord(type, await api.get(type, id));
  Future<void> save(
    String type,
    ShopRecord record, {
    bool create = false,
  }) async {
    await api.save(type, create ? null : record.id, record.data);
    refs.remove(type);
  }

  Future<void> remove(
    String type,
    List<String> ids, {
    bool hard = false,
    bool restore = false,
  }) async {
    await api.remove(type, ids, hard: hard, restore: restore);
    refs.remove(type);
    await load();
  }

  Future<void> sell(String id) async {
    await api.sell(id);
    await load();
  }

  void cancelList() {
    _generation++;
    api.cancelList();
  }

  @override
  void dispose() {
    api.dispose();
    super.dispose();
  }
}
