class CashierModel {
  const CashierModel({this.id, required this.name, required this.createdAt});

  final int? id;
  final String name;
  final String createdAt;

  factory CashierModel.fromMap(Map<String, Object?> map) {
    return CashierModel(
      id: map['id'] as int?,
      name: map['name'] as String,
      createdAt: map['created_at'] as String,
    );
  }
}
