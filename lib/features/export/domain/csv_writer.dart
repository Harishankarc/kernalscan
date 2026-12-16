import 'dart:convert';
import 'dart:typed_data';

import 'export_model.dart';

/// RFC 4180 CSV, UTF-8 with BOM, CRLF line endings.
///
/// Escaping (documented in README "Export format"):
///  * A field is wrapped in double quotes if it contains a comma, a double
///    quote, CR, LF, or leading/trailing whitespace. Inner quotes are doubled.
///  * Spreadsheet formula injection: when [spreadsheetSafe] is on (default),
///    a text field starting with `=`, `+`, `-`, `@`, TAB or CR gets a leading
///    apostrophe so Excel/Numbers/Sheets show it as text instead of running
///    it. That apostrophe exists only in the exported file; the stored value
///    is untouched. Turn it off for systems that import raw values.
///  * Unicode is written as UTF-8. Newlines inside values are kept (quoted).
///  * The quantity column is written as a bare integer.
class CsvWriter {
  const CsvWriter({this.spreadsheetSafe = true});

  final bool spreadsheetSafe;

  static const _formulaStarts = {'=', '+', '-', '@', '\t', '\r'};

  String encodeField(Object cell) {
    if (cell is int) return cell.toString();
    var s = cell.toString();
    if (spreadsheetSafe && s.isNotEmpty && _formulaStarts.contains(s[0])) {
      s = "'$s";
    }
    final needsQuotes =
        s.contains(',') ||
        s.contains('"') ||
        s.contains('\n') ||
        s.contains('\r') ||
        (s.isNotEmpty && (s.trim().length != s.length));
    if (!needsQuotes) return s;
    return '"${s.replaceAll('"', '""')}"';
  }

  String encode(ExportPreset preset, List<ExportRow> rows) {
    final b = StringBuffer()
      ..write(
        preset.columns.map((c) => encodeField(preset.headerFor(c))).join(','),
      )
      ..write('\r\n');
    for (final r in rows) {
      b
        ..write(preset.columns.map((c) => encodeField(r.cell(c))).join(','))
        ..write('\r\n');
    }
    return b.toString();
  }

  Uint8List encodeBytes(ExportPreset preset, List<ExportRow> rows) {
    final body = utf8.encode(encode(preset, rows));
    return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...body]);
  }
}
