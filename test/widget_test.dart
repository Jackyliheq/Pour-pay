// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pourpay/models/cart_item_model.dart';
import 'package:pourpay/models/transaction_model.dart';
import 'package:pourpay/data/seed_products.dart';
import 'package:pourpay/main.dart';
import 'package:pourpay/providers/cart_provider.dart';
import 'package:pourpay/providers/product_provider.dart';
import 'package:pourpay/providers/transaction_provider.dart';
import 'package:pourpay/services/pdf_receipt_service.dart';
import 'package:pourpay/screens/checkout_screen.dart';
import 'package:pourpay/widgets/product_card.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test('CartProvider adds and increments matching cart items', () {
    final cart = CartProvider();
    final coffee = seedProducts.first;

    cart.addProduct(
      coffee,
      variantSummary: 'Iced, Regular, Normal Sugar',
      unitPrice: 18000,
    );
    cart.addProduct(
      coffee,
      variantSummary: 'Iced, Regular, Normal Sugar',
      unitPrice: 18000,
    );

    expect(cart.itemCount, 2);
    expect(cart.subtotal, 36000);
    expect(cart.items.single.quantity, 2);
  });

  test('CartProvider removes the last quantity', () {
    final cart = CartProvider();
    cart.addProduct(seedProducts.last);

    cart.decrement(cart.items.single);

    expect(cart.itemCount, 0);
    expect(cart.subtotal, 0);
  });

  test('ProductProvider starts with seed menu content', () {
    final provider = ProductProvider();

    expect(provider.products, seedProducts);
    expect(provider.products, isNotEmpty);
    expect(provider.filteredProducts(category: 'Kopi'), hasLength(4));
    expect(provider.filteredProducts(search: 'croissant'), hasLength(1));
  });

  test('ProductProvider loads the seeded menu from SQLite', () async {
    final provider = ProductProvider();

    await provider.loadProducts();

    expect(provider.isLoading, isFalse);
    expect(provider.hasLoaded, isTrue);
    expect(provider.errorMessage, isEmpty);
    expect(provider.products, hasLength(seedProducts.length));
    expect(provider.filteredProducts(category: 'Kopi'), hasLength(4));
  });

  test(
    'TransactionProvider finishes loading an empty SQLite history',
    () async {
      final provider = TransactionProvider();

      await provider.loadTransactions();

      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, isEmpty);
      expect(provider.transactions, isEmpty);
    },
  );

  test('receipt generation returns a PDF for a saved transaction', () async {
    final transaction = TransactionModel(
      invoiceNo: 'PP-20261206-1234',
      orderType: 'TAKEAWAY',
      customerName: 'Test',
      totalAmount: 18000,
      paymentMethod: 'CASH',
      cashReceived: 20000,
      changeAmount: 2000,
      createdAt: '2026-12-06T01:00:00.000',
      items: [CartItemModel(product: seedProducts.first, quantity: 1)],
    );

    final bytes = await PdfReceiptService.buildReceipt(transaction);

    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  testWidgets('coffee can be added and checkout sees the same cart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, 'Snacks'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Snacks'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductCard), findsNWidgets(2));

    await tester.tap(find.widgetWithText(ChoiceChip, 'Kopi'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductCard), findsNWidgets(4));
    await tester.tap(find.byType(ProductCard).first);
    await tester.pumpAndSettle();

    final addButton = find.textContaining('Tambah ke Pesanan');
    expect(addButton, findsOneWidget);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(find.text('1 item'), findsOneWidget);
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat Pesanan →'));
    await tester.pumpAndSettle();

    expect(find.byType(CheckoutScreen), findsOneWidget);
    expect(find.text('Checkout'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QRIS sandbox success saves only after simulated webhook', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cart = CartProvider()..addProduct(seedProducts.first);
    final transactions = _RecordingTransactionProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CartProvider>.value(value: cart),
          ChangeNotifierProvider<TransactionProvider>.value(
            value: transactions,
          ),
        ],
        child: const MaterialApp(home: CheckoutScreen()),
      ),
    );

    await tester.tap(find.text('QRIS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai Simulasi QRIS'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Provider: Midtrans Sandbox'), findsOneWidget);
    expect(find.text('Midtrans Sandbox'), findsOneWidget);
    expect(find.text('DEMO • BUKAN QR'), findsOneWidget);
    expect(transactions.savedTransactions, isEmpty);

    await tester.tap(find.text('Simulasikan pembayaran berhasil'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(transactions.savedTransactions, hasLength(1));
    expect(transactions.savedTransactions.single.paymentMethod, 'QRIS');
    expect(transactions.savedTransactions.single.totalAmount, 18000);
    expect(find.text('Pembayaran Berhasil'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expired QRIS simulation is not saved and can be retried', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cart = CartProvider()..addProduct(seedProducts.first);
    final transactions = _RecordingTransactionProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CartProvider>.value(value: cart),
          ChangeNotifierProvider<TransactionProvider>.value(
            value: transactions,
          ),
        ],
        child: const MaterialApp(home: CheckoutScreen()),
      ),
    );

    await tester.tap(find.text('QRIS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai Simulasi QRIS'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Simulasikan QRIS kedaluwarsa'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('QRIS Simulasi Kedaluwarsa'), findsOneWidget);
    expect(transactions.savedTransactions, isEmpty);

    await tester.tap(find.text('Buat simulasi QRIS baru'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('DEMO • BUKAN QR'), findsOneWidget);

    await tester.tap(find.byTooltip('Tutup simulasi'));
    await tester.pumpAndSettle();
    expect(transactions.savedTransactions, isEmpty);
    expect(tester.takeException(), isNull);
  });
}

class _RecordingTransactionProvider extends TransactionProvider {
  final savedTransactions = <TransactionModel>[];

  @override
  Future<int> saveTransaction(TransactionModel transaction) async {
    savedTransactions.add(transaction);
    return 1;
  }
}
