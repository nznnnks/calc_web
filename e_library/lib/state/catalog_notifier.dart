import 'package:flutter/foundation.dart';

import '../models/entity.dart';
import '../models/catalog_query.dart';
import '../models/page_result.dart';
import '../repositories/entity_repository.dart';

enum LoadStatus { idle, loading, success, error }

enum EntityAction { softDelete, hardDelete, restore }

class CatalogNotifier<T extends Entity> extends ChangeNotifier {
  final EntityRepository<T> _repository;
  CatalogNotifier(this._repository);
  CatalogQuery query = const CatalogQuery();
  PageResult<T> result = PageResult.empty();
  LoadStatus status = LoadStatus.idle;
  String? error;
  bool busy = false, _disposed = false;
  int _generation = 0;
  final Set<int> _selected = {};
  Set<int> get selected => Set.unmodifiable(_selected);
  bool get hasSelection => _selected.isNotEmpty;
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> applyQuery(CatalogQuery next) async {
    query = next;
    _selected.clear();
    await load();
  }

  Future<void> load() async {
    final generation = ++_generation;
    final requested = query;
    status = LoadStatus.loading;
    error = null;
    _emit();
    try {
      final next = await _repository.find(requested);
      if (_disposed || generation != _generation) return;
      result = next;
      query = requested.copyWith(page: next.page, size: next.size);
      _selected.retainAll(next.items.map((e) => e.id));
      status = LoadStatus.success;
    } catch (e) {
      if (_disposed || generation != _generation) return;
      error = 'Не удалось загрузить список: $e';
      status = LoadStatus.error;
    }
    _emit();
  }

  void toggleSelection(int id) {
    if (busy || status != LoadStatus.success) return;
    _selected.contains(id) ? _selected.remove(id) : _selected.add(id);
    _emit();
  }

  Future<bool> _mutate(Future<void> Function() operation) async {
    if (busy) return false;
    busy = true;
    error = null;
    _emit();
    try {
      await operation();
      _selected.clear();
      await load();
      return true;
    } catch (e) {
      error = 'Операция не выполнена: $e';
      return false;
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<bool> deleteSelected() {
    final ids = _selected.toList();
    return _mutate(() async => _repository.deleteMany(ids));
  }

  Future<bool> act(int id, EntityAction action) => _mutate(
    () => switch (action) {
      EntityAction.softDelete => _repository.softDelete(id),
      EntityAction.hardDelete => _repository.hardDelete(id),
      EntityAction.restore => _repository.restore(id),
    },
  );

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

class DetailNotifier<T extends Entity> extends ChangeNotifier {
  final EntityRepository<T> _repository;
  final int id;
  DetailNotifier(this._repository, this.id);
  T? item;
  LoadStatus status = LoadStatus.idle;
  String? error;
  bool _disposed = false;
  Future<void> load() async {
    status = LoadStatus.loading;
    error = null;
    notifyListeners();
    try {
      item = await _repository.findById(id);
      status = LoadStatus.success;
    } catch (e) {
      error = 'Не удалось загрузить карточку: $e';
      status = LoadStatus.error;
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
