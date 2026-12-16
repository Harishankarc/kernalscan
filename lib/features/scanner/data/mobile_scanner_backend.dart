import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../domain/code_format.dart';
import '../domain/detected_code.dart';
import 'scanner_backend.dart';

/// The shipping scanner: mobile_scanner 7.x (AVFoundation + Apple Vision on
/// iOS). Exactly one [MobileScannerController]; the app drives start/stop.
class MobileScannerBackend implements ScannerBackend {
  MobileScannerBackend()
    : _controller = MobileScannerController(
        autoStart: false,
        // `normal` keeps reporting a code for as long as it is in view, which
        // batch presence tracking relies on. (`noDuplicates` suppresses
        // repeats and would hide whether a code is still there.)
        detectionSpeed: DetectionSpeed.normal,
        detectionTimeoutMs: 120,
        formats: [for (final f in CodeFormat.scanned) _toPlugin(f)],
        returnImage: false, // never keep camera frames
      ) {
    _controller.addListener(_syncState);
  }

  final MobileScannerController _controller;

  // Same channel the plugin uses; 'state' reads AVCaptureDevice
  // authorizationStatus without prompting (0 undetermined, 1 authorized,
  // 2 denied/restricted).
  static const _method = MethodChannel(
    'dev.steenbakker.mobile_scanner/scanner/method',
  );

  @override
  final ValueNotifier<TorchStatus> torch = ValueNotifier(
    TorchStatus.unavailable,
  );

  @override
  final ValueNotifier<double?> zoom = ValueNotifier(null);

  void _syncState() {
    final v = _controller.value;
    torch.value = switch (v.torchState) {
      TorchState.on => TorchStatus.on,
      TorchState.off || TorchState.auto => TorchStatus.off,
      TorchState.unavailable => TorchStatus.unavailable,
    };
    zoom.value = v.isRunning ? v.zoomScale : null;
  }

  @override
  Stream<DetectionFrame> get frames => _controller.barcodes.map(
    (capture) => DetectionFrame([
      for (final b in capture.barcodes) ?_map(b, capture.size),
    ]),
  );

  static DetectedCode? _map(Barcode b, Size imageSize) {
    final value = b.rawValue ?? b.displayValue;
    if (value == null || value.isEmpty) return null;
    return DetectedCode(
      value: value,
      format: fromPlugin(b.format),
      corners: b.corners,
      imageSize: imageSize,
    );
  }

  @override
  Future<CameraAuthorization> authorization() async {
    try {
      final s = await _method.invokeMethod<int>('state');
      return switch (s) {
        1 => CameraAuthorization.authorized,
        2 => CameraAuthorization.denied,
        _ => CameraAuthorization.notDetermined,
      };
    } on PlatformException {
      return CameraAuthorization.notDetermined;
    } on MissingPluginException {
      return CameraAuthorization.notDetermined;
    }
  }

  @override
  Future<void> start() async {
    await _controller.start();
    final error = _controller.value.error;
    if (error == null) return;
    throw ScannerStartException(switch (error.errorCode) {
      MobileScannerErrorCode.permissionDenied =>
        StartFailureKind.permissionDenied,
      MobileScannerErrorCode.unsupported => StartFailureKind.noCamera,
      _ => StartFailureKind.other,
    }, error.errorDetails?.message ?? error.errorCode.message);
  }

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> stop() => _controller.stop();

  @override
  Future<void> toggleTorch() async {
    if (torch.value == TorchStatus.unavailable) return;
    await _controller.toggleTorch();
  }

  @override
  Future<void> setZoom(double value) async {
    if (!_controller.value.isRunning) return;
    await _controller.setZoomScale(value.clamp(0.0, 1.0));
  }

  @override
  Future<List<DetectedCode>> analyzeImage(String path) async {
    final capture = await _controller.analyzeImage(
      path,
      formats: [for (final f in CodeFormat.scanned) _toPlugin(f)],
    );
    if (capture == null) return const [];
    return [for (final b in capture.barcodes) ?_map(b, capture.size)];
  }

  @override
  Widget buildPreview({required Rect? scanWindow}) => MobileScanner(
    controller: _controller,
    fit: BoxFit.cover,
    scanWindow: scanWindow,
    useAppLifecycleState: false,
    placeholderBuilder: (_) => const ColoredBox(color: Colors.black),
    // Status and errors are presented by KernalScan's own UI.
    errorBuilder: (_, _) => const ColoredBox(color: Colors.black),
  );

  @override
  Future<void> dispose() async {
    _controller.removeListener(_syncState);
    await _controller.dispose();
    torch.dispose();
    zoom.dispose();
  }

  static BarcodeFormat _toPlugin(CodeFormat f) => switch (f) {
    CodeFormat.ean13 => BarcodeFormat.ean13,
    CodeFormat.ean8 => BarcodeFormat.ean8,
    CodeFormat.upcA => BarcodeFormat.upcA,
    CodeFormat.upcE => BarcodeFormat.upcE,
    CodeFormat.code128 => BarcodeFormat.code128,
    CodeFormat.code39 => BarcodeFormat.code39,
    CodeFormat.code93 => BarcodeFormat.code93,
    CodeFormat.codabar => BarcodeFormat.codabar,
    CodeFormat.itf => BarcodeFormat.itf14,
    CodeFormat.qr => BarcodeFormat.qrCode,
    CodeFormat.dataMatrix => BarcodeFormat.dataMatrix,
    CodeFormat.pdf417 => BarcodeFormat.pdf417,
    CodeFormat.aztec => BarcodeFormat.aztec,
    CodeFormat.unknown => BarcodeFormat.unknown,
  };

  static CodeFormat fromPlugin(BarcodeFormat f) => switch (f) {
    BarcodeFormat.ean13 => CodeFormat.ean13,
    BarcodeFormat.ean8 => CodeFormat.ean8,
    BarcodeFormat.upcA => CodeFormat.upcA,
    BarcodeFormat.upcE => CodeFormat.upcE,
    BarcodeFormat.code128 => CodeFormat.code128,
    BarcodeFormat.code39 => CodeFormat.code39,
    BarcodeFormat.code93 => CodeFormat.code93,
    BarcodeFormat.codabar => CodeFormat.codabar,
    BarcodeFormat.itf2of5 ||
    BarcodeFormat.itf2of5WithChecksum ||
    BarcodeFormat.itf14 => CodeFormat.itf,
    BarcodeFormat.qrCode || BarcodeFormat.microQrCode => CodeFormat.qr,
    BarcodeFormat.dataMatrix => CodeFormat.dataMatrix,
    BarcodeFormat.pdf417 => CodeFormat.pdf417,
    BarcodeFormat.aztec => CodeFormat.aztec,
    _ => CodeFormat.unknown,
  };
}
