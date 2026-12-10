class PageResult<T> {
  final List<T> items;
  final int page, size, total;
  PageResult({
    required List<T> items,
    required this.page,
    required this.size,
    required this.total,
  }) : items = List.unmodifiable(items);
  PageResult.empty() : items = List<T>.empty(), page = 1, size = 10, total = 0;
  int get totalPages => total == 0 ? 1 : (total / size).ceil();
  bool get hasPrevious => page > 1;
  bool get hasNext => page < totalPages;
}
