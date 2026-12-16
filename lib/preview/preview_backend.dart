// PREVIEW / TEST ONLY. Never imported by lib/main.dart.
//
// A simulated scanner for widget tests and the separate preview entry point
// (lib/preview/main_preview.dart). It produces only the codes a test or the
// preview explicitly feeds it; it never fabricates results on its own.
import 'dart:async';

import 'package:flutter/material.dart';

import '../features/catalog/data/catalog_repository.dart';
import '../features/catalog/domain/product.dart';
import '../features/history/data/scan_repository.dart';
import '../features/history/domain/scan_record.dart';
import '../features/scanner/data/scanner_backend.dart';
import '../features/scanner/domain/detected_code.dart';

class FakeScannerBackend implements ScannerBackend {
  FakeScannerBackend({
    this.auth = CameraAuthorization.authorized,
    this.authAfterPrompt = CameraAuthorization.authorized,
    this.hasTorch = true,
  });

  CameraAuthorization auth;

  /// What the "system prompt" resolves to on first start.
  CameraAuthorization authAfterPrompt;
  StartFailureKind? failNextStart;

  /// When set, start() waits for it (simulates the permission alert).
  Completer<void>? startGate;
  bool hasTorch;
  List<DetectedCode> imageResult = const [];

  final _frames = StreamController<DetectionFrame>.broadcast();
  int startCalls = 0;
  int pauseCalls = 0;
  int stopCalls = 0;
  bool running = false;

  @override
  final ValueNotifier<TorchStatus> torch = ValueNotifier(
    TorchStatus.unavailable,
  );
  @override
  final ValueNotifier<double?> zoom = ValueNotifier(null);

  /// Simulates the camera decoding [codes] in one frame.
  void emit(List<DetectedCode> codes) => _frames.add(DetectionFrame(codes));

  @override
  Stream<DetectionFrame> get frames => _frames.stream;

  @override
  Future<CameraAuthorization> authorization() async => auth;

  @override
  Future<void> start() async {
    startCalls++;
    final gate = startGate;
    if (gate != null) await gate.future;
    if (auth == CameraAuthorization.notDetermined) auth = authAfterPrompt;
    if (auth == CameraAuthorization.denied) {
      throw const ScannerStartException(StartFailureKind.permissionDenied);
    }
    final f = failNextStart;
    if (f != null) {
      failNextStart = null;
      throw ScannerStartException(f, 'simulated');
    }
    running = true;
    torch.value = hasTorch ? TorchStatus.off : TorchStatus.unavailable;
    zoom.value = 0;
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    running = false;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    running = false;
    torch.value = hasTorch ? TorchStatus.off : TorchStatus.unavailable;
  }

  @override
  Future<void> toggleTorch() async {
    if (torch.value == TorchStatus.unavailable) return;
    torch.value = torch.value == TorchStatus.on
        ? TorchStatus.off
        : TorchStatus.on;
  }

  @override
  Future<void> setZoom(double value) async => zoom.value = value.clamp(0, 1);

  @override
  Future<List<DetectedCode>> analyzeImage(String path) async => imageResult;

  @override
  Widget buildPreview({required Rect? scanWindow}) => const ColoredBox(
    color: Color(0xFF1C252E),
    child: Align(
      alignment: Alignment(0, -0.62),
      child: Text(
        'PREVIEW · simulated camera',
        style: TextStyle(color: Color(0x99FFFFFF), fontSize: 12),
      ),
    ),
  );

  @override
  Future<void> dispose() async {
    await _frames.close();
  }
}

class MemoryScanRepository implements ScanRepository {
  final List<ScanRecord> rows = [];

  @override
  Future<List<ScanRecord>> all() async =>
      [...rows]..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));

  @override
  Future<void> insert(ScanRecord r) async {
    rows
      ..removeWhere((x) => x.id == r.id)
      ..add(r);
  }

  @override
  Future<void> insertAll(List<ScanRecord> rs) async {
    for (final r in rs) {
      await insert(r);
    }
  }

  @override
  Future<void> update(ScanRecord r) async {
    final i = rows.indexWhere((x) => x.id == r.id);
    if (i >= 0) rows[i] = r;
  }

  @override
  Future<void> delete(String id) async => rows.removeWhere((x) => x.id == id);

  @override
  Future<int> clear() async {
    final n = rows.length;
    rows.clear();
    return n;
  }
}

class MemoryCatalogRepository implements CatalogRepository {
  final Map<String, Product> rows = {};

  @override
  Future<int> count() async => rows.length;

  @override
  Future<Product?> lookup(List<String> keys) async {
    for (final k in keys) {
      if (rows[k] != null) return rows[k];
    }
    return null;
  }

  @override
  Future<List<Product>> search(String query, {int limit = 100}) async {
    final q = query.toLowerCase();
    return rows.values
        .where(
          (p) =>
              q.isEmpty ||
              p.barcode.contains(q) ||
              p.name.toLowerCase().contains(q) ||
              (p.sku?.toLowerCase().contains(q) ?? false),
        )
        .take(limit)
        .toList();
  }

  @override
  Future<int> upsertAll(List<Product> products) async {
    for (final p in products) {
      rows[p.barcode] = p;
    }
    return products.length;
  }

  @override
  Future<void> delete(String barcode) async => rows.remove(barcode);

  @override
  Future<int> clear() async {
    final n = rows.length;
    rows.clear();
    return n;
  }
}
