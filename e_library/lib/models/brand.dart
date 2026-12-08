import 'entity.dart';

class Brand implements Entity {
  @override
  final int id;
  final String name, country, description;
  final int foundedYear;
  @override
  final DateTime? deletedAt;

  const Brand({
    required this.id,
    required this.name,
    required this.country,
    required this.foundedYear,
    this.description = '',
    this.deletedAt,
  });
  @override
  String get label => name;
  @override
  bool get isDeleted => deletedAt != null;

  Brand copyWith({
    int? id,
    String? name,
    String? country,
    String? description,
    int? foundedYear,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => Brand(
    id: id ?? this.id,
    name: name ?? this.name,
    country: country ?? this.country,
    foundedYear: foundedYear ?? this.foundedYear,
    description: description ?? this.description,
    deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
  );
}
