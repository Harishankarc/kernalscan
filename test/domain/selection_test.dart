import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/features/scanner/domain/code_format.dart';
import 'package:kernalscan/features/scanner/domain/detected_code.dart';
import 'package:kernalscan/features/scanner/domain/selection.dart';

DetectedCode code(String v, Offset c, {Size image = const Size(1000, 2000)}) =>
    DetectedCode(
      value: v,
      format: CodeFormat.code128,
      imageSize: image,
      corners: [
        c + const Offset(-50, -20),
        c + const Offset(50, -20),
        c + const Offset(50, 20),
        c + const Offset(-50, 20),
      ],
    );

void main() {
  const view = Size(400, 800);

  test('BoxFit.cover transform matches the preview (centre crop)', () {
    // 1000×2000 image into 400×800: exact 0.4 scale, no crop.
    const t = PreviewTransform(imageSize: Size(1000, 2000), viewSize: view);
    expect(t.toView(const Offset(500, 1000)), const Offset(200, 400));
    // 1080×1920 into 400×800: scale = max(0.370, 0.4167) = 0.4167, crop x.
    const t2 = PreviewTransform(imageSize: Size(1080, 1920), viewSize: view);
    final p = t2.toView(const Offset(540, 960));
    expect(p.dx, closeTo(200, 0.001));
    expect(p.dy, closeTo(400, 0.001));
    final left = t2.toView(Offset.zero);
    expect(left.dx, lessThan(0)); // cropped off the left edge
    expect(
      t2.toImage(t2.toView(const Offset(100, 200))).dx,
      closeTo(100, 1e-9),
    );
  });

  test('picks the code nearest the guide centre', () {
    final guide = Rect.fromCenter(
      center: const Offset(200, 400),
      width: 320,
      height: 220,
    );
    final placed = placeCodes([
      code('far', const Offset(250, 900)), // view (100, 360)
      code('near', const Offset(520, 1010)), // view (208, 404)
    ], view);
    final s = selectCode(placed, guide);
    expect(s, isA<ClearSelection>());
    expect((s as ClearSelection).code.code.value, 'near');
    expect(s.others.single.code.value, 'far');
  });

  test('codes outside the guide and empty reads are ignored', () {
    final guide = Rect.fromCenter(
      center: const Offset(200, 400),
      width: 320,
      height: 220,
    );
    final placed = placeCodes([
      code('outside', const Offset(500, 150)), // view y 60
      code('', const Offset(500, 1000)),
    ], view);
    expect(selectCode(placed, guide), isA<NoSelection>());
  });

  test('two codes about equally close are ambiguous → picker', () {
    final guide = Rect.fromCenter(
      center: const Offset(200, 400),
      width: 320,
      height: 220,
    );
    final placed = placeCodes([
      code('A', const Offset(400, 1000)), // view (160, 400)
      code('B', const Offset(600, 1000)), // view (240, 400)
    ], view);
    final s = selectCode(placed, guide);
    expect(s, isA<AmbiguousSelection>());
    expect(
      (s as AmbiguousSelection).candidates.map((c) => c.code.value),
      containsAll(['A', 'B']),
    );
  });

  test('duplicate reads of the same value collapse', () {
    final guide = Rect.fromCenter(
      center: const Offset(200, 400),
      width: 320,
      height: 220,
    );
    final placed = placeCodes([
      code('same', const Offset(400, 1000)),
      code('same', const Offset(600, 1000)),
    ], view);
    expect(selectCode(placed, guide), isA<ClearSelection>());
  });

  test('tap hit-test is at least 44 pt', () {
    final p = placeCodes([code('x', const Offset(500, 1000))], view).single;
    expect(p.hitTest(const Offset(200, 400)), isTrue);
    expect(p.hitTest(const Offset(200, 420)), isTrue); // within padded target
    expect(p.hitTest(const Offset(200, 470)), isFalse);
  });
}
