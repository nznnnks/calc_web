abstract interface class Entity {
  int get id;
  DateTime? get deletedAt;
  bool get isDeleted;
  String get label;
}
