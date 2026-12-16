import 'package:flutter/foundation.dart';

import '../../history/data/history_store.dart';
import '../../history/domain/scan_record.dart';
import '../../scanner/domain/code_format.dart';
import '../../scanner/domain/selection.dart';
import '../domain/batch_session.dart';
import '../domain/presence_tracker.dart';

/// The live batch: turns camera frames into counted units.
class BatchController extends ChangeNotifier {
  BatchController({
    DuplicatePolicy policy = DuplicatePolicy.countQuantity,
    PresenceTracker? tracker,
    DateTime Function()? clock,
  }) : now = clock ?? DateTime.now,
       tracker = tracker ?? PresenceTracker(),
       session = BatchSession(policy: policy);

  final PresenceTracker tracker;
  final DateTime Function() now;
  BatchSession session;
  String _id = newId();
  String get id => _id;

  /// Count every code inside the guide, not just the nearest one.
  bool countAllInView = false;

  /// Most recent ignored repeat (for a short "already in batch" hint).
  BatchLine? lastIgnored;

  set policy(DuplicatePolicy p) => session.policy = p;

  /// Processes one live frame. Returns the events that added units.
  List<BatchEvent> onFrame(
    List<PlacedCode> inGuide,
    Selection sel,
    DateTime now,
  ) {
    final events = <BatchEvent>[];
    List<PlacedCode> toCount;
    switch (sel) {
      case NoSelection():
        return events;
      case AmbiguousSelection(:final candidates):
        if (!countAllInView) {
          for (final c in candidates) {
            tracker.observe(c.code.key, now);
          }
          return events;
        }
        toCount = candidates;
      case ClearSelection(:final code, :final others):
        if (countAllInView) {
          toCount = [code, ...others];
        } else {
          for (final o in others) {
            tracker.observe(o.code.key, now);
          }
          toCount = [code];
        }
    }
    for (final p in toCount) {
      if (!tracker.arrival(p.code.key, now)) continue;
      final e = session.recordScan(p.code.value, p.code.format, now);
      if (e.kind == BatchEventKind.ignored) {
        lastIgnored = e.line;
      } else {
        events.add(e);
      }
    }
    if (events.isNotEmpty || lastIgnored != null) notifyListeners();
    return events;
  }

  /// Codes added from an imported image (explicit action: always counted).
  List<BatchEvent> addExplicit(List<(String, CodeFormat)> codes, DateTime now) {
    final events = [for (final (v, f) in codes) session.recordScan(v, f, now)];
    notifyListeners();
    return events;
  }

  void cameraResumed(DateTime now) => tracker.cameraResumed(now);

  void increment(String key) {
    session.increment(key, at: now());
    notifyListeners();
  }

  void decrement(String key) {
    session.decrement(key);
    notifyListeners();
  }

  void setQuantity(String key, int q) {
    session.setQuantity(key, q);
    notifyListeners();
  }

  void setLabel(String key, String? label) {
    session.setLabel(key, label);
    notifyListeners();
  }

  void remove(String key) {
    session.remove(key);
    notifyListeners();
  }

  bool undo() {
    final ok = session.undo();
    if (ok) notifyListeners();
    return ok;
  }

  List<ScanRecord> toRecords() => [
    for (final l in session.lines)
      ScanRecord(
        id: newId(),
        value: l.value,
        format: l.format,
        scannedAt: l.firstScannedAt,
        label: l.label,
        source: ScanSource.batch,
        quantity: l.quantity,
        batchId: _id,
      ),
  ];

  /// Ends the batch (after saving or discarding).
  void reset() {
    session = BatchSession(policy: session.policy);
    tracker.reset();
    lastIgnored = null;
    _id = newId();
    notifyListeners();
  }
}
