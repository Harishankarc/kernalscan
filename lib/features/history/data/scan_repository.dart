import 'package:sqflite/sqflite.dart';

import '../../scanner/domain/code_format.dart';
import '../domain/scan_record.dart';

/// Storage for saved scans. The UI depends on this interface only.
abstract interface class ScanRepository {
  Future<List<ScanRecord>> all();
  Future<void> insert(ScanRecord record);
  Future<void> insertAll(List<ScanRecord> records);
  Future<void> update(ScanRecord record);
  Future<void> delete(String id);

  /// Deletes every saved scan; returns how many were removed.
  Future<int> clear();
}

class SqliteScanRepository implements ScanRepository {
  SqliteScanRepository(this._db);
  final Database _db;

  static Map<String, Object?> toRow(ScanRecord r) => {
    'id': r.id,
    'value': r.value,
    'format': r.format.id,
    'scanned_at': r.scannedAt.toUtc().millisecondsSinceEpoch,
    'label': r.label,
    'favorite': r.favorite ? 1 : 0,
    'source': r.source.id,
    'quantity': r.quantity,
    'batch_id': r.batchId,
  };

  static ScanRecord fromRow(Map<String, Object?> m) => ScanRecord(
    id: m['id']! as String,
    value: m['value']! as String,
    format: CodeFormat.fromId(m['format']! as String),
    scannedAt: DateTime.fromMillisecondsSinceEpoch(
      m['scanned_at']! as int,
      isUtc: true,
    ).toLocal(),
    label: m['label'] as String?,
    favorite: (m['favorite'] as int? ?? 0) == 1,
    source: ScanSource.fromId(m['source'] as String? ?? 'camera'),
    quantity: m['quantity'] as int? ?? 1,
    batchId: m['batch_id'] as String?,
  );

  @override
  Future<List<ScanRecord>> all() async {
    final rows = await _db.query('scans', orderBy: 'scanned_at DESC');
    return rows.map(fromRow).toList();
  }

  @override
  Future<void> insert(ScanRecord record) => _db.insert(
    'scans',
    toRow(record),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  @override
  Future<void> insertAll(List<ScanRecord> records) async {
    final b = _db.batch();
    for (final r in records) {
      b.insert('scans', toRow(r), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await b.commit(noResult: true);
  }

  @override
  Future<void> update(ScanRecord record) => _db.update(
    'scans',
    toRow(record),
    where: 'id = ?',
    whereArgs: [record.id],
  );

  @override
  Future<void> delete(String id) =>
      _db.delete('scans', where: 'id = ?', whereArgs: [id]);

  @override
  Future<int> clear() => _db.delete('scans');
}
