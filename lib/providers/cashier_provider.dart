import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../models/cashier_model.dart';

class CashierProvider extends ChangeNotifier {
  CashierProvider({DatabaseHelper? database})
    : _database = database ?? DatabaseHelper.instance;

  final DatabaseHelper _database;
  List<CashierModel> _cashiers = [];
  CashierModel? _activeCashier;
  bool _isLoading = false;
  String _errorMessage = '';
  Future<void>? _loadFuture;

  List<CashierModel> get cashiers => List.unmodifiable(_cashiers);
  CashierModel? get activeCashier => _activeCashier;
  bool get isLoading => _isLoading;
  String get errorMessage => _errorMessage;

  Future<void> loadCashiers() {
    return _loadFuture ??= _load().whenComplete(() {
      _loadFuture = null;
    });
  }

  Future<void> _load() async {
    _isLoading = true;
    _errorMessage = '';
    notifyListeners();
    try {
      _cashiers = await _database.getCashiers();
      if (_cashiers.isEmpty) {
        final cashier = await _database.addCashierAndActivate('Kasir 1');
        _cashiers = [cashier];
        _activeCashier = cashier;
      } else {
        final activeId = await _database.getActiveCashierId();
        _activeCashier = _cashierById(activeId) ?? _cashiers.first;
        if (_activeCashier!.id != activeId) {
          await _database.setActiveCashier(_activeCashier!.id!);
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to load cashier profiles: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Profil kasir gagal dimuat.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> selectCashier(int id) async {
    final cashier = _cashierById(id);
    if (cashier == null) {
      throw StateError('Profil kasir tidak ditemukan.');
    }
    try {
      await _database.setActiveCashier(id);
    } catch (error, stackTrace) {
      debugPrint('Failed to select cashier: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Pergantian kasir gagal disimpan.';
      notifyListeners();
      rethrow;
    }
    _activeCashier = cashier;
    _errorMessage = '';
    notifyListeners();
  }

  Future<void> addCashier(String name) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw const FormatException('Masukkan nama kasir.');
    }
    if (normalizedName.length > 40) {
      throw const FormatException('Nama kasir maksimal 40 karakter.');
    }
    if (_cashiers.any(
      (cashier) => cashier.name.toLowerCase() == normalizedName.toLowerCase(),
    )) {
      throw const FormatException('Nama kasir tersebut sudah digunakan.');
    }

    try {
      final cashier = await _database.addCashierAndActivate(normalizedName);
      _cashiers = [..._cashiers, cashier];
      _activeCashier = cashier;
      _errorMessage = '';
      notifyListeners();
    } catch (error, stackTrace) {
      debugPrint('Failed to add cashier profile: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      _errorMessage = 'Profil kasir gagal disimpan.';
      notifyListeners();
      rethrow;
    }
  }

  CashierModel? _cashierById(int? id) {
    if (id == null) return null;
    for (final cashier in _cashiers) {
      if (cashier.id == id) return cashier;
    }
    return null;
  }
}
