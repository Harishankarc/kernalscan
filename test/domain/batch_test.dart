import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/features/batch/domain/batch_session.dart';
import 'package:kernalscan/features/batch/domain/presence_tracker.dart';
import 'package:kernalscan/features/scanner/domain/code_format.dart';

void main() {
  final t0 = DateTime(2026, 12, 16, 9);

  group('PresenceTracker (duplicate suppression)', () {
    test('a code held still for 5 s adds exactly one unit', () {
      final tr = PresenceTracker();
      var units = 0;
      // Detections every 150 ms, like mobile_scanner `normal` mode.
      for (var ms = 0; ms <= 5000; ms += 150) {
        if (tr.arrival('A', t0.add(Duration(milliseconds: ms)))) units++;
      }
      expect(units, 1);
    });

    test('jittery detection (gaps < 2 s) still counts once', () {
      final tr = PresenceTracker();
      var units = 0;
      for (final ms in [0, 150, 900, 2500, 4400, 5000]) {
        if (tr.arrival('A', t0.add(Duration(milliseconds: ms)))) units++;
      }
      expect(units, 1);
    });

    test('re-arms only after the code was gone ≥ 2 s and returns', () {
      final tr = PresenceTracker();
      expect(tr.arrival('A', t0), isTrue);
      expect(
        tr.arrival('A', t0.add(const Duration(milliseconds: 300))),
        isFalse,
      );
      // Removed; no detections for 2.5 s; shown again.
      expect(
        tr.arrival('A', t0.add(const Duration(milliseconds: 2800))),
        isTrue,
      );
    });

    test(
      'a cooldown alone does not re-arm: continuous presence never re-counts',
      () {
        final tr = PresenceTracker();
        var units = 0;
        for (var ms = 0; ms <= 60000; ms += 250) {
          if (tr.arrival('A', t0.add(Duration(milliseconds: ms)))) units++;
        }
        expect(units, 1);
      },
    );

    test('time paused (sheet/background) is not absence', () {
      final tr = PresenceTracker();
      expect(tr.arrival('A', t0), isTrue);
      // Camera paused for 10 s, then resumes with the code still in view.
      final resume = t0.add(const Duration(seconds: 10));
      tr.cameraResumed(resume);
      expect(
        tr.arrival('A', resume.add(const Duration(milliseconds: 100))),
        isFalse,
      );
    });

    test('different items count consecutively without delay', () {
      final tr = PresenceTracker();
      expect(tr.arrival('A', t0), isTrue);
      expect(
        tr.arrival('B', t0.add(const Duration(milliseconds: 100))),
        isTrue,
      );
      expect(
        tr.arrival('C', t0.add(const Duration(milliseconds: 200))),
        isTrue,
      );
    });

    test('observe keeps a counted neighbour present but never counts', () {
      final tr = PresenceTracker();
      tr.observe('N', t0);
      expect(tr.isTracking('N'), isFalse);
      expect(tr.arrival('A', t0), isTrue);
      tr.observe('A', t0.add(const Duration(seconds: 1, milliseconds: 900)));
      expect(tr.arrival('A', t0.add(const Duration(seconds: 3))), isFalse);
    });
  });

  group('BatchSession edits and undo', () {
    test('groups by exact format + value and totals', () {
      final b = BatchSession();
      b.recordScan('0001', CodeFormat.code128, t0);
      b.recordScan('0001', CodeFormat.code128, t0);
      b.recordScan('0001', CodeFormat.ean13, t0); // same digits, other format
      b.recordScan('1', CodeFormat.code128, t0); // leading zeros matter
      expect(b.uniqueCount, 3);
      expect(b.totalUnits, 4);
      expect(b.lines.first.quantity, 2);
      expect(b.latest!.value, '1');
    });

    test('ignore policy keeps quantity at 1', () {
      final b = BatchSession(policy: DuplicatePolicy.ignore);
      b.recordScan('A', CodeFormat.qr, t0);
      final e = b.recordScan('A', CodeFormat.qr, t0);
      expect(e.kind, BatchEventKind.ignored);
      expect(b.totalUnits, 1);
    });

    test('increment / decrement / set / label / remove are all undoable', () {
      final b = BatchSession();
      b.recordScan('A', CodeFormat.qr, t0);
      final k = b.lines.single.key;
      b.increment(k);
      expect(b.totalUnits, 2);
      b.decrement(k);
      b.decrement(k); // never below 1
      expect(b.totalUnits, 1);
      b.setQuantity(k, 12);
      b.setLabel(k, 'Shelf B3');
      b.remove(k);
      expect(b.isEmpty, isTrue);

      expect(b.undo(), isTrue); // remove
      expect(b.lines.single.label, 'Shelf B3');
      expect(b.undo(), isTrue); // label
      expect(b.lines.single.label, isNull);
      expect(b.undo(), isTrue); // set 12
      expect(b.totalUnits, 1);
      b.undo(); // decrement
      b.undo(); // increment
      expect(b.totalUnits, 1);
      expect(b.undo(), isTrue); // the scan itself
      expect(b.isEmpty, isTrue);
      expect(b.undo(), isFalse);
    });

    test('whitespace-only label clears it; invalid quantities ignored', () {
      final b = BatchSession();
      b.recordScan('A', CodeFormat.qr, t0);
      final k = b.lines.single.key;
      b.setLabel(k, '   ');
      expect(b.lines.single.label, isNull);
      b.setQuantity(k, 0);
      b.setQuantity(k, -3);
      expect(b.lines.single.quantity, 1);
      expect(b.canUndo, isTrue); // only the scan
    });
  });
}
