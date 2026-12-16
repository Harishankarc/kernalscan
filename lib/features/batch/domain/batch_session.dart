import '../../scanner/domain/code_format.dart';

/// What to do when a code that is already in the batch arrives again.
enum DuplicatePolicy {
  countQuantity('count', 'Add to quantity'),
  ignore('ignore', 'Ignore repeats');

  const DuplicatePolicy(this.id, this.label);
  final String id;
  final String label;
  static DuplicatePolicy fromId(String? id) =>
      values.firstWhere((p) => p.id == id, orElse: () => countQuantity);
}

class BatchLine {
  const BatchLine({
    required this.value,
    required this.format,
    required this.quantity,
    required this.firstScannedAt,
    required this.lastScannedAt,
    this.label,
  });

  final String value;
  final CodeFormat format;
  final int quantity;
  final DateTime firstScannedAt;
  final DateTime lastScannedAt;
  final String? label;

  String get key => '${format.id}\u0000$value';

  BatchLine copyWith({
    int? quantity,
    DateTime? lastScannedAt,
    String? label,
    bool clearLabel = false,
  }) => BatchLine(
    value: value,
    format: format,
    quantity: quantity ?? this.quantity,
    firstScannedAt: firstScannedAt,
    lastScannedAt: lastScannedAt ?? this.lastScannedAt,
    label: clearLabel ? null : (label ?? this.label),
  );
}

enum BatchEventKind { added, incremented, ignored }

class BatchEvent {
  const BatchEvent(this.kind, this.line);
  final BatchEventKind kind;
  final BatchLine line;
}

/// An in-memory batch: lines grouped by exact format + value, with undo.
///
/// Every mutation snapshots the previous state, so [undo] reverts scans,
/// quantity edits, label edits and deletions alike.
class BatchSession {
  BatchSession({this.policy = DuplicatePolicy.countQuantity, DateTime? started})
    : startedAt = started ?? DateTime.now();

  DuplicatePolicy policy;
  final DateTime startedAt;

  List<BatchLine> _lines = const [];
  String? _latestKey;
  final List<(List<BatchLine>, String?, String)> _undo = [];
  static const _undoLimit = 200;

  /// Lines in first-scanned order.
  List<BatchLine> get lines => _lines;
  bool get isEmpty => _lines.isEmpty;
  int get uniqueCount => _lines.length;
  int get totalUnits => _lines.fold(0, (s, l) => s + l.quantity);
  bool get canUndo => _undo.isNotEmpty;
  String? get undoDescription => _undo.isEmpty ? null : _undo.last.$3;

  BatchLine? get latest {
    final k = _latestKey;
    if (k == null) return null;
    for (final l in _lines) {
      if (l.key == k) return l;
    }
    return null;
  }

  BatchLine? lineFor(String key) {
    for (final l in _lines) {
      if (l.key == key) return l;
    }
    return null;
  }

  void _snapshot(String description) {
    _undo.add((_lines, _latestKey, description));
    if (_undo.length > _undoLimit) _undo.removeAt(0);
  }

  /// A code arrived from the scanner (already de-duplicated by presence).
  BatchEvent recordScan(String value, CodeFormat format, DateTime at) {
    final key = '${format.id}\u0000$value';
    final existing = lineFor(key);
    if (existing != null && policy == DuplicatePolicy.ignore) {
      return BatchEvent(BatchEventKind.ignored, existing);
    }
    _snapshot('Undo scan');
    if (existing == null) {
      final line = BatchLine(
        value: value,
        format: format,
        quantity: 1,
        firstScannedAt: at,
        lastScannedAt: at,
      );
      _lines = [..._lines, line];
      _latestKey = key;
      return BatchEvent(BatchEventKind.added, line);
    }
    final updated = existing.copyWith(
      quantity: existing.quantity + 1,
      lastScannedAt: at,
    );
    _replace(updated);
    _latestKey = key;
    return BatchEvent(BatchEventKind.incremented, updated);
  }

  /// Explicit "+1 / Add again".
  void increment(String key, {DateTime? at}) {
    final l = lineFor(key);
    if (l == null) return;
    _snapshot('Undo +1');
    _replace(l.copyWith(quantity: l.quantity + 1, lastScannedAt: at));
    _latestKey = key;
  }

  /// Removes one unit; never goes below 1 (use [remove] to delete).
  void decrement(String key) {
    final l = lineFor(key);
    if (l == null || l.quantity <= 1) return;
    _snapshot('Undo −1');
    _replace(l.copyWith(quantity: l.quantity - 1));
  }

  void setQuantity(String key, int quantity) {
    final l = lineFor(key);
    if (l == null || quantity < 1 || quantity == l.quantity) return;
    _snapshot('Undo quantity change');
    _replace(l.copyWith(quantity: quantity));
  }

  void setLabel(String key, String? label) {
    final l = lineFor(key);
    if (l == null) return;
    final clean = (label == null || label.trim().isEmpty) ? null : label;
    if (clean == l.label) return;
    _snapshot('Undo label');
    _replace(l.copyWith(label: clean, clearLabel: clean == null));
  }

  void remove(String key) {
    if (lineFor(key) == null) return;
    _snapshot('Undo delete');
    _lines = _lines.where((l) => l.key != key).toList(growable: false);
    if (_latestKey == key) {
      _latestKey = _lines.isEmpty ? null : _lines.last.key;
    }
  }

  bool undo() {
    if (_undo.isEmpty) return false;
    final (lines, latest, _) = _undo.removeLast();
    _lines = lines;
    _latestKey = latest;
    return true;
  }

  void clear() {
    _lines = const [];
    _latestKey = null;
    _undo.clear();
  }

  void _replace(BatchLine updated) {
    _lines = [
      for (final l in _lines)
        if (l.key == updated.key) updated else l,
    ];
  }
}
