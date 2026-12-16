import 'package:sqflite/sqflite.dart';

import '../domain/product.dart';

abstract interface class CatalogRepository {
  Future<int> count();

  /// First product matching any of [keys], in order.
  Future<Product?> lookup(List<String> keys);
  Future<List<Product>> search(String query, {int limit = 100});

  /// Adds or replaces products by barcode. Returns rows written.
  Future<int> upsertAll(List<Product> products);
  Future<void> delete(String barcode);
  Future<int> clear();
}

class SqliteCatalogRepository implements CatalogRepository {
  SqliteCatalogRepository(this._db);
  final Database _db;

  static Product _fromRow(Map<String, Object?> m) => Product(
    barcode: m['barcode']! as String,
    name: m['name']! as String,
    sku: m['sku'] as String?,
    unit: m['unit'] as String?,
    price: m['price'] as String?,
  );

  @override
  Future<int> count() async =>
      Sqflite.firstIntValue(
        await _db.rawQuery('SELECT COUNT(*) FROM products'),
      ) ??
      0;

  @override
  Future<Product?> lookup(List<String> keys) async {
    for (final k in keys) {
      final rows = await _db.query(
        'products',
        where: 'barcode = ?',
        whereArgs: [k],
        limit: 1,
      );
      if (rows.isNotEmpty) return _fromRow(rows.first);
    }
    return null;
  }

  @override
  Future<List<Product>> search(String query, {int limit = 100}) async {
    final q = query.trim();
    final rows = q.isEmpty
        ? await _db.query(
            'products',
            orderBy: 'name COLLATE NOCASE',
            limit: limit,
          )
        : await _db.query(
            'products',
            where: 'barcode LIKE ? OR name LIKE ? OR sku LIKE ?',
            whereArgs: ['%$q%', '%$q%', '%$q%'],
            orderBy: 'name COLLATE NOCASE',
            limit: limit,
          );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<int> upsertAll(List<Product> products) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      final b = txn.batch();
      for (final p in products) {
        b.insert('products', {
          'barcode': p.barcode,
          'name': p.name,
          'sku': p.sku,
          'unit': p.unit,
          'price': p.price,
          'imported_at': now,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await b.commit(noResult: true);
    });
    return products.length;
  }

  @override
  Future<void> delete(String barcode) =>
      _db.delete('products', where: 'barcode = ?', whereArgs: [barcode]);

  @override
  Future<int> clear() => _db.delete('products');
}
