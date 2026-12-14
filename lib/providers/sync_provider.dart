import 'dart:async';

import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../models/cart_item_model.dart';
import '../models/product_model.dart';
import '../models/transaction_model.dart';
import '../services/pourpay_api_client.dart';
import 'auth_provider.dart';
import 'product_provider.dart';
import 'transaction_provider.dart';

class SyncProvider extends ChangeNotifier {
  SyncProvider({
    required AuthProvider auth,
    required DatabaseHelper database,
    required TransactionProvider transactions,
    required ProductProvider products,
  }) {
    _auth = auth;
    _database = database;
    _transactions = transactions;
    _products = products;
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  late final AuthProvider _auth;
  late final DatabaseHelper _database;
  late final TransactionProvider _transactions;
  late final ProductProvider _products;
  bool _isSyncing = false;
  int _pendingCount = 0;
  String _errorMessage = '';
  Future<void>? _syncFuture;

  bool get isSyncing => _isSyncing;
  int get pendingCount => _pendingCount;
  String get errorMessage => _errorMessage;

  Future<void> syncPending() {
    if (!_auth.isAuthenticated || _isSyncing) {
      return _syncFuture ?? Future<void>.value();
    }
    return _syncFuture ??= _sync().whenComplete(() => _syncFuture = null);
  }

  Future<void> uploadLocalMenu() async {
    if (!_auth.isAuthenticated || _auth.role != 'owner') {
      throw StateError('Hanya owner yang dapat mengirim menu ke server.');
    }
    final activeSync = _syncFuture;
    if (activeSync != null) await activeSync;
    await _database.queueAllProductsForSync();
    await syncPending();
  }

  Future<void> _sync() async {
    _isSyncing = true;
    _errorMessage = '';
    notifyListeners();
    try {
      final pending = await _database.getPendingTransactionSyncs();
      var pendingPayments = await _database.getPendingQrisTransactions();
      final pendingProducts = await _database.getPendingProductSyncs();
      _pendingCount =
          pending.length + pendingPayments.length + pendingProducts.length;
      var failed = 0;
      for (final queuedProduct in pendingProducts) {
        final product = ProductModel.fromMap(queuedProduct);
        final productId = product.id;
        final operationId = queuedProduct['operation_id']! as String;
        if (productId == null || product.clientUuid == null) continue;
        try {
          await _auth.api.post(
            '/products',
            body: {
              'client_uuid': product.clientUuid,
              'name': product.name,
              'category': product.category,
              'price': product.price,
              'image_ref': product.isAsset ? product.imagePath : '',
              'is_asset': product.isAsset,
              'has_variants': product.hasVariants,
              'is_available': product.isAvailable,
              'deleted_at': product.deletedAt == null
                  ? null
                  : DateTime.parse(product.deletedAt!)
                        .toUtc()
                        .toIso8601String(),
            },
          );
          await _database.markProductSynced(productId, operationId);
          _pendingCount--;
        } on ApiException catch (error) {
          failed++;
          await _database.markProductSyncFailed(productId, operationId);
          debugPrint('Product sync rejected (${error.code}).');
        } catch (error, stackTrace) {
          failed++;
          await _database.markProductSyncFailed(productId, operationId);
          debugPrint('Product sync failed: $error');
          debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
        }
      }
      try {
        final response = await _auth.api.get('/products');
        final remoteProducts = response['products']! as List<Object?>;
        for (final value in remoteProducts) {
          final remote = value! as Map<String, Object?>;
          final isAsset = remote['is_asset'] as bool? ?? true;
          await _database.upsertSyncedProduct(
            ProductModel(
              clientUuid: remote['client_uuid']! as String,
              name: remote['name']! as String,
              category: remote['category']! as String,
              price: remote['price']! as int,
              imagePath: isAsset ? remote['image_ref'] as String? ?? '' : '',
              isAsset: isAsset,
              hasVariants: remote['has_variants'] as bool? ?? true,
              isAvailable: remote['is_available'] as bool? ?? true,
              createdAt: remote['created_at'] as String?,
              deletedAt: remote['deleted_at'] as String?,
            ),
          );
        }
        await _products.loadProducts();
      } on ApiException catch (error) {
        failed++;
        debugPrint('Product download rejected (${error.code}).');
      } catch (error, stackTrace) {
        failed++;
        debugPrint('Product download failed: $error');
        debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
      }
      for (final entry in pending) {
        final operation = entry['operation']! as Map<String, Object?>;
        final transaction = entry['transaction']! as TransactionModel;
        final operationId = operation['operation_id']! as String;
        try {
          await _auth.api.post(
            '/transactions',
            body: _transactionPayload(transaction, operationId),
          );
          await _database.markTransactionSynced(operationId);
          _pendingCount--;
        } on ApiException catch (error) {
          failed++;
          await _database.markTransactionSyncFailed(operationId);
          debugPrint('Transaction sync rejected (${error.code}).');
        } catch (error, stackTrace) {
          failed++;
          await _database.markTransactionSyncFailed(operationId);
          debugPrint('Transaction sync failed: $error');
          debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
        }
      }
      try {
        await _pullRemoteTransactions();
      } on ApiException catch (error) {
        failed++;
        debugPrint('Transaction download rejected (${error.code}).');
      } catch (error, stackTrace) {
        failed++;
        debugPrint('Transaction download failed: $error');
        debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
      }
      pendingPayments = await _database.getPendingQrisTransactions();
      for (final transaction in pendingPayments) {
        final paymentId = transaction.paymentId;
        if (paymentId == null || transaction.id == null) continue;
        try {
          final response = await _auth.api.get('/payments/$paymentId');
          final payment = response['payment']! as Map<String, Object?>;
          final status = payment['status']! as String;
          if (status != transaction.paymentStatus) {
            await _database.updateLocalPaymentStatus(transaction.id!, status);
            if (status != 'pending') _pendingCount--;
          }
        } on ApiException catch (error) {
          failed++;
          debugPrint('QRIS status check rejected (${error.code}).');
        } catch (error, stackTrace) {
          failed++;
          debugPrint('QRIS status check failed: $error');
          debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
        }
      }
      if (pendingPayments.isNotEmpty) {
        await _transactions.loadTransactions();
      }
      final remainingTransactions = await _database
          .getPendingTransactionSyncs();
      final remainingPayments = await _database.getPendingQrisTransactions();
      final remainingProducts = await _database.getPendingProductSyncs();
      _pendingCount =
          remainingTransactions.length +
          remainingPayments.length +
          remainingProducts.length;
      if (failed > 0) {
        _errorMessage =
            'Sinkronisasi gagal untuk $failed operasi. Data lokal tetap aman.';
      }
    } catch (error, stackTrace) {
      debugPrint('Outbox could not be processed: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
      _errorMessage = 'Sinkronisasi gagal. Data lokal tetap tersimpan.';
      _pendingCount = -1;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _pullRemoteTransactions() async {
    final response = await _auth.api.get('/transactions?limit=500');
    final remoteTransactions = response['transactions']! as List<Object?>;
    for (final value in remoteTransactions) {
      final remote = value! as Map<String, Object?>;
      final remoteItems = remote['transaction_items']! as List<Object?>;
      final items = remoteItems.map((value) {
        final item = value! as Map<String, Object?>;
        final price = item['unit_price']! as int;
        return CartItemModel(
          product: ProductModel(
            clientUuid: item['product_id'] as String?,
            name: item['product_name_snapshot']! as String,
            category: 'Kopi',
            price: price,
            imagePath: '',
          ),
          quantity: item['quantity']! as int,
          variantSummary: item['variant_summary'] as String? ?? '',
          unitPrice: price,
        );
      }).toList();
      final paymentRecords = remote['payments'];
      final payment = paymentRecords is List<Object?>
          ? paymentRecords.isEmpty
                ? null
                : paymentRecords.first! as Map<String, Object?>
          : paymentRecords as Map<String, Object?>?;
      final createdAt = remote['created_at']! as String;
      await _database.upsertSyncedTransaction(
        TransactionModel(
          clientUuid: remote['client_uuid']! as String,
          paymentId: payment?['id'] as String?,
          invoiceNo: remote['invoice_no']! as String,
          orderType: remote['order_type']! as String,
          customerName: remote['customer_name'] as String? ?? '',
          customerAge: remote['customer_age'] as int?,
          tableNumber: remote['table_number'] as String? ?? '',
          totalAmount: remote['total_amount']! as int,
          paymentMethod: remote['payment_method']! as String,
          paymentStatus: remote['payment_status']! as String,
          cashReceived: remote['cash_received'] as int? ?? 0,
          changeAmount: remote['change_amount'] as int? ?? 0,
          cashierName: remote['cashier_name_snapshot'] as String? ?? '',
          syncStatus: 'SYNCED',
          createdAt: createdAt,
          items: items,
        ),
      );
    }
    if (remoteTransactions.isNotEmpty) {
      await _transactions.loadTransactions();
    }
  }

  Map<String, Object?> _transactionPayload(
    TransactionModel transaction,
    String operationId,
  ) {
    final localCashierName = transaction.cashierName;
    final cashierId = _auth.role == 'cashier' ? _auth.cashierId : null;
    return {
      'operation_id': operationId,
      'client_uuid': transaction.clientUuid,
      'invoice_no': transaction.invoiceNo,
      'order_type': transaction.orderType,
      'customer_name': transaction.customerName,
      'customer_age': transaction.customerAge,
      'table_number': transaction.tableNumber,
      'total_amount': transaction.totalAmount,
      'payment_method': 'CASH',
      'cash_received': transaction.cashReceived,
      'change_amount': transaction.changeAmount,
      'cashier_id': cashierId,
      'cashier_name': _auth.role == 'owner' ? localCashierName : '',
      'created_at': DateTime.parse(transaction.createdAt)
          .toUtc()
          .toIso8601String(),
      'items': transaction.items
          .map(
            (item) => {
              'product_id': null,
              'product_name': item.product.name,
              'variant_summary': item.variantSummary,
              'unit_price': item.price,
              'quantity': item.quantity,
            },
          )
          .toList(),
    };
  }

  void _onAuthChanged() {
    if (_auth.isAuthenticated) unawaited(syncPending());
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
