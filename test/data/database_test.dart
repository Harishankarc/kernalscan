import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/core/data/database.dart';
import 'package:kernalscan/features/catalog/data/catalog_repository.dart';
import 'package:kernalscan/features/catalog/domain/product.dart';
import 'package:kernalscan/features/history/data/scan_repository.dart';
import 'package:kernalscan/features/history/domain/scan_record.dart';
import 'package:kernalscan/features/scanner/domain/code_format.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('ks_db_'));
  tearDown(() => dir.deleteSync(recursive: true));

  String dbPath() => '${dir.path}${Platform.pathSeparator}kernalscan.db';

  test('scans persist across reopen with exact values', () async {
    var db = await KsDatabase.open(factory: factory, path: dbPath());
    final repo = SqliteScanRepository(db);
    final at = DateTime(2026, 12, 16, 8, 30, 15, 123);
    await repo.insert(
      ScanRecord(
        id: 'a',
        value: '0012345678905',
        format: CodeFormat.ean13,
        scannedAt: at,
        label: 'Shelf B3',
        favorite: true,
      ),
    );
    await repo.insert(
      ScanRecord(
        id: 'b',
        value: '  line1\nline2\t ',
        format: CodeFormat.qr,
        scannedAt: at.add(const Duration(minutes: 1)),
        source: ScanSource.batch,
        quantity: 4,
        batchId: 'batch-1',
      ),
    );
    await db.close();

    db = await KsDatabase.open(factory: factory, path: dbPath());
    final all = await SqliteScanRepository(db).all();
    expect(all.map((r) => r.id), ['b', 'a']); // newest first
    expect(all[1].value, '0012345678905');
    expect(all[1].label, 'Shelf B3');
    expect(all[1].favorite, isTrue);
    expect(all[1].scannedAt, at);
    expect(all[0].value, '  line1\nline2\t ');
    expect(all[0].quantity, 4);
    expect(all[0].source, ScanSource.batch);

    final repo2 = SqliteScanRepository(db);
    await repo2.update(all[1].copyWith(clearLabel: true, favorite: false));
    await repo2.delete('b');
    final after = await repo2.all();
    expect(after.single.label, isNull);
    expect(after.single.favorite, isFalse);
    expect(await repo2.clear(), 1);
    await db.close();
  });

  test('migrates a v1 database to v3 without losing data', () async {
    final v1 = await KsDatabase.open(
      factory: factory,
      path: dbPath(),
      targetVersion: 1,
    );
    await v1.insert('scans', {
      'id': 'old',
      'value': '000123',
      'format': 'code128',
      'scanned_at': DateTime.utc(2025, 1, 2).millisecondsSinceEpoch,
      'favorite': 1,
      'source': 'camera',
    });
    expect(await v1.getVersion(), 1);
    await v1.close();

    final v3 = await KsDatabase.open(factory: factory, path: dbPath());
    expect(await v3.getVersion(), KsDatabase.version);
    final rec = (await SqliteScanRepository(v3).all()).single;
    expect(rec.value, '000123');
    expect(rec.quantity, 1); // default from v2 migration
    expect(rec.batchId, isNull);
    expect(rec.favorite, isTrue);
    // v3 table exists.
    final cat = SqliteCatalogRepository(v3);
    expect(await cat.count(), 0);
    await v3.close();
  });

  test('catalogue upsert, lookup with UPC-A key, search, delete', () async {
    final db = await KsDatabase.open(factory: factory, path: dbPath());
    final cat = SqliteCatalogRepository(db);
    await cat.upsertAll(const [
      Product(barcode: '012345678905', name: 'Green tea', sku: 'T-1'),
      Product(barcode: '4006381333931', name: 'Pen'),
    ]);
    await cat.upsertAll(const [
      Product(barcode: '4006381333931', name: 'Pen, blue'),
    ]);
    expect(await cat.count(), 2);
    final hit = await cat.lookup(
      catalogKeysFor('0012345678905', CodeFormat.ean13),
    );
    expect(hit!.name, 'Green tea');
    expect((await cat.search('blue')).single.barcode, '4006381333931');
    await cat.delete('4006381333931');
    expect(await cat.count(), 1);
    expect(await cat.clear(), 1);
    await db.close();
  });
}
