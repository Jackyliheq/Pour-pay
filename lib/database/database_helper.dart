import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import '../data/seed_products.dart';
import '../models/cart_item_model.dart';
import '../models/product_model.dart';
import '../models/transaction_model.dart';

class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();
  static Future<Database>? _databaseFuture;
  static const _databaseOpenTimeout = Duration(seconds: 15);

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
        options: OpenDatabaseOptions(version: 1, onCreate: _onCreate),
      );
      await db.execute('PRAGMA foreign_keys = ON');
      return db;
    }

    final databasePath = await getDatabasesPath();
    final dbPath = path.join(databasePath, 'pourpay.db');
    final db = await openDatabase(dbPath, version: 1, onCreate: _onCreate);
    await db.execute('PRAGMA foreign_keys = ON');
    return db;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        price INTEGER NOT NULL,
        image_path TEXT NOT NULL,
        is_asset INTEGER DEFAULT 1,
        has_variants INTEGER DEFAULT 1,
        is_available INTEGER DEFAULT 1,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_no TEXT UNIQUE,
        order_type TEXT,
        customer_name TEXT,
        total_amount INTEGER,
        payment_method TEXT,
        cash_received INTEGER,
        change_amount INTEGER,
        sync_status TEXT DEFAULT 'PENDING',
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
        unit_price INTEGER,
        qty INTEGER,
        subtotal INTEGER,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id)
          ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_product_category ON products(category)');
    await db.execute(
      'CREATE INDEX idx_transaction_created ON transactions(created_at)',
    );

    for (final product in seedProducts) {
      await db.insert(
        'products',
        {...product.toMap(), 'created_at': DateTime.now().toIso8601String()}
          ..remove('id'),
      );
    }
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
    return db.insert(
      'products',
      {
        ...product.toMap(),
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

  Future<int> deleteProduct(int id) async {
    final db = await database;
    return db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> saveTransaction(TransactionModel transaction) async {
    final db = await database;
    return db.transaction((txn) async {
      final transactionId = await txn.insert(
        'transactions',
        transaction.toMap()..remove('id'),
      );
      for (final item in transaction.items) {
        await txn.insert('transaction_items', item.toMap(transactionId));
      }
      return transactionId;
    });
  }

  Future<List<TransactionModel>> getTransactions({String search = ''}) async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      where: search.isEmpty
          ? null
          : 'invoice_no LIKE ? OR customer_name LIKE ?',
      whereArgs: search.isEmpty ? null : ['%$search%', '%$search%'],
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
