import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The KernalScan palette. One accent only (mint); everything else is neutral.
abstract final class KsColors {
  static const ink = Color(0xFF0B1015);
  static const graphite = Color(0xFF18212A);
  static const frost = Color(0xFFF5F7F9);
  static const mint = Color(0xFF49E4B1);

  /// Darker teal for accent *text* on white/frost in light mode
  /// (mint on white does not reach 4.5:1).
  static const tealOnLight = Color(0xFF00745A);

  static const white = Color(0xFFFFFFFF);
  static const graphiteLine = Color(0xFF2A3540);
  static const mutedOnDark = Color(0xFFA3AEB9);
  static const mutedOnLight = Color(0xFF55616D);
  static const dangerOnDark = Color(0xFFFF8A80);
  static const dangerOnLight = Color(0xFFC62828);

  /// Subtle scrim behind camera controls.
  static const scrim = Color(0x8C000000);
}

/// WCAG 2.x contrast ratio between two opaque colours.
double contrastRatio(Color a, Color b) {
  double linear(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double luminance(Color c) =>
      0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b);
  final la = luminance(a);
  final lb = luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
