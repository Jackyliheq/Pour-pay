import 'package:flutter/foundation.dart';

import '../models/cart_item_model.dart';
import '../models/product_model.dart';

class CartProvider extends ChangeNotifier {
  final List<CartItemModel> _items = [];

  List<CartItemModel> get items => List.unmodifiable(_items);
  int get itemCount => _items.fold(0, (sum, item) => sum + item.quantity);
  int get subtotal => _items.fold(0, (sum, item) => sum + item.subtotal);

  void addProduct(
    ProductModel product, {
    String variantSummary = '',
    int? unitPrice,
  }) {
    final matchingIndex = _items.indexWhere(
      (item) =>
          item.product.id == product.id &&
          item.variantSummary == variantSummary &&
          item.price == (unitPrice ?? product.price),
    );
    if (matchingIndex >= 0) {
      _items[matchingIndex] = _items[matchingIndex].copyWith(
        quantity: _items[matchingIndex].quantity + 1,
      );
    } else {
      _items.add(
        CartItemModel(
          product: product,
          variantSummary: variantSummary,
          unitPrice: unitPrice,
        ),
      );
    }
    notifyListeners();
  }

  void increment(CartItemModel item) {
    final index = _items.indexOf(item);
    if (index >= 0) {
      _items[index] = item.copyWith(quantity: item.quantity + 1);
      notifyListeners();
    }
  }

  void decrement(CartItemModel item) {
    final index = _items.indexOf(item);
    if (index < 0) return;
    if (item.quantity <= 1) {
      _items.removeAt(index);
    } else {
      _items[index] = item.copyWith(quantity: item.quantity - 1);
    }
    notifyListeners();
  }

  void remove(CartItemModel item) {
    _items.remove(item);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}
