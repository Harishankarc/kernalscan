import 'dart:math' as math;
import 'dart:ui';

import 'detected_code.dart';

/// Maps camera-image pixel coordinates to preview-widget coordinates.
///
/// Mirrors what mobile_scanner draws: the preview texture is centred and
/// scaled with `BoxFit.cover` inside the widget (see the plugin's
/// `ScanWindowUtils.calculateScanWindowRelativeToTextureInPercentage`).
class PreviewTransform {
  const PreviewTransform({required this.imageSize, required this.viewSize});

  final Size imageSize;
  final Size viewSize;

  bool get isValid =>
      imageSize.width > 0 &&
      imageSize.height > 0 &&
      viewSize.width > 0 &&
      viewSize.height > 0;

  double get scale => math.max(
    viewSize.width / imageSize.width,
    viewSize.height / imageSize.height,
  );

  Offset get origin => Offset(
    (viewSize.width - imageSize.width * scale) / 2,
    (viewSize.height - imageSize.height * scale) / 2,
  );

  Offset toView(Offset imagePoint) => origin + imagePoint * scale;

  /// Inverse of [toView]; used to express the guide in image space.
  Offset toImage(Offset viewPoint) => (viewPoint - origin) / scale;
}

/// A detected code placed on screen.
class PlacedCode {
  const PlacedCode(this.code, this.outline);
  final DetectedCode code;

  /// Corner polygon in view coordinates (empty if the decoder gave none).
  final List<Offset> outline;

  Offset? get center {
    if (outline.isEmpty) return null;
    var x = 0.0, y = 0.0;
    for (final p in outline) {
      x += p.dx;
      y += p.dy;
    }
    return Offset(x / outline.length, y / outline.length);
  }

  Rect? get bounds {
    if (outline.isEmpty) return null;
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final p in outline) {
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      r = math.max(r, p.dx);
      b = math.max(b, p.dy);
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  /// Generous hit test for tap-to-select (at least 44 pt around the code).
  bool hitTest(Offset p) {
    final b = bounds;
    if (b == null) return false;
    final pad = math.max(0.0, (44 - math.min(b.width, b.height)) / 2);
    return b.inflate(pad).contains(p);
  }
}

List<PlacedCode> placeCodes(List<DetectedCode> codes, Size viewSize) {
  return [
    for (final c in codes)
      if (!c.isEmptyRead)
        PlacedCode(
          c,
          PreviewTransform(imageSize: c.imageSize, viewSize: viewSize).isValid
              ? [
                  for (final p in c.corners)
                    PreviewTransform(
                      imageSize: c.imageSize,
                      viewSize: viewSize,
                    ).toView(p),
                ]
              : const [],
        ),
  ];
}

/// Outcome of choosing which code in a frame the user meant.
sealed class Selection {
  const Selection();
}

class NoSelection extends Selection {
  const NoSelection();
}

class ClearSelection extends Selection {
  const ClearSelection(this.code, {required this.others});
  final PlacedCode code;

  /// Other distinct codes that were also inside the guide.
  final List<PlacedCode> others;
}

class AmbiguousSelection extends Selection {
  const AmbiguousSelection(this.candidates);

  /// Distinct codes, nearest to the guide centre first.
  final List<PlacedCode> candidates;
}

/// Picks the code nearest the centre of [guide].
///
/// Only codes whose centre lies inside the guide count. Duplicate reads of
/// the same format+value collapse to the nearest. When the two nearest
/// distinct codes are about equally close the choice is ambiguous and the
/// caller should offer a picker. Codes without geometry (rare; some image
/// imports) are only auto-selected when they are the only code.
Selection selectCode(List<PlacedCode> placed, Rect guide) {
  final byKey = <String, PlacedCode>{};
  final unplaced = <String, PlacedCode>{};
  final centre = guide.center;
  double dist(PlacedCode p) => (p.center! - centre).distance;

  for (final p in placed) {
    if (p.code.isEmptyRead) continue;
    final c = p.center;
    if (c == null) {
      unplaced.putIfAbsent(p.code.key, () => p);
      continue;
    }
    if (!guide.inflate(8).contains(c)) continue;
    final existing = byKey[p.code.key];
    if (existing == null || dist(p) < dist(existing)) byKey[p.code.key] = p;
  }

  final inside = byKey.values.toList()
    ..sort((a, b) => dist(a).compareTo(dist(b)));
  for (final u in unplaced.values) {
    if (!byKey.containsKey(u.code.key)) inside.add(u);
  }

  if (inside.isEmpty) return const NoSelection();
  if (inside.length == 1) {
    return ClearSelection(inside.first, others: const []);
  }
  final first = inside[0];
  final second = inside[1];
  if (first.center == null || second.center == null) {
    return AmbiguousSelection(inside);
  }
  final margin = math.max(24.0, 0.12 * guide.shortestSide);
  if (dist(second) - dist(first) < margin) {
    return AmbiguousSelection(inside);
  }
  return ClearSelection(first, others: inside.sublist(1));
}
