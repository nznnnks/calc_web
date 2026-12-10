import 'package:flutter/foundation.dart';

import '../models/product.dart';

class CartNotifier extends ChangeNotifier {
  final Map<Product, int> _items = {};
  Map<Product, int> get items => Map.unmodifiable(_items);
  int get count => _items.values.fold(0, (sum, count) => sum + count);
  int get total => _items.entries.fold(
    0,
    (sum, entry) => sum + entry.key.price * entry.value,
  );

  void add(Product product) {
    if (product.isDeleted || product.stock <= (_items[product] ?? 0)) return;
    _items[product] = (_items[product] ?? 0) + 1;
    notifyListeners();
  }

  void remove(Product product) {
    final current = _items[product] ?? 0;
    if (current <= 1) {
      _items.remove(product);
    } else {
      _items[product] = current - 1;
    }
    notifyListeners();
  }
}
