import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/app_scope.dart';
import 'core/data/database.dart';
import 'core/services/platform_services.dart';
import 'features/batch/data/batch_controller.dart';
import 'features/catalog/data/catalog_repository.dart';
import 'features/catalog/data/catalog_store.dart';
import 'features/history/data/history_store.dart';
import 'features/history/data/scan_repository.dart';
import 'features/scanner/data/mobile_scanner_backend.dart';
import 'features/scanner/data/scanner_service.dart';
import 'features/settings/data/settings_controller.dart';

/// Shipping entry point. Always uses the real camera scanner.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final db = await KsDatabase.open();
  final info = await PackageInfo.fromPlatform();

  final settings = SettingsController(prefs);
  final scanner = ScannerService(MobileScannerBackend());
  WidgetsBinding.instance.addObserver(scanner);

  final history = HistoryStore(SqliteScanRepository(db));
  final catalog = CatalogStore(SqliteCatalogRepository(db));
  await Future.wait([history.load(), catalog.load()]);

  final services = AppServices(
    scanner: scanner,
    settings: settings,
    history: history,
    catalog: catalog,
    batch: BatchController(policy: settings.value.duplicatePolicy),
    share: SystemShareService(),
    links: SystemLinkOpener(),
    media: SystemMediaPicker(),
    files: TempFileStore(),
    haptics: Haptics(enabled: () => settings.value.haptics),
    versionLabel: '${info.version} (${info.buildNumber})',
    pdfFonts: () async => (
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
      await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
    ),
  );

  runApp(KernalScanApp(services: services));
}
