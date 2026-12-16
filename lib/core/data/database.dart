import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// The single local SQLite database (scans + product catalogue).
/// Settings live separately in NSUserDefaults (shared_preferences).
///
/// Schema history — every step is a forward-only migration:
///  v1  scans(id, value, format, scanned_at, label, favorite, source)
///  v2  scans.quantity, scans.batch_id, index on scanned_at
///  v3  products(barcode, name, sku, unit, price, imported_at)
abstract final class KsDatabase {
  static const fileName = 'kernalscan.db';
  static const version = 3;

  static Future<Database> open({
    DatabaseFactory? factory,
    String? path,
    int targetVersion = version,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    return f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: targetVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, v) => migrate(db, 0, v),
        onUpgrade: migrate,
      ),
    );
  }

  static Future<void> migrate(Database db, int from, int to) async {
    final batch = db.batch();
    if (from < 1 && to >= 1) {
      batch.execute('''
        CREATE TABLE scans(
          id TEXT PRIMARY KEY,
          value TEXT NOT NULL,
          format TEXT NOT NULL,
          scanned_at INTEGER NOT NULL,
          label TEXT,
          favorite INTEGER NOT NULL DEFAULT 0,
          source TEXT NOT NULL DEFAULT 'camera'
        )''');
    }
    if (from < 2 && to >= 2) {
      batch
        ..execute(
          'ALTER TABLE scans ADD COLUMN quantity INTEGER NOT NULL DEFAULT 1',
        )
        ..execute('ALTER TABLE scans ADD COLUMN batch_id TEXT')
        ..execute(
          'CREATE INDEX IF NOT EXISTS idx_scans_time ON scans(scanned_at DESC)',
        );
    }
    if (from < 3 && to >= 3) {
      batch.execute('''
        CREATE TABLE products(
          barcode TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          sku TEXT,
          unit TEXT,
          price TEXT,
          imported_at INTEGER NOT NULL
        )''');
    }
    await batch.commit(noResult: true);
  }
}
