import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../database/database_helper.dart';
import '../data/seed_products.dart';
import '../models/product_model.dart';

class ProductProvider extends ChangeNotifier {
  ProductProvider({DatabaseHelper? database})
    : _database = database ?? DatabaseHelper.instance;

  final DatabaseHelper _database;
  List<ProductModel> _products = List<ProductModel>.from(seedProducts);
  bool _isLoading = false;
  bool _hasLoaded = false;
  String _errorMessage = '';
  Future<void>? _loadFuture;

  static const _databaseTimeout = Duration(seconds: 15);

  List<ProductModel> get products => List.unmodifiable(_products);
  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;
  String get errorMessage => _errorMessage;

  List<ProductModel> filteredProducts({
    String search = '',
    String? category,
    bool includeArchived = false,
  }) {
    final normalizedSearch = search.trim().toLowerCase();
    return _products.where((product) {
      if (!includeArchived && product.deletedAt != null) return false;
      final matchesSearch =
          normalizedSearch.isEmpty ||
          product.name.toLowerCase().contains(normalizedSearch);
      final matchesCategory =
          category == null ||
          category == 'Semua' ||
          product.category == category;
      return matchesSearch && matchesCategory;
    }).toList();
  }

  Future<void> loadProducts() {
    return _loadFuture ??= _loadProducts().whenComplete(() {
      _loadFuture = null;
    });
  }

  Future<void> _loadProducts() async {
    _isLoading = true;
    _errorMessage = '';
    notifyListeners();
    try {
      _products = await _database.getProducts().timeout(_databaseTimeout);
      _hasLoaded = true;
    } catch (error, stackTrace) {
      debugPrint('Failed to load products: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Menu gagal dimuat.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addProduct(ProductModel product) async {
    final productWithUuid = product.copyWith(
      clientUuid: product.clientUuid ?? const Uuid().v4(),
    );
    late final int id;
    try {
      id = await _database
          .insertProduct(productWithUuid)
          .timeout(_databaseTimeout);
    } catch (error, stackTrace) {
      debugPrint('Failed to add product: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Menu gagal disimpan.';
      notifyListeners();
      rethrow;
    }
    _products = [
      ..._products,
      productWithUuid.copyWith(
        id: id,
        createdAt: product.createdAt ?? DateTime.now().toIso8601String(),
      ),
    ];
    notifyListeners();
    await _refreshAfterWrite();
  }

  Future<void> updateProduct(ProductModel product) async {
    try {
      final updatedCount = await _database
          .updateProduct(product)
          .timeout(_databaseTimeout);
      if (updatedCount == 0) {
        throw StateError('Menu dengan ID ${product.id} tidak ditemukan.');
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to update product: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Perubahan menu gagal disimpan.';
      notifyListeners();
      rethrow;
    }
    _products = _products
        .map((item) => item.id == product.id ? product : item)
        .toList();
    notifyListeners();
    await _refreshAfterWrite();
  }

  Future<void> toggleAvailability(ProductModel product) async {
    if (product.deletedAt != null) {
      throw StateError('Menu yang diarsipkan tidak dapat mengubah stok.');
    }
    final updatedProduct = product.copyWith(isAvailable: !product.isAvailable);
    try {
      final updatedCount = await _database
          .updateProduct(updatedProduct)
          .timeout(_databaseTimeout);
      if (updatedCount == 0) {
        throw StateError('Menu dengan ID ${product.id} tidak ditemukan.');
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to update product availability: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Status stok gagal diperbarui.';
      notifyListeners();
      rethrow;
    }
    _products = _products
        .map((item) => item.id == product.id ? updatedProduct : item)
        .toList();
    notifyListeners();
    await _refreshAfterWrite();
  }

  Future<void> archiveProduct(ProductModel product) async {
    final id = product.id;
    if (id == null) {
      throw StateError('Menu belum tersimpan.');
    }
    final archivedAt = DateTime.now().toIso8601String();
    try {
      final deletedCount = await _database
          .archiveProduct(id, archivedAt: archivedAt)
          .timeout(_databaseTimeout);
      if (deletedCount == 0) {
        throw StateError('Menu tidak ditemukan atau sudah diarsipkan.');
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to archive product: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Menu gagal diarsipkan.';
      notifyListeners();
      rethrow;
    }
    final archivedProduct = product.copyWith(deletedAt: archivedAt);
    _products = _products
        .map((item) => item.id == id ? archivedProduct : item)
        .toList();
    notifyListeners();
    await _refreshAfterWrite();
  }

  Future<void> restoreProduct(ProductModel product) async {
    final id = product.id;
    if (id == null) {
      throw StateError('Menu belum tersimpan.');
    }
    try {
      final restoredCount = await _database
          .restoreProduct(id)
          .timeout(_databaseTimeout);
      if (restoredCount == 0) {
        throw StateError('Menu tidak ditemukan atau sudah aktif.');
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to restore product: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Menu gagal dipulihkan.';
      notifyListeners();
      rethrow;
    }
    final restoredProduct = product.copyWith(clearDeletedAt: true);
    _products = _products
        .map((item) => item.id == id ? restoredProduct : item)
        .toList();
    notifyListeners();
    await _refreshAfterWrite();
  }

  Future<void> _refreshAfterWrite() async {
    final pendingLoad = _loadFuture;
    if (pendingLoad != null) {
      await pendingLoad;
      if (_errorMessage.isNotEmpty) return;
    }
    await loadProducts();
  }
}
