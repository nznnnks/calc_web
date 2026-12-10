import '../models/entity.dart';
import '../models/catalog_query.dart';
import '../models/page_result.dart';

abstract interface class EntityRepository<T extends Entity> {
  Future<PageResult<T>> find(CatalogQuery query);
  Future<T?> findById(int id);
  Future<T> create(T item);
  Future<T> update(T item);
  Future<void> softDelete(int id);
  Future<void> hardDelete(int id);
  Future<void> restore(int id);
  Future<int> deleteMany(List<int> ids);
}

abstract class InMemoryRepository<T extends Entity>
    implements EntityRepository<T> {
  final List<T> _rows;
  final Duration delay;
  late int _nextId;
  InMemoryRepository(
    List<T> seed, {
    this.delay = const Duration(milliseconds: 250),
  }) : _rows = List.of(seed) {
    _nextId = _rows.fold<int>(0, (n, e) => e.id > n ? e.id : n) + 1;
  }
  T copy(T item, {int? id, DateTime? deletedAt, bool restore = false});
  bool matches(T item, CatalogQuery query);
  int compare(T a, T b, String field);
  @override
  Future<PageResult<T>> find(CatalogQuery query) async {
    await Future<void>.delayed(delay);
    final rows = _rows
        .where(
          (e) => (query.includeDeleted || !e.isDeleted) && matches(e, query),
        )
        .toList();
    rows.sort((a, b) {
      var result = compare(a, b, query.sortField);
      if (result == 0) result = a.id.compareTo(b.id);
      return query.sortAscending ? result : -result;
    });
    final size = [10, 25, 50].contains(query.size) ? query.size : 10;
    final pages = rows.isEmpty ? 1 : (rows.length / size).ceil();
    final page = query.page.clamp(1, pages);
    return PageResult(
      items: rows.skip((page - 1) * size).take(size).toList(),
      page: page,
      size: size,
      total: rows.length,
    );
  }

  @override
  Future<T?> findById(int id) async {
    await Future<void>.delayed(delay);
    for (final row in _rows) {
      if (row.id == id) return row;
    }
    return null;
  }

  int _index(int id) {
    final index = _rows.indexWhere((e) => e.id == id);
    if (index < 0) throw StateError('Запись $id не найдена');
    return index;
  }

  @override
  Future<T> create(T item) async {
    final created = copy(item, id: _nextId++);
    _rows.add(created);
    return created;
  }

  @override
  Future<T> update(T item) async {
    _rows[_index(item.id)] = item;
    return item;
  }

  @override
  Future<void> softDelete(int id) async {
    final i = _index(id);
    if (!_rows[i].isDeleted) {
      _rows[i] = copy(_rows[i], deletedAt: DateTime.now());
    }
  }

  @override
  Future<void> hardDelete(int id) async {
    _rows.removeAt(_index(id));
  }

  @override
  Future<void> restore(int id) async {
    final i = _index(id);
    _rows[i] = copy(_rows[i], restore: true);
  }

  @override
  Future<int> deleteMany(List<int> ids) async {
    final selected = ids.toSet();
    var count = 0;
    final now = DateTime.now();
    for (var i = 0; i < _rows.length; i++) {
      final row = _rows[i];
      // Check the entity itself, not an index that is still being calculated.
      if (selected.contains(row.id) && !row.isDeleted) {
        _rows[i] = copy(row, deletedAt: now);
        count++;
      }
    }
    return count;
  }
}
