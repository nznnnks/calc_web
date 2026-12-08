class CatalogQuery {
  final String search, sortField;
  final int? categoryId, brandId, priceFrom, priceTo;
  final String? country;
  final int page, size;
  final bool sortAscending, includeDeleted;
  const CatalogQuery({
    this.search = '',
    this.sortField = 'title',
    this.categoryId,
    this.brandId,
    this.priceFrom,
    this.priceTo,
    this.country,
    this.page = 1,
    this.size = 10,
    this.sortAscending = true,
    this.includeDeleted = false,
  });

  static const _unset = Object();
  CatalogQuery copyWith({
    String? search,
    String? sortField,
    Object? categoryId = _unset,
    Object? brandId = _unset,
    Object? priceFrom = _unset,
    Object? priceTo = _unset,
    Object? country = _unset,
    int? page,
    int? size,
    bool? sortAscending,
    bool? includeDeleted,
  }) => CatalogQuery(
    search: search ?? this.search,
    sortField: sortField ?? this.sortField,
    categoryId: identical(categoryId, _unset)
        ? this.categoryId
        : categoryId as int?,
    brandId: identical(brandId, _unset) ? this.brandId : brandId as int?,
    priceFrom: identical(priceFrom, _unset)
        ? this.priceFrom
        : priceFrom as int?,
    priceTo: identical(priceTo, _unset) ? this.priceTo : priceTo as int?,
    country: identical(country, _unset) ? this.country : country as String?,
    page: page ?? 1,
    size: size ?? this.size,
    sortAscending: sortAscending ?? this.sortAscending,
    includeDeleted: includeDeleted ?? this.includeDeleted,
  );

  factory CatalogQuery.fromUri(Uri uri, {bool brands = false}) {
    final p = uri.queryParameters;
    final sort = (p['sort'] ?? '').split(',');
    final allowed = brands
        ? ['name', 'country', 'foundedYear']
        : ['title', 'price', 'stock', 'year'];
    final page = int.tryParse(p['page'] ?? '') ?? 1;
    final size = int.tryParse(p['size'] ?? '') ?? 10;
    return CatalogQuery(
      search: p['search'] ?? '',
      sortField: allowed.contains(sort.first) ? sort.first : allowed.first,
      sortAscending: sort.length < 2 || sort[1] != 'desc',
      page: page < 1 ? 1 : page,
      size: [10, 25, 50].contains(size) ? size : 10,
      categoryId: brands ? null : int.tryParse(p['categoryId'] ?? ''),
      brandId: brands ? null : int.tryParse(p['brandId'] ?? ''),
      priceFrom: brands ? null : int.tryParse(p['priceFrom'] ?? ''),
      priceTo: brands ? null : int.tryParse(p['priceTo'] ?? ''),
      country: brands ? p['country'] : null,
      includeDeleted: p['includeDeleted'] == 'true',
    );
  }

  String location(String path) => Uri(
    path: path,
    queryParameters: {
      if (search.isNotEmpty) 'search': search,
      if (categoryId != null) 'categoryId': '$categoryId',
      if (brandId != null) 'brandId': '$brandId',
      if (priceFrom != null) 'priceFrom': '$priceFrom',
      if (priceTo != null) 'priceTo': '$priceTo',
      'country': ?country,
      'sort': '$sortField,${sortAscending ? 'asc' : 'desc'}',
      'page': '$page',
      'size': '$size',
      if (includeDeleted) 'includeDeleted': 'true',
    },
  ).toString();
}
