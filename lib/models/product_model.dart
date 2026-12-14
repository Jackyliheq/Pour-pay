class ProductModel {
  const ProductModel({
    this.id,
    this.clientUuid,
    required this.name,
    required this.category,
    required this.price,
    required this.imagePath,
    this.isAsset = true,
    this.hasVariants = true,
    this.isAvailable = true,
    this.createdAt,
    this.deletedAt,
  });

  final int? id;
  final String? clientUuid;
  final String name;
  final String category;
  final int price;
  final String imagePath;
  final bool isAsset;
  final bool hasVariants;
  final bool isAvailable;
  final String? createdAt;
  final String? deletedAt;

  String get displayCategory =>
      category == 'Makanan Ringan' ? 'Snacks' : category;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'client_uuid': clientUuid,
      'name': name,
      'category': category,
      'price': price,
      'image_path': imagePath,
      'is_asset': isAsset ? 1 : 0,
      'has_variants': hasVariants ? 1 : 0,
      'is_available': isAvailable ? 1 : 0,
      'created_at': createdAt,
      'deleted_at': deletedAt,
    };
  }

  factory ProductModel.fromMap(Map<String, Object?> map) {
    return ProductModel(
      id: map['id'] as int?,
      clientUuid: map['client_uuid'] as String?,
      name: map['name'] as String,
      category: map['category'] as String,
      price: map['price'] as int,
      imagePath: map['image_path'] as String,
      isAsset: (map['is_asset'] as int? ?? 1) == 1,
      hasVariants: (map['has_variants'] as int? ?? 1) == 1,
      isAvailable: (map['is_available'] as int? ?? 1) == 1,
      createdAt: map['created_at'] as String?,
      deletedAt: map['deleted_at'] as String?,
    );
  }

  ProductModel copyWith({
    int? id,
    String? clientUuid,
    String? name,
    String? category,
    int? price,
    String? imagePath,
    bool? isAsset,
    bool? hasVariants,
    bool? isAvailable,
    String? createdAt,
    String? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return ProductModel(
      id: id ?? this.id,
      clientUuid: clientUuid ?? this.clientUuid,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      imagePath: imagePath ?? this.imagePath,
      isAsset: isAsset ?? this.isAsset,
      hasVariants: hasVariants ?? this.hasVariants,
      isAvailable: isAvailable ?? this.isAvailable,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
    );
  }
}
