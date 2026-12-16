import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../core/services/platform_services.dart';
import '../features/batch/data/batch_controller.dart';
import '../features/catalog/data/catalog_store.dart';
import '../features/history/data/history_store.dart';
import '../features/scanner/data/scanner_service.dart';
import '../features/settings/data/settings_controller.dart';

/// Everything screens need. Built once by `main.dart` (real services) or by
/// tests / the preview entry point (fakes).
class AppServices {
  AppServices({
    required this.scanner,
    required this.settings,
    required this.history,
    required this.catalog,
    required this.batch,
    required this.share,
    required this.links,
    required this.media,
    required this.files,
    required this.haptics,
    required this.versionLabel,
    this.pdfFonts,
    DateTime Function()? clock,
  }) : now = clock ?? DateTime.now;

  final ScannerService scanner;
  final SettingsController settings;
  final HistoryStore history;
  final CatalogStore catalog;
  final BatchController batch;
  final ShareService share;
  final LinkOpener links;
  final MediaPicker media;
  final FileStore files;
  final Haptics haptics;

  /// e.g. "1.0.0 (1)" from the real bundle.
  final String versionLabel;

  /// Loads the PDF fonts (asset bundle); null disables PDF export.
  final Future<(ByteData, ByteData)> Function()? pdfFonts;

  /// Time source (injectable so batch timing is testable).
  final DateTime Function() now;
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  static AppServices read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
