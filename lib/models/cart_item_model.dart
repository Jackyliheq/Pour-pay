import 'product_model.dart';

class CartItemModel {
  const CartItemModel({
    required this.product,
    this.quantity = 1,
    this.variantSummary = '',
    this.unitPrice,
  });

  final ProductModel product;
  final int quantity;
  final String variantSummary;
  final int? unitPrice;

  int get price => unitPrice ?? product.price;
  int get subtotal => price * quantity;

  CartItemModel copyWith({
    int? quantity,
    String? variantSummary,
    int? unitPrice,
  }) {
    return CartItemModel(
      product: product,
      quantity: quantity ?? this.quantity,
      variantSummary: variantSummary ?? this.variantSummary,
      unitPrice: unitPrice ?? this.unitPrice,
    );
  }

  Map<String, Object?> toMap(int transactionId) {
    return {
      'transaction_id': transactionId,
      'product_id': product.id,
      'product_name': product.name,
      'variant_summary': variantSummary,
      'unit_price': price,
      'qty': quantity,
      'subtotal': subtotal,
    };
  }

  static CartItemModel fromTransactionMap(Map<String, Object?> map) {
    final productName = map['product_name'] as String;
    final productId = map['product_id'] as int?;
    final unitPrice = map['unit_price'] as int;
    final quantity = map['qty'] as int;
    return CartItemModel(
      product: ProductModel(
        id: productId,
        name: productName,
        category: 'Kopi',
        price: unitPrice,
        imagePath: '',
      ),
      quantity: quantity,
      variantSummary: map['variant_summary'] as String? ?? '',
      unitPrice: unitPrice,
    );
  }
}
