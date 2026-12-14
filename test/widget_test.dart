// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pourpay/data/seed_products.dart';
import 'package:pourpay/database/database_helper.dart';
import 'package:pourpay/models/cart_item_model.dart';
import 'package:pourpay/models/product_model.dart';
import 'package:pourpay/main.dart';
import 'package:pourpay/providers/cart_provider.dart';
import 'package:pourpay/providers/auth_provider.dart';
import 'package:pourpay/providers/cashier_provider.dart';
import 'package:pourpay/providers/product_provider.dart';
import 'package:pourpay/providers/transaction_provider.dart';
import 'package:pourpay/providers/sync_provider.dart';
import 'package:pourpay/models/transaction_model.dart';
import 'package:pourpay/screens/checkout_screen.dart';
import 'package:pourpay/screens/receipt_success_screen.dart';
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
    expect(
      provider.products.map((product) => product.name),
      containsAll(seedProducts.map((product) => product.name)),
    );
    expect(
      provider
          .filteredProducts(category: 'Kopi')
          .map((product) => product.name),
      containsAll(
        seedProducts
            .where((product) => product.category == 'Kopi')
            .map((product) => product.name),
      ),
    );
  });

  test(
    'SQLite v6 migrates stable IDs, payment status and sync outboxes',
    () async {
      final database = DatabaseHelper.instance;
      final db = await database.database;

      expect(await db.getVersion(), 6);
      final productColumns = await db.rawQuery('PRAGMA table_info(products)');
      final transactionColumns = await db.rawQuery(
        'PRAGMA table_info(transactions)',
      );
      final indexes = await db.rawQuery('PRAGMA index_list(transactions)');

      expect(
        productColumns.map((column) => column['name']),
        contains('deleted_at'),
      );
      expect(
        transactionColumns.map((column) => column['name']),
        contains('table_number'),
      );
      expect(
        transactionColumns.map((column) => column['name']),
        containsAll(['client_uuid', 'sync_operation_id', 'payment_status']),
      );
      expect(await db.rawQuery('PRAGMA table_info(sync_outbox)'), isNotEmpty);
      expect(
        await db.rawQuery('PRAGMA table_info(product_sync_outbox)'),
        isNotEmpty,
      );
      expect(
        indexes.map((index) => index['name']),
        contains('idx_transaction_cashier_created'),
      );
    },
  );

  test('TransactionProvider loads SQLite history successfully', () async {
    final provider = TransactionProvider();

    await provider.loadTransactions();

    expect(provider.isLoading, isFalse);
    expect(provider.errorMessage, isEmpty);
  });

  test('cash transactions receive a durable idempotent outbox entry', () async {
    final database = DatabaseHelper.instance;
    await database.database;
    final invoice = 'OUTBOX-${DateTime.now().microsecondsSinceEpoch}';
    final id = await database.saveTransaction(
      TransactionModel(
        invoiceNo: invoice,
        orderType: 'TAKEAWAY',
        totalAmount: 18000,
        paymentMethod: 'CASH',
        cashReceived: 20000,
        changeAmount: 2000,
        createdAt: DateTime.now().toIso8601String(),
        items: [
          CartItemModel(
            product: ProductModel(
              name: 'Kopi Outbox',
              category: 'Kopi',
              price: 18000,
              imagePath: '',
            ),
          ),
        ],
      ),
    );
    final pending = await database.getPendingTransactionSyncs();
    final entry = pending.singleWhere(
      (row) => (row['transaction']! as TransactionModel).id == id,
    );
    final transaction = entry['transaction']! as TransactionModel;
    final operation = entry['operation']! as Map<String, Object?>;
    expect(transaction.clientUuid, isNotEmpty);
    expect(transaction.syncOperationId, operation['operation_id']);
    expect(operation.keys, isNot(contains('payload_json')));

    await database.markTransactionSynced(operation['operation_id']! as String);
    final saved = (await database.getTransactions(search: invoice)).single;
    expect(saved.syncStatus, 'SYNCED');
    expect(
      (await database.getPendingTransactionSyncs()).where(
        (row) => (row['transaction']! as TransactionModel).id == id,
      ),
      isEmpty,
    );
  });

  test('menu mutations are queued with a stable product UUID', () async {
    final provider = ProductProvider();
    await provider.loadProducts();
    final name = 'Menu Sync ${DateTime.now().microsecondsSinceEpoch}';
    await provider.addProduct(
      ProductModel(
        name: name,
        category: 'Kopi',
        price: 18000,
        imagePath: 'assets/images/kopi_susu_aren.jpg',
      ),
    );
    final product = provider.products.singleWhere((item) => item.name == name);
    final pending = await DatabaseHelper.instance.getPendingProductSyncs();
    final operation = pending.singleWhere(
      (row) => row['client_uuid'] == product.clientUuid,
    );

    expect(product.clientUuid, isNotEmpty);
    expect(operation['operation_id'], isNotEmpty);
    expect(operation.containsKey('image_path'), isTrue);
    expect(operation.containsKey('payload_json'), isFalse);
  });

  test(
    'remote transactions upsert idempotently without entering the outbox',
    () async {
      final database = DatabaseHelper.instance;
      await database.database;
      final invoice = 'REMOTE-${DateTime.now().microsecondsSinceEpoch}';
      final remote = TransactionModel(
        clientUuid: '123e4567-e89b-42d3-a456-426614174000',
        invoiceNo: invoice,
        orderType: 'TAKEAWAY',
        totalAmount: 18000,
        paymentMethod: 'CASH',
        paymentStatus: 'paid',
        cashReceived: 18000,
        createdAt: DateTime.now().toUtc().toIso8601String(),
        syncStatus: 'SYNCED',
        items: [
          CartItemModel(
            product: ProductModel(
              name: 'Remote Kopi',
              category: 'Kopi',
              price: 18000,
              imagePath: '',
            ),
          ),
        ],
      );

      await database.upsertSyncedTransaction(remote);
      await database.upsertSyncedTransaction(remote);

      final saved = await database.getTransactions(search: invoice);
      expect(saved, hasLength(1));
      expect(saved.single.syncStatus, 'SYNCED');
      final pending = await database.getPendingTransactionSyncs();
      expect(
        pending.where(
          (entry) =>
              (entry['transaction']! as TransactionModel).clientUuid ==
              remote.clientUuid,
        ),
        isEmpty,
      );
    },
  );

  test(
    'pending QRIS is excluded from revenue until backend marks it paid',
    () async {
      final database = DatabaseHelper.instance;
      await database.database;
      final provider = TransactionProvider(database: database);
      await provider.loadTransactions();
      final previousQrisRevenue = provider.todayQris;
      final invoice = 'QRIS-PENDING-${DateTime.now().microsecondsSinceEpoch}';
      final id = await database.saveTransaction(
        TransactionModel(
          invoiceNo: invoice,
          orderType: 'TAKEAWAY',
          totalAmount: 18000,
          paymentMethod: 'QRIS',
          paymentStatus: 'pending',
          paymentId: '00000000-0000-4000-8000-000000000001',
          syncStatus: 'SYNCED',
          createdAt: DateTime.now().toIso8601String(),
          items: [
            CartItemModel(
              product: ProductModel(
                name: 'Kopi QRIS',
                category: 'Kopi',
                price: 18000,
                imagePath: '',
              ),
            ),
          ],
        ),
      );

      await provider.loadTransactions();
      expect(provider.todayQris, previousQrisRevenue);
      await provider.updateLocalPaymentStatus(id, 'paid');
      expect(provider.todayQris, previousQrisRevenue + 18000);
    },
  );

  test('CashierProvider persists the selected profile in SQLite', () async {
    final provider = CashierProvider();
    await provider.loadCashiers();
    final previousCashier = provider.activeCashier!;

    final newName = 'Kasir ${DateTime.now().microsecondsSinceEpoch}';
    await provider.addCashier(newName);
    expect(provider.activeCashier?.name, newName);

    final reloadedProvider = CashierProvider();
    await reloadedProvider.loadCashiers();
    expect(reloadedProvider.activeCashier?.name, newName);
    expect(
      reloadedProvider.cashiers.map((cashier) => cashier.name),
      contains(newName),
    );
    await reloadedProvider.selectCashier(previousCashier.id!);
  });

  test(
    'customer name and age are cleared after the retention period',
    () async {
      final database = DatabaseHelper.instance;
      await database.database;
      final invoice = 'RETENTION-${DateTime.now().microsecondsSinceEpoch}';
      await database.saveTransaction(
        TransactionModel(
          invoiceNo: invoice,
          orderType: 'TAKEAWAY',
          customerName: 'Nama Pelanggan Lama',
          tableNumber: '12',
          customerAge: 42,
          totalAmount: 18000,
          paymentMethod: 'CASH',
          cashReceived: 18000,
          createdAt: '2025-12-05T10:00:00.000',
          items: [
            CartItemModel(
              product: ProductModel(
                name: 'Kopi Retensi',
                category: 'Kopi',
                price: 18000,
                imagePath: '',
              ),
            ),
          ],
        ),
      );

      await database.purgeExpiredCustomerNames(now: DateTime(2026, 12, 6));
      final retainedSale = (await database.getTransactions(search: invoice))
          .single;

      expect(retainedSale.customerName, isEmpty);
      expect(retainedSale.customerAge, isNull);
      expect(retainedSale.tableNumber, '12');
      expect(retainedSale.totalAmount, 18000);
    },
  );

  test('product archive preserves the row and can be restored', () async {
    final provider = ProductProvider();
    await provider.loadProducts();
    final productName = 'Menu Arsip ${DateTime.now().microsecondsSinceEpoch}';
    await provider.addProduct(
      ProductModel(
        name: productName,
        category: 'Test Arsip',
        price: 18000,
        imagePath: '',
      ),
    );
    final product = provider.products.singleWhere(
      (item) => item.name == productName,
    );
    final db = await DatabaseHelper.instance.database;
    addTearDown(
      () => db.delete('products', where: 'id = ?', whereArgs: [product.id]),
    );

    await provider.archiveProduct(product);
    expect(provider.filteredProducts(search: productName), isEmpty);
    expect(
      provider
          .filteredProducts(search: productName, includeArchived: true)
          .single
          .deletedAt,
      isNotNull,
    );

    final archivedProduct = provider.products.singleWhere(
      (item) => item.name == productName,
    );
    await provider.restoreProduct(archivedProduct);
    expect(provider.filteredProducts(search: productName), hasLength(1));
    expect(
      provider.filteredProducts(search: productName).single.deletedAt,
      isNull,
    );
  });

  test('database rejects invalid age and transaction totals', () async {
    final database = DatabaseHelper.instance;
    await database.database;
    final item = CartItemModel(
      product: ProductModel(
        name: 'Validasi',
        category: 'Kopi',
        price: 18000,
        imagePath: '',
      ),
    );
    final invalidAge = TransactionModel(
      invoiceNo: 'INVALID-AGE-${DateTime.now().microsecondsSinceEpoch}',
      orderType: 'TAKEAWAY',
      customerName: 'Dina',
      customerAge: 121,
      totalAmount: 18000,
      paymentMethod: 'CASH',
      cashReceived: 18000,
      createdAt: DateTime.now().toIso8601String(),
      items: [item],
    );
    final invalidTotal = TransactionModel(
      invoiceNo: 'INVALID-TOTAL-${DateTime.now().microsecondsSinceEpoch}',
      orderType: 'TAKEAWAY',
      totalAmount: 20000,
      paymentMethod: 'CASH',
      cashReceived: 20000,
      createdAt: DateTime.now().toIso8601String(),
      items: [item],
    );

    await expectLater(
      database.saveTransaction(invalidAge),
      throwsArgumentError,
    );
    await expectLater(
      database.saveTransaction(invalidTotal),
      throwsArgumentError,
    );
    expect(
      await database.getTransactions(search: invalidAge.invoiceNo),
      isEmpty,
    );
    expect(
      await database.getTransactions(search: invalidTotal.invoiceNo),
      isEmpty,
    );
  });

  testWidgets('cashier profile can be added from the top-right switcher', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('cashier-profile-switcher')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tambah profil kasir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah profil kasir'));
    await tester.pumpAndSettle();
    final newCashierName =
        'Kasir Shift ${DateTime.now().microsecondsSinceEpoch}';
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      newCashierName,
    );
    await tester.tap(find.text('Simpan & gunakan'));
    await tester.pump(const Duration(milliseconds: 500));

    final switcher = tester.widget<PopupMenuButton<String>>(
      find.byKey(const Key('cashier-profile-switcher')),
    );
    expect(switcher.tooltip, contains(newCashierName));
    expect(find.textContaining('Kasir: $newCashierName'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cashier-profile-switcher')));
    await tester.pumpAndSettle();
    expect(find.text(newCashierName), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkout validates and saves optional customer age', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cart = CartProvider()..addProduct(seedProducts.first);
    final cashiers = CashierProvider();
    await cashiers.loadCashiers();
    final transactions = _CapturingTransactionProvider();
    final auth = AuthProvider(backendEnabled: false);
    final sync = SyncProvider(
      auth: auth,
      database: DatabaseHelper.instance,
      transactions: transactions,
      products: ProductProvider(),
    );
    addTearDown(auth.dispose);
    addTearDown(sync.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<CartProvider>.value(value: cart),
          ChangeNotifierProvider<CashierProvider>.value(value: cashiers),
          ChangeNotifierProvider<TransactionProvider>.value(
            value: transactions,
          ),
          ChangeNotifierProvider<SyncProvider>.value(value: sync),
        ],
        child: const MaterialApp(home: CheckoutScreen()),
      ),
    );

    await tester.tap(find.text('Dine-In'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(0), 'Dina');
    await tester.enterText(
      find.byKey(const ValueKey('table-number-field')),
      '12',
    );
    await tester.enterText(
      find.byKey(const ValueKey('customer-age-field')),
      '121',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('customer-age-field')))
          .controller!
          .text,
      '121',
    );
    await tester.tap(find.text('Uang Pas'));
    await tester.pump();
    expect(find.text('Nominal belum cukup'), findsNothing);
    await tester.tap(find.text('Bayar'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(transactions.savedTransaction, isNull);
    expect(find.byType(SnackBar), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('customer-age-field')),
      '32',
    );
    await tester.tap(find.text('Bayar'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(transactions.savedTransaction?.customerName, 'Dina');
    expect(transactions.savedTransaction?.tableNumber, '12');
    expect(transactions.savedTransaction?.customerAge, 32);
    expect(transactions.savedTransaction?.cashierName, isNotEmpty);
    await tester.pumpWidget(
      MaterialApp(
        home: ReceiptSuccessScreen(transaction: transactions.savedTransaction!),
      ),
    );
    expect(find.text('32 tahun'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(tester.takeException(), isNull);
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

    await tester.tap(find.widgetWithText(ChoiceChip, 'Kopi'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductCard).evaluate().length, greaterThanOrEqualTo(4));
    await tester.tap(find.byType(ProductCard).first);
    await tester.pumpAndSettle();

    final addButton = find.textContaining('Tambah ke Pesanan');
    expect(addButton, findsOneWidget);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(find.text('1 item'), findsOneWidget);
    expect(find.textContaining('ditambahkan'), findsOneWidget);
    expect(
      tester
          .widget<PopupMenuButton<String>>(
            find.byKey(const Key('cashier-profile-switcher')),
          )
          .enabled,
      isFalse,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.textContaining('ditambahkan'), findsNothing);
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
}

class _CapturingTransactionProvider extends TransactionProvider {
  TransactionModel? savedTransaction;

  @override
  Future<int> saveTransaction(TransactionModel transaction) async {
    savedTransaction = transaction;
    return 1;
  }
}
