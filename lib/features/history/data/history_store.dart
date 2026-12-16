import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../scanner/domain/payload.dart';
import '../../settings/data/settings_controller.dart';
import '../domain/scan_record.dart';
import 'scan_repository.dart';

final _rng = Random.secure();

String newId() {
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = List.generate(6, (_) => _rng.nextInt(36).toRadixString(36)).join();
  return '$t$r';
}

/// Whether a new scan may be written without an explicit user action.
bool shouldAutoSave(AppSettings s, String value) {
  if (!s.saveHistory) return false;
  if (s.saveSensitive) return true;
  return !Payload.classify(value).isSensitive;
}

/// In-memory view of saved history, backed by [ScanRepository].
class HistoryStore extends ChangeNotifier {
  HistoryStore(this._repo);

  final ScanRepository _repo;
  List<ScanRecord> _records = const [];
  bool _loaded = false;

  List<ScanRecord> get records => _records;
  bool get loaded => _loaded;

  Future<void> load() async {
    _records = await _repo.all();
    _loaded = true;
    notifyListeners();
  }

  bool contains(String id) => _records.any((r) => r.id == id);

  ScanRecord? byId(String id) {
    for (final r in _records) {
      if (r.id == id) return r;
    }
    return null;
  }

  Future<void> add(ScanRecord r) async {
    await _repo.insert(r);
    _records = [r, ..._records.where((x) => x.id != r.id)];
    _sort();
    notifyListeners();
  }

  Future<void> addAll(List<ScanRecord> rs) async {
    if (rs.isEmpty) return;
    await _repo.insertAll(rs);
    final ids = rs.map((r) => r.id).toSet();
    _records = [...rs, ..._records.where((x) => !ids.contains(x.id))];
    _sort();
    notifyListeners();
  }

  Future<void> update(ScanRecord r) async {
    await _repo.update(r);
    _records = [
      for (final x in _records)
        if (x.id == r.id) r else x,
    ];
    notifyListeners();
  }

  /// Saves or updates (used for explicit Favorite when history is off).
  Future<void> upsert(ScanRecord r) => contains(r.id) ? update(r) : add(r);

  Future<ScanRecord?> remove(String id) async {
    final r = byId(id);
    if (r == null) return null;
    await _repo.delete(id);
    _records = _records.where((x) => x.id != id).toList();
    notifyListeners();
    return r;
  }

  Future<int> clear() async {
    final n = await _repo.clear();
    _records = const [];
    notifyListeners();
    return n;
  }

  void _sort() => _records.sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
}
