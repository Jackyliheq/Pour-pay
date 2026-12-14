import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:pourpay/providers/cart_provider.dart';
import 'package:pourpay/providers/auth_provider.dart';
import 'package:pourpay/providers/cashier_provider.dart';
import 'package:pourpay/providers/product_provider.dart';
import 'package:pourpay/providers/sync_provider.dart';
import 'package:pourpay/providers/transaction_provider.dart';
import 'package:pourpay/database/database_helper.dart';
import 'package:pourpay/screens/main_navigation_screen.dart';
import 'package:pourpay/core/app_theme.dart';
import 'package:pourpay/widgets/app_auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  runApp(const MyApp(backendEnabled: bool.fromEnvironment('BACKEND_ENABLED')));
}

class MyApp extends StatelessWidget {
  const MyApp({this.backendEnabled = false, super.key});

  final bool backendEnabled;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) =>
              AuthProvider(backendEnabled: backendEnabled)..initialize(),
        ),
        ChangeNotifierProvider(
          create: (_) => ProductProvider()..loadProducts(),
        ),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(
          create: (_) => CashierProvider()..loadCashiers(),
        ),
        ChangeNotifierProvider(create: (_) => TransactionProvider()),
        ChangeNotifierProvider(
          create: (context) => SyncProvider(
            auth: context.read<AuthProvider>(),
            database: DatabaseHelper.instance,
            transactions: context.read<TransactionProvider>(),
            products: context.read<ProductProvider>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: 'PourPay',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const AppAuthGate(child: MainNavigationScreen()),
      ),
    );
  }
}
