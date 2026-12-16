import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../batch/domain/batch_session.dart';
import '../../export/domain/export_model.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.haptics = true,
    this.saveHistory = true,
    this.saveSensitive = false,
    this.duplicatePolicy = DuplicatePolicy.countQuantity,
    this.spreadsheetSafe = true,
    this.batchCountAll = false,
    this.exportPresetId = 'standard',
    this.customColumns = const [
      ExportColumn.value,
      ExportColumn.format,
      ExportColumn.quantity,
      ExportColumn.timestamp,
    ],
  });

  final ThemeMode themeMode;
  final bool haptics;

  /// When off, new scans and batches are not written automatically.
  final bool saveHistory;

  /// When off (default), Wi-Fi passwords and one-time-password seeds are not
  /// saved to history automatically.
  final bool saveSensitive;
  final DuplicatePolicy duplicatePolicy;

  /// Prefix formula-like CSV cells with an apostrophe (see CsvWriter).
  final bool spreadsheetSafe;

  /// Batch: count every code inside the guide (multi-code), not only the
  /// one nearest the centre.
  final bool batchCountAll;
  final String exportPresetId;
  final List<ExportColumn> customColumns;

  ExportPreset get exportPreset => switch (exportPresetId) {
    'erp' => ExportPreset.erp,
    'custom' => ExportPreset.custom(customColumns),
    _ => ExportPreset.standard,
  };

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? haptics,
    bool? saveHistory,
    bool? saveSensitive,
    DuplicatePolicy? duplicatePolicy,
    bool? spreadsheetSafe,
    bool? batchCountAll,
    String? exportPresetId,
    List<ExportColumn>? customColumns,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    haptics: haptics ?? this.haptics,
    saveHistory: saveHistory ?? this.saveHistory,
    saveSensitive: saveSensitive ?? this.saveSensitive,
    duplicatePolicy: duplicatePolicy ?? this.duplicatePolicy,
    spreadsheetSafe: spreadsheetSafe ?? this.spreadsheetSafe,
    batchCountAll: batchCountAll ?? this.batchCountAll,
    exportPresetId: exportPresetId ?? this.exportPresetId,
    customColumns: customColumns ?? this.customColumns,
  );
}

/// Loads and persists [AppSettings]. Kept apart from scan data.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs) : _value = _read(_prefs);

  final SharedPreferences _prefs;
  AppSettings _value;
  AppSettings get value => _value;

  static const _kTheme = 'appearance';
  static const _kHaptics = 'haptics';
  static const _kHistory = 'save_history';
  static const _kSensitive = 'save_sensitive';
  static const _kDup = 'duplicate_policy';
  static const _kSafe = 'csv_spreadsheet_safe';
  static const _kCountAll = 'batch_count_all';
  static const _kPreset = 'export_preset';
  static const _kColumns = 'export_custom_columns';

  static AppSettings _read(SharedPreferences p) {
    const d = AppSettings();
    final cols = p
        .getStringList(_kColumns)
        ?.map(ExportColumn.fromId)
        .whereType<ExportColumn>()
        .toList();
    return AppSettings(
      themeMode: switch (p.getString(_kTheme)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      haptics: p.getBool(_kHaptics) ?? d.haptics,
      saveHistory: p.getBool(_kHistory) ?? d.saveHistory,
      saveSensitive: p.getBool(_kSensitive) ?? d.saveSensitive,
      duplicatePolicy: DuplicatePolicy.fromId(p.getString(_kDup)),
      spreadsheetSafe: p.getBool(_kSafe) ?? d.spreadsheetSafe,
      batchCountAll: p.getBool(_kCountAll) ?? d.batchCountAll,
      exportPresetId: p.getString(_kPreset) ?? d.exportPresetId,
      customColumns: (cols == null || cols.isEmpty) ? d.customColumns : cols,
    );
  }

  Future<void> update(AppSettings next) async {
    _value = next;
    notifyListeners();
    await Future.wait([
      _prefs.setString(_kTheme, next.themeMode.name),
      _prefs.setBool(_kHaptics, next.haptics),
      _prefs.setBool(_kHistory, next.saveHistory),
      _prefs.setBool(_kSensitive, next.saveSensitive),
      _prefs.setString(_kDup, next.duplicatePolicy.id),
      _prefs.setBool(_kSafe, next.spreadsheetSafe),
      _prefs.setBool(_kCountAll, next.batchCountAll),
      _prefs.setString(_kPreset, next.exportPresetId),
      _prefs.setStringList(_kColumns, [
        for (final c in next.customColumns) c.id,
      ]),
    ]);
  }
}
