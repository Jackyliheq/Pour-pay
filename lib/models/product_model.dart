class ProductModel {
  const ProductModel({
    this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.imagePath,
    this.isAsset = true,
    this.hasVariants = true,
    this.isAvailable = true,
    this.createdAt,
  });

  final int? id;
  final String name;
  final String category;
  final int price;
  final String imagePath;
  final bool isAsset;
  final bool hasVariants;
  final bool isAvailable;
  final String? createdAt;

  String get displayCategory =>
      category == 'Makanan Ringan' ? 'Snacks' : category;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'price': price,
      'image_path': imagePath,
      'is_asset': isAsset ? 1 : 0,
      'has_variants': hasVariants ? 1 : 0,
      'is_available': isAvailable ? 1 : 0,
      'created_at': createdAt,
    };
  }

  factory ProductModel.fromMap(Map<String, Object?> map) {
    return ProductModel(
      id: map['id'] as int?,
      name: map['name'] as String,
      category: map['category'] as String,
      price: map['price'] as int,
      imagePath: map['image_path'] as String,
      isAsset: (map['is_asset'] as int? ?? 1) == 1,
      hasVariants: (map['has_variants'] as int? ?? 1) == 1,
      isAvailable: (map['is_available'] as int? ?? 1) == 1,
      createdAt: map['created_at'] as String?,
    );
  }

  ProductModel copyWith({
    int? id,
    String? name,
    String? category,
    int? price,
    String? imagePath,
    bool? isAsset,
    bool? hasVariants,
    bool? isAvailable,
    String? createdAt,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      imagePath: imagePath ?? this.imagePath,
      isAsset: isAsset ?? this.isAsset,
      hasVariants: hasVariants ?? this.hasVariants,
      isAvailable: isAvailable ?? this.isAvailable,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
