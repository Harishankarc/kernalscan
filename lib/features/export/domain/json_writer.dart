import 'dart:convert';
import 'dart:typed_data';

import 'export_model.dart';

/// JSON export: `{ "app", "exportedAt", "columns", "items": [...] }`.
/// Values are raw strings (no escaping beyond JSON's own); quantity is a
/// number; keys are the stable column ids.
class JsonWriter {
  const JsonWriter();

  String encode(ExportPreset preset, List<ExportRow> rows, DateTime at) {
    final doc = {
      'app': 'KernalScan by Kernalscape',
      'exportedAt': isoWithOffset(at),
      'columns': [for (final c in preset.columns) c.id],
      'items': [
        for (final r in rows) {for (final c in preset.columns) c.id: r.cell(c)},
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(doc);
  }

  Uint8List encodeBytes(
    ExportPreset preset,
    List<ExportRow> rows,
    DateTime at,
  ) => Uint8List.fromList(utf8.encode(encode(preset, rows, at)));
}
