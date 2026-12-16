// PREVIEW ENTRY POINT — simulated camera, in-memory storage.
//
//   flutter run -t lib/preview/main_preview.dart   (on any device you have)
//
// For reviewing layout without the camera. This project ships only the iOS
// platform; a desktop run needs `flutter create --platforms=windows .` first. A "PREVIEW" banner is
// always shown. The shipping app (lib/main.dart) never uses this file.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/app.dart';
import '../app/app_scope.dart';
import '../core/services/platform_services.dart';
import '../features/batch/data/batch_controller.dart';
import '../features/catalog/data/catalog_store.dart';
import '../features/history/data/history_store.dart';
import '../features/scanner/data/scanner_service.dart';
import '../features/scanner/domain/code_format.dart';
import '../features/scanner/domain/detected_code.dart';
import '../features/settings/data/settings_controller.dart';
import 'preview_backend.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final backend = FakeScannerBackend();
  final scanner = ScannerService(backend);
  WidgetsBinding.instance.addObserver(scanner);
  final settings = SettingsController(prefs);
  final history = HistoryStore(MemoryScanRepository());
  final catalog = CatalogStore(MemoryCatalogRepository());
  await Future.wait([history.load(), catalog.load()]);

  runApp(
    KernalScanApp(
      banner: 'PREVIEW',
      services: AppServices(
        scanner: scanner,
        settings: settings,
        history: history,
        catalog: catalog,
        batch: BatchController(),
        share: _NoShare(),
        links: _NoLinks(),
        media: _NoMedia(),
        files: _NoFiles(),
        haptics: Haptics(enabled: () => false),
        versionLabel: 'preview',
      ),
    ),
  );

  // Feed the documented test-sheet value every 6 s so the result flow can be
  // reviewed. Clearly simulated: the preview banner is always visible.
  Timer.periodic(const Duration(seconds: 6), (_) {
    backend.emit(const [
      DetectedCode(
        value: '4006381333931',
        format: CodeFormat.ean13,
        corners: [
          Offset(150, 380),
          Offset(330, 380),
          Offset(330, 460),
          Offset(150, 460),
        ],
        imageSize: Size(480, 853),
      ),
    ]);
  });
}

class _NoShare implements ShareService {
  @override
  Future<ShareOutcome> shareFile(
    String path, {
    required String mimeType,
    String? subject,
    Rect? origin,
  }) async => ShareOutcome.unavailable;
  @override
  Future<ShareOutcome> shareText(String text, {Rect? origin}) async =>
      ShareOutcome.unavailable;
}

class _NoLinks implements LinkOpener {
  @override
  Future<bool> openAppSettings() async => false;
  @override
  Future<bool> openWeb(Uri uri) async => false;
}

class _NoMedia implements MediaPicker {
  @override
  Future<Uint8List?> pickCatalogFile() async => null;
  @override
  Future<String?> pickImage() async => null;
}

class _NoFiles implements FileStore {
  @override
  Future<void> deleteQuietly(String path) async {}
  @override
  Future<String> writeTemp(String fileName, Uint8List bytes) async => fileName;
}
