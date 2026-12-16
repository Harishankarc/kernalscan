import 'package:flutter/widgets.dart';

import '../domain/detected_code.dart';

enum CameraAuthorization {
  notDetermined,
  authorized,

  /// Denied by the user, or restricted (Screen Time / MDM). iOS does not let
  /// the scanner plugin tell these apart.
  denied,
}

enum StartFailureKind { permissionDenied, noCamera, other }

class ScannerStartException implements Exception {
  const ScannerStartException(this.kind, [this.detail]);
  final StartFailureKind kind;
  final String? detail;
  @override
  String toString() => 'ScannerStartException($kind)';
}

enum TorchStatus { off, on, unavailable }

/// The camera + decoder. One instance per app; the real implementation wraps
/// mobile_scanner, tests use a fake.
abstract class ScannerBackend {
  /// Codes decoded from live frames. Frames without a code emit nothing.
  Stream<DetectionFrame> get frames;

  ValueNotifier<TorchStatus> get torch;

  /// 0.0 (no zoom) … 1.0 (max). Null when zoom is not available.
  ValueNotifier<double?> get zoom;

  /// Reads permission state without showing the system prompt.
  Future<CameraAuthorization> authorization();

  /// Starts the camera; shows the system permission prompt the first time.
  /// Throws [ScannerStartException].
  Future<void> start();

  /// Freezes the preview and stops decoding, keeping the session.
  Future<void> pause();

  /// Releases the camera.
  Future<void> stop();

  Future<void> toggleTorch();
  Future<void> setZoom(double value);

  /// Decodes codes in a still image file. Empty list when none are found.
  Future<List<DetectedCode>> analyzeImage(String path);

  /// The preview. [scanWindow] limits decoding to that rectangle (view
  /// coordinates) — it is the visible guide.
  Widget buildPreview({required Rect? scanWindow});

  Future<void> dispose();
}
