import 'package:flutter/foundation.dart';

import '../services/pourpay_api_client.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({required this.backendEnabled, PourPayApiClient? api})
    : _api = api ?? PourPayApiClient();

  final bool backendEnabled;
  final PourPayApiClient _api;
  bool _isLoading = false;
  bool _isAuthenticated = false;
  bool _offlineAccess = false;
  String _email = '';
  String _role = '';
  String? _cashierId;
  String? _cashierName;
  String _userId = '';
  String _errorMessage = '';

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _isAuthenticated;
  bool get canUseLocalApp =>
      !backendEnabled || _isAuthenticated || _offlineAccess;
  String get email => _email;
  String get role => _role;
  String? get cashierId => _cashierId;
  String? get cashierName => _cashierName;
  String get userId => _userId;
  PourPayApiClient get api => _api;
  String get errorMessage => _errorMessage;

  Future<void> initialize() async {
    if (!backendEnabled) return;
    _isLoading = true;
    notifyListeners();
    try {
      final response = await _api.get('/auth/me');
      _setUser(response['user']);
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        _isAuthenticated = false;
      } else {
        _offlineAccess = true;
      }
    } catch (error, stackTrace) {
      debugPrint('Backend session could not be checked: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
      _offlineAccess = true;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signIn(String email, String password) async {
    _isLoading = true;
    _errorMessage = '';
    notifyListeners();
    try {
      final response = await _api.post(
        '/auth/login',
        body: {'email': email.trim(), 'password': password},
      );
      _setUser(response['user']);
      _offlineAccess = false;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      rethrow;
    } catch (error, stackTrace) {
      debugPrint('Sign-in request failed: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
      _errorMessage = 'Tidak dapat terhubung. Periksa jaringan lalu coba lagi.';
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _isLoading = true;
    _errorMessage = '';
    notifyListeners();
    try {
      await _api.post('/auth/logout');
      _isAuthenticated = false;
      _email = '';
      _role = '';
      _cashierId = null;
      _cashierName = null;
      _userId = '';
      _offlineAccess = false;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void continueOffline() {
    _offlineAccess = true;
    _errorMessage = '';
    notifyListeners();
  }

  void _setUser(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Respons profil akun tidak valid.');
    }
    _email = value['email'] as String? ?? '';
    _role = value['role'] as String? ?? '';
    _cashierId = value['cashier_id'] as String?;
    _cashierName = value['cashier_name'] as String?;
    _userId = value['id'] as String? ?? '';
    _isAuthenticated = _role == 'owner' || _role == 'cashier';
    if (!_isAuthenticated) {
      throw const FormatException('Akun tidak memiliki akses PourPay.');
    }
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }
}
