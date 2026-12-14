import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:pourpay/providers/cart_provider.dart';
import 'package:pourpay/providers/cashier_provider.dart';
import 'package:pourpay/providers/product_provider.dart';
import 'package:pourpay/providers/transaction_provider.dart';
import 'package:pourpay/screens/main_navigation_screen.dart';
import 'package:pourpay/core/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => ProductProvider()..loadProducts(),
        ),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(
          create: (_) => CashierProvider()..loadCashiers(),
        ),
        ChangeNotifierProvider(create: (_) => TransactionProvider()),
      ],
      child: MaterialApp(
        title: 'PourPay',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const MainNavigationScreen(),
      ),
    );
  }
}
