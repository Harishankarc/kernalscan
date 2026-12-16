import 'dart:ui';

import 'code_format.dart';

/// One code decoded from a camera frame or an imported image.
///
/// [value] is the decoder's string exactly as returned: leading zeros,
/// whitespace and line breaks are preserved and never trimmed.
class DetectedCode {
  const DetectedCode({
    required this.value,
    required this.format,
    this.corners = const [],
    this.imageSize = Size.zero,
  });

  final String value;
  final CodeFormat format;

  /// Corner points in the *camera image* pixel space (clockwise from top-left).
  final List<Offset> corners;

  /// Size of the image the corners refer to.
  final Size imageSize;

  /// Identity used for de-duplication: exact format and exact value.
  String get key => '${format.id}\u0000$value';

  Offset? get imageCenter {
    if (corners.isEmpty) return null;
    var x = 0.0, y = 0.0;
    for (final c in corners) {
      x += c.dx;
      y += c.dy;
    }
    return Offset(x / corners.length, y / corners.length);
  }

  /// A read is usable only if it has at least one character. Whitespace-only
  /// values are kept: they are real payloads.
  bool get isEmptyRead => value.isEmpty;

  @override
  String toString() => 'DetectedCode(${format.id}, ${value.length} chars)';
}

/// A batch of codes delivered together (one camera frame or one image).
class DetectionFrame {
  const DetectionFrame(this.codes, {this.fromImage = false});
  final List<DetectedCode> codes;
  final bool fromImage;
}
