import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../models/transaction_model.dart';

class TransactionProvider extends ChangeNotifier {
  TransactionProvider({DatabaseHelper? database})
    : _database = database ?? DatabaseHelper.instance;

  final DatabaseHelper _database;
  List<TransactionModel> _transactions = [];
  bool _isLoading = false;
  String _errorMessage = '';
  Future<void>? _loadFuture;

  static const _databaseTimeout = Duration(seconds: 15);

  List<TransactionModel> get transactions =>
      List<TransactionModel>.unmodifiable(_transactions);
  bool get isLoading => _isLoading;
  String get errorMessage => _errorMessage;

  Future<void> loadTransactions() {
    return _loadFuture ??= _loadTransactions().whenComplete(() {
      _loadFuture = null;
    });
  }

  Future<void> _loadTransactions() async {
    _errorMessage = '';
    _isLoading = true;
    notifyListeners();
    try {
      _transactions = await _database.getTransactions().timeout(
        _databaseTimeout,
      );
    } catch (error, stackTrace) {
      debugPrint('Failed to load transactions: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Riwayat gagal dimuat. Periksa koneksi database.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<int> saveTransaction(TransactionModel transaction) async {
    final id = await _database
        .saveTransaction(transaction)
        .timeout(_databaseTimeout);
    await loadTransactions();
    return id;
  }

  Future<void> updateLocalPaymentStatus(int id, String status) async {
    await _database.updateLocalPaymentStatus(id, status);
    await loadTransactions();
  }

  int get todayRevenue {
    final today = DateTime.now();
    final prefix =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    return _transactions
        .where(
          (transaction) =>
              transaction.createdAt.startsWith(prefix) &&
              transaction.paymentStatus == 'paid',
        )
        .fold(0, (sum, transaction) => sum + transaction.totalAmount);
  }

  int get todayCash {
    final today = DateTime.now();
    final prefix =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    return _transactions
        .where(
          (transaction) =>
              transaction.createdAt.startsWith(prefix) &&
              transaction.paymentMethod == 'CASH' &&
              transaction.paymentStatus == 'paid',
        )
        .fold(0, (sum, transaction) => sum + transaction.totalAmount);
  }

  int get todayQris {
    final today = DateTime.now();
    final prefix =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    return _transactions
        .where(
          (transaction) =>
              transaction.createdAt.startsWith(prefix) &&
              transaction.paymentMethod == 'QRIS' &&
              transaction.paymentStatus == 'paid',
        )
        .fold(0, (sum, transaction) => sum + transaction.totalAmount);
  }
}
