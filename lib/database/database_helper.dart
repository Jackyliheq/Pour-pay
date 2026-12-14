import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:uuid/uuid.dart';

import '../data/seed_products.dart';
import '../models/cart_item_model.dart';
import '../models/cashier_model.dart';
import '../models/product_model.dart';
import '../models/transaction_model.dart';

class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();
  static Future<Database>? _databaseFuture;
  static const _databaseOpenTimeout = Duration(seconds: 15);
  static const _databaseVersion = 6;
  static const _uuid = Uuid();

  Future<Database> get database async {
    final pending = _databaseFuture ??= _initDatabase();
    try {
      return await pending.timeout(_databaseOpenTimeout);
    } catch (_) {
      if (identical(_databaseFuture, pending)) {
        _databaseFuture = null;
      }
      rethrow;
    }
  }

  Future<Database> _initDatabase() async {
    if (kIsWeb) {
      final db = await databaseFactoryFfiWeb.openDatabase(
        'pourpay.db',
        options: OpenDatabaseOptions(
          version: _databaseVersion,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
      await db.execute('PRAGMA foreign_keys = ON');
      await _purgeExpiredCustomerNames(db);
      return db;
    }

    final databasePath = await getDatabasesPath();
    final dbPath = path.join(databasePath, 'pourpay.db');
    final db = await openDatabase(
      dbPath,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    await db.execute('PRAGMA foreign_keys = ON');
    await _purgeExpiredCustomerNames(db);
    return db;
  }

  Future<int> purgeExpiredCustomerNames({DateTime? now}) async {
    final db = await database;
    return _purgeExpiredCustomerNames(db, now: now);
  }

  Future<int> _purgeExpiredCustomerNames(DatabaseExecutor db, {DateTime? now}) {
    final cutoff = (now ?? DateTime.now())
        .subtract(const Duration(days: 365))
        .toIso8601String();
    return db.update(
      'transactions',
      {'customer_name': '', 'customer_age': null},
      where: "(customer_name != '' OR customer_age IS NOT NULL) AND created_at < ?",
      whereArgs: [cutoff],
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_uuid TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        price INTEGER NOT NULL,
        image_path TEXT NOT NULL,
        is_asset INTEGER DEFAULT 1,
        has_variants INTEGER DEFAULT 1,
        is_available INTEGER DEFAULT 1,
        created_at TEXT,
        deleted_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_no TEXT UNIQUE,
        order_type TEXT,
        customer_name TEXT,
        table_number TEXT NOT NULL DEFAULT '',
        customer_age INTEGER,
        total_amount INTEGER,
        payment_method TEXT,
        cash_received INTEGER,
        change_amount INTEGER,
        cashier_id INTEGER REFERENCES cashiers(id) ON DELETE SET NULL,
        cashier_name TEXT NOT NULL DEFAULT '',
        sync_status TEXT DEFAULT 'LOCAL',
        client_uuid TEXT NOT NULL UNIQUE,
        sync_operation_id TEXT,
        payment_id TEXT,
        payment_status TEXT NOT NULL DEFAULT 'paid',
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE transaction_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        transaction_id INTEGER,
        product_id INTEGER,
        product_name TEXT,
        variant_summary TEXT,
        unit_price INTEGER NOT NULL CHECK (unit_price >= 0),
        qty INTEGER NOT NULL CHECK (qty > 0),
        subtotal INTEGER NOT NULL CHECK (subtotal = unit_price * qty),
        FOREIGN KEY (transaction_id) REFERENCES transactions(id)
          ON DELETE CASCADE
      )
    ''');
    await _createCashierTables(db);
    await _createIndexesAndTriggers(db);

    for (final product in seedProducts) {
      await db.insert(
        'products',
        {
          ...product.toMap(),
          'client_uuid': _uuid.v4(),
          'created_at': DateTime.now().toIso8601String(),
        }..remove('id'),
      );
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createCashierTables(db);
      await db.execute(
        'ALTER TABLE transactions ADD COLUMN cashier_id INTEGER '
        'REFERENCES cashiers(id) ON DELETE SET NULL',
      );
      await db.execute(
        "ALTER TABLE transactions ADD COLUMN cashier_name TEXT NOT NULL DEFAULT ''",
      );
    }
    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE transactions ADD COLUMN customer_age INTEGER',
      );
    }
    if (oldVersion < 4) {
      await db.execute('ALTER TABLE products ADD COLUMN deleted_at TEXT');
      await db.execute(
        "ALTER TABLE transactions ADD COLUMN table_number TEXT NOT NULL DEFAULT ''",
      );
    }
    if (oldVersion < 5) {
      await db.execute('ALTER TABLE products ADD COLUMN client_uuid TEXT');
      await db.execute('ALTER TABLE transactions ADD COLUMN client_uuid TEXT');
      await db.execute(
        'ALTER TABLE transactions ADD COLUMN sync_operation_id TEXT',
      );
      await db.execute('ALTER TABLE transactions ADD COLUMN payment_id TEXT');
      await db.execute(
        "ALTER TABLE transactions ADD COLUMN payment_status TEXT NOT NULL DEFAULT 'paid'",
      );
      final products = await db.query('products', columns: ['id']);
      for (final product in products) {
        await db.update(
          'products',
          {'client_uuid': _uuid.v4()},
          where: 'id = ?',
          whereArgs: [product['id']],
        );
      }
      final transactions = await db.query('transactions', columns: ['id']);
      for (final transaction in transactions) {
        await db.update(
          'transactions',
          {'client_uuid': _uuid.v4()},
          where: 'id = ?',
          whereArgs: [transaction['id']],
        );
      }
      await db.execute(
        'CREATE UNIQUE INDEX idx_product_client_uuid ON products(client_uuid)',
      );
      await db.execute(
        'CREATE UNIQUE INDEX idx_transaction_client_uuid '
        'ON transactions(client_uuid)',
      );
    }
    await _createIndexesAndTriggers(db);
  }

  Future<void> _createIndexesAndTriggers(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_product_category ON products(category)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_product_category_available '
      'ON products(category, is_available, deleted_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transaction_created '
      'ON transactions(created_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transaction_cashier_created '
      'ON transactions(cashier_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transaction_items_transaction '
      'ON transaction_items(transaction_id)',
    );
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS validate_customer_age_insert
      BEFORE INSERT ON transactions
      WHEN NEW.customer_age IS NOT NULL AND (
        typeof(NEW.customer_age) != 'integer' OR
        NEW.customer_age < 1 OR NEW.customer_age > 120
      )
      BEGIN
        SELECT RAISE(ABORT, 'customer_age must be an integer from 1 to 120');
      END
    ''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS validate_customer_age_update
      BEFORE UPDATE OF customer_age ON transactions
      WHEN NEW.customer_age IS NOT NULL AND (
        typeof(NEW.customer_age) != 'integer' OR
        NEW.customer_age < 1 OR NEW.customer_age > 120
      )
      BEGIN
        SELECT RAISE(ABORT, 'customer_age must be an integer from 1 to 120');
      END
    ''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS validate_transaction_item_insert
      BEFORE INSERT ON transaction_items
      WHEN typeof(NEW.unit_price) != 'integer' OR NEW.unit_price < 0 OR
        typeof(NEW.qty) != 'integer' OR NEW.qty <= 0 OR
        typeof(NEW.subtotal) != 'integer' OR
        NEW.subtotal != NEW.unit_price * NEW.qty
      BEGIN
        SELECT RAISE(ABORT, 'invalid transaction item amount or quantity');
      END
    ''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS validate_transaction_item_update
      BEFORE UPDATE OF unit_price, qty, subtotal ON transaction_items
      WHEN typeof(NEW.unit_price) != 'integer' OR NEW.unit_price < 0 OR
        typeof(NEW.qty) != 'integer' OR NEW.qty <= 0 OR
        typeof(NEW.subtotal) != 'integer' OR
        NEW.subtotal != NEW.unit_price * NEW.qty
      BEGIN
        SELECT RAISE(ABORT, 'invalid transaction item amount or quantity');
      END
    ''');
  }

  Future<void> _createCashierTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE cashiers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX idx_cashier_name ON cashiers(name COLLATE NOCASE)',
    );
    await db.execute('''
      CREATE TABLE app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT NOT NULL
      )
    ''');
    final defaultCashierId = await db.insert('cashiers', {
      'name': 'Kasir 1',
      'created_at': DateTime.now().toIso8601String(),
    });
    await db.insert('app_settings', {
      'setting_key': 'active_cashier_id',
      'setting_value': defaultCashierId.toString(),
    });
  }

  Future<List<CashierModel>> getCashiers() async {
    final db = await database;
    final rows = await db.query('cashiers', orderBy: 'name COLLATE NOCASE');
    return rows.map(CashierModel.fromMap).toList();
  }

  Future<int?> getActiveCashierId() async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: ['active_cashier_id'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return int.tryParse(rows.single['setting_value'] as String);
  }

  Future<void> setActiveCashier(int cashierId) async {
    final db = await database;
    final rows = await db.query(
      'cashiers',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [cashierId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Profil kasir tidak ditemukan.');
    }
    await db.insert('app_settings', {
      'setting_key': 'active_cashier_id',
      'setting_value': cashierId.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<CashierModel> addCashierAndActivate(String name) async {
    final db = await database;
    return db.transaction((txn) async {
      final createdAt = DateTime.now().toIso8601String();
      final id = await txn.insert('cashiers', {
        'name': name,
        'created_at': createdAt,
      });
      await txn.insert('app_settings', {
        'setting_key': 'active_cashier_id',
        'setting_value': id.toString(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return CashierModel(id: id, name: name, createdAt: createdAt);
    });
  }

  Future<List<ProductModel>> getProducts({
    String search = '',
    String? category,
  }) async {
    final db = await database;
    final conditions = <String>[];
    final arguments = <Object>[];

    if (search.isNotEmpty) {
      conditions.add('name LIKE ?');
      arguments.add('%$search%');
    }
    if (category != null && category != 'Semua') {
      conditions.add('category = ?');
      arguments.add(category);
    }

    final where = conditions.isEmpty ? null : conditions.join(' AND ');
    final rows = await db.query(
      'products',
      where: where,
      whereArgs: arguments,
      orderBy: 'created_at DESC',
    );
    return rows.map(ProductModel.fromMap).toList();
  }

  Future<int> insertProduct(ProductModel product) async {
    final db = await database;
    final clientUuid = product.clientUuid ?? _uuid.v4();
    return db.insert(
      'products',
      {
        ...product.toMap(),
        'client_uuid': clientUuid,
        'created_at': product.createdAt ?? DateTime.now().toIso8601String(),
      }..remove('id'),
    );
  }

  Future<int> updateProduct(ProductModel product) async {
    final db = await database;
    return db.update(
      'products',
      product.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [product.id],
    );
  }

  Future<int> archiveProduct(int id, {required String archivedAt}) async {
    final db = await database;
    return db.update(
      'products',
      {'deleted_at': archivedAt},
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
  }

  Future<int> restoreProduct(int id) async {
    final db = await database;
    return db.update(
      'products',
      {'deleted_at': null},
      where: 'id = ? AND deleted_at IS NOT NULL',
      whereArgs: [id],
    );
  }

  Future<int> saveTransaction(TransactionModel transaction) async {
    _validateTransaction(transaction);
    final db = await database;
    return db.transaction((txn) async {
      final clientUuid = transaction.clientUuid ?? _uuid.v4();
      final transactionId = await txn.insert(
        'transactions',
        {
          ...transaction.toMap(),
          'client_uuid': clientUuid,
          'sync_operation_id': null,
          'sync_status': 'LOCAL',
        }..remove('id'),
      );
      for (final item in transaction.items) {
        await txn.insert('transaction_items', item.toMap(transactionId));
      }
      return transactionId;
    });
  }

  void _validateTransaction(TransactionModel transaction) {
    if (transaction.invoiceNo.trim().isEmpty) {
      throw ArgumentError('Nomor invoice wajib diisi.');
    }
    if (transaction.customerAge != null &&
        (transaction.customerAge! < 1 || transaction.customerAge! > 120)) {
      throw ArgumentError('Umur pelanggan harus 1 sampai 120 tahun.');
    }
    if (transaction.customerAge != null &&
        transaction.customerName.trim().isEmpty) {
      throw ArgumentError('Umur pelanggan harus disertai nama pelanggan.');
    }
    if (transaction.items.isEmpty) {
      throw ArgumentError('Transaksi harus memiliki minimal satu item.');
    }

    var itemsTotal = 0;
    for (final item in transaction.items) {
      if (item.quantity <= 0 || item.price < 0) {
        throw ArgumentError('Jumlah dan harga item tidak valid.');
      }
      itemsTotal += item.subtotal;
    }
    if (itemsTotal != transaction.totalAmount) {
      throw ArgumentError('Total transaksi tidak sesuai dengan subtotal item.');
    }
    if (transaction.totalAmount <= 0) {
      throw ArgumentError('Total transaksi harus lebih dari nol.');
    }
    if (transaction.paymentMethod == 'CASH') {
      if (transaction.cashReceived < transaction.totalAmount ||
          transaction.changeAmount !=
              transaction.cashReceived - transaction.totalAmount) {
        throw ArgumentError('Nominal tunai atau kembalian tidak valid.');
      }
    } else {
      throw ArgumentError('Metode pembayaran tidak dikenal.');
    }
  }

  Future<List<TransactionModel>> getTransactions({String search = ''}) async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      where: search.isEmpty
          ? null
          : 'invoice_no LIKE ? OR customer_name LIKE ? OR table_number LIKE ?',
      whereArgs: search.isEmpty
          ? null
          : ['%$search%', '%$search%', '%$search%'],
      orderBy: 'created_at DESC',
    );

    final transactions = <TransactionModel>[];
    for (final row in rows) {
      final transactionId = row['id'] as int;
      final itemRows = await db.query(
        'transaction_items',
        where: 'transaction_id = ?',
        whereArgs: [transactionId],
      );
      transactions.add(
        TransactionModel.fromMap(
          row,
          items: itemRows.map(CartItemModel.fromTransactionMap).toList(),
        ),
      );
    }
    return transactions;
  }
}
