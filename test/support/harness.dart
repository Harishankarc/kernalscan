import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/app/app.dart';
import 'package:kernalscan/app/app_scope.dart';
import 'package:kernalscan/core/services/platform_services.dart';
import 'package:kernalscan/features/batch/data/batch_controller.dart';
import 'package:kernalscan/features/catalog/data/catalog_store.dart';
import 'package:kernalscan/features/history/data/history_store.dart';
import 'package:kernalscan/features/scanner/data/scanner_backend.dart';
import 'package:kernalscan/features/scanner/data/scanner_service.dart';
import 'package:kernalscan/features/scanner/domain/code_format.dart';
import 'package:kernalscan/features/scanner/domain/detected_code.dart';
import 'package:kernalscan/features/settings/data/settings_controller.dart';
import 'package:kernalscan/preview/preview_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordingShare implements ShareService {
  final files = <(String, String)>[];
  final texts = <String>[];
  ShareOutcome next = ShareOutcome.shared;

  @override
  Future<ShareOutcome> shareFile(
    String path, {
    required String mimeType,
    String? subject,
    Rect? origin,
  }) async {
    files.add((path, mimeType));
    return next;
  }

  @override
  Future<ShareOutcome> shareText(String text, {Rect? origin}) async {
    texts.add(text);
    return next;
  }
}

class RecordingLinks implements LinkOpener {
  final opened = <Uri>[];
  int settingsOpened = 0;
  @override
  Future<bool> openWeb(Uri uri) async {
    opened.add(uri);
    return true;
  }

  @override
  Future<bool> openAppSettings() async {
    settingsOpened++;
    return true;
  }
}

class FakeMedia implements MediaPicker {
  String? imagePath;
  Uint8List? catalog;
  int imagePicks = 0;
  @override
  Future<String?> pickImage() async {
    imagePicks++;
    return imagePath;
  }

  @override
  Future<Uint8List?> pickCatalogFile() async => catalog;
}

class MemoryFiles implements FileStore {
  final written = <String, Uint8List>{};
  final deleted = <String>[];
  @override
  Future<String> writeTemp(String fileName, Uint8List bytes) async {
    written[fileName] = bytes;
    return '/tmp/$fileName';
  }

  @override
  Future<void> deleteQuietly(String path) async => deleted.add(path);
}

class TestClock {
  DateTime value = DateTime(2026, 12, 16, 10, 0, 0);
  DateTime call() => value;
  void advance(Duration d) => value = value.add(d);
}

class Harness {
  Harness._(
    this.services,
    this.backend,
    this.share,
    this.links,
    this.media,
    this.files,
    this.clock,
    this.scanRepo,
    this.catalogRepo,
  );

  final AppServices services;
  final FakeScannerBackend backend;
  final RecordingShare share;
  final RecordingLinks links;
  final FakeMedia media;
  final MemoryFiles files;
  final TestClock clock;
  final MemoryScanRepository scanRepo;
  final MemoryCatalogRepository catalogRepo;

  static Future<Harness> create({
    CameraAuthorization auth = CameraAuthorization.authorized,
    Map<String, Object> prefs = const {},
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    final backend = FakeScannerBackend(auth: auth);
    final settings = SettingsController(sp);
    final scanRepo = MemoryScanRepository();
    final catalogRepo = MemoryCatalogRepository();
    final history = HistoryStore(scanRepo);
    final catalog = CatalogStore(catalogRepo);
    await history.load();
    await catalog.load();
    final clock = TestClock();
    final share = RecordingShare();
    final links = RecordingLinks();
    final media = FakeMedia();
    final files = MemoryFiles();
    final services = AppServices(
      scanner: ScannerService(backend),
      settings: settings,
      history: history,
      catalog: catalog,
      batch: BatchController(clock: clock.call),
      share: share,
      links: links,
      media: media,
      files: files,
      haptics: Haptics(enabled: () => settings.value.haptics),
      versionLabel: '1.0.0 (1)',
      clock: clock.call,
      pdfFonts: () async => (
        ByteData.sublistView(
          File('assets/fonts/NotoSans-Regular.ttf').readAsBytesSync(),
        ),
        ByteData.sublistView(
          File('assets/fonts/NotoSans-Bold.ttf').readAsBytesSync(),
        ),
      ),
    );
    return Harness._(
      services,
      backend,
      share,
      links,
      media,
      files,
      clock,
      scanRepo,
      catalogRepo,
    );
  }

  ScannerService get scanner => services.scanner;
}

/// iPhone logical sizes + safe areas used for layout review.
enum Device {
  se(Size(375, 667), EdgeInsets.only(top: 20)),
  pro(Size(393, 852), EdgeInsets.only(top: 59, bottom: 34)),
  proMax(Size(430, 932), EdgeInsets.only(top: 59, bottom: 34));

  const Device(this.size, this.safeArea);
  final Size size;
  final EdgeInsets safeArea;
}

Future<void> pumpApp(
  WidgetTester tester,
  Harness h, {
  Device device = Device.pro,
  double textScale = 1.0,
  Brightness platformBrightness = Brightness.light,
  double dpr = 2.0,
}) async {
  tester.view
    ..devicePixelRatio = dpr
    ..physicalSize = device.size * dpr
    ..padding = FakeViewPadding(
      top: device.safeArea.top * dpr,
      bottom: device.safeArea.bottom * dpr,
    );
  tester.platformDispatcher
    ..textScaleFactorTestValue = textScale
    ..platformBrightnessTestValue = platformBrightness;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
  });
  await tester.pumpWidget(KernalScanApp(services: h.services));
  await tester.pump(); // post-frame attach → reconcile → start
  await tester.pump(const Duration(milliseconds: 50));
}

/// A simulated detection whose image space equals the view (identity
/// transform), centred at [at] in view coordinates.
DetectedCode codeAt(
  String value,
  Offset at,
  Size view, {
  CodeFormat format = CodeFormat.ean13,
}) => DetectedCode(
  value: value,
  format: format,
  imageSize: view,
  corners: [
    at + const Offset(-60, -24),
    at + const Offset(60, -24),
    at + const Offset(60, 24),
    at + const Offset(-60, 24),
  ],
);
