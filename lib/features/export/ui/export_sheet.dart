import 'dart:typed_data';

import 'package:flutter/cupertino.dart';

import '../../../app/app_scope.dart';
import '../../../core/services/platform_services.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../domain/csv_writer.dart';
import '../domain/export_model.dart';
import '../domain/json_writer.dart';
import '../domain/pdf_writer.dart';
import '../domain/xlsx_writer.dart';

class ExportFile {
  const ExportFile(this.bytes, this.fileName, this.mimeType);
  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

/// Builds the file for [format]. Pure apart from PDF font loading.
Future<ExportFile> buildExport({
  required ExportFormat format,
  required ExportPreset preset,
  required List<ExportRow> rows,
  required String title,
  required String filePrefix,
  required bool spreadsheetSafe,
  Future<(ByteData, ByteData)> Function()? pdfFonts,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final name = '${exportFileStem(filePrefix, at)}.${format.extension}';
  final Uint8List bytes = switch (format) {
    ExportFormat.csv => CsvWriter(
      spreadsheetSafe: spreadsheetSafe,
    ).encodeBytes(preset, rows),
    ExportFormat.xlsx => const XlsxWriter().encode(preset, rows),
    ExportFormat.json => const JsonWriter().encodeBytes(preset, rows, at),
    ExportFormat.pdf => await () async {
      final fonts = await pdfFonts!();
      return PdfWriter(
        regular: fonts.$1,
        bold: fonts.$2,
      ).encode(preset, rows, title: title, at: at);
    }(),
  };
  return ExportFile(bytes, name, format.mimeType);
}

/// Choose format and columns, then hand the file to the iOS share sheet.
/// Returns the share outcome (null if the sheet was closed without export).
Future<ShareOutcome?> showExportSheet(
  BuildContext context, {
  required String title,
  required String filePrefix,
  required Future<List<ExportRow>> Function() loadRows,
}) => showKsSheet<ShareOutcome>(
  context,
  builder: (_) =>
      _ExportSheet(title: title, filePrefix: filePrefix, loadRows: loadRows),
);

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({
    required this.title,
    required this.filePrefix,
    required this.loadRows,
  });

  final String title;
  final String filePrefix;
  final Future<List<ExportRow>> Function() loadRows;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  ExportFormat _format = ExportFormat.csv;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    final settings = s.settings.value;
    final preset = settings.exportPreset;
    final formats = [
      ExportFormat.csv,
      ExportFormat.xlsx,
      ExportFormat.json,
      if (s.pdfFonts != null) ExportFormat.pdf,
    ];

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(KsSpace.l, 0, KsSpace.l, KsSpace.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Export ${widget.title}',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: p.text,
              ),
            ),
            const SizedBox(height: KsSpace.m),
            CupertinoSlidingSegmentedControl<ExportFormat>(
              groupValue: _format,
              onValueChanged: (f) => setState(() => _format = f ?? _format),
              children: {
                for (final f in formats)
                  f: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(f.label),
                  ),
              },
            ),
            const SizedBox(height: KsSpace.m),
            _InfoRow(
              label: 'Columns · ${preset.name}',
              value: preset.columns.map(preset.headerFor).join(', '),
            ),
            const SizedBox(height: KsSpace.s),
            Text(switch (_format) {
              ExportFormat.csv =>
                settings.spreadsheetSafe
                    ? 'UTF-8 CSV. Values starting with = + - @ get a leading apostrophe so spreadsheets don’t run them. Import the value column as Text to keep leading zeros.'
                    : 'UTF-8 CSV with raw values. Import the value column as Text to keep leading zeros.',
              ExportFormat.xlsx =>
                'Excel workbook. Codes are stored as text, so leading zeros stay.',
              ExportFormat.json => 'Raw values, quantities as numbers.',
              ExportFormat.pdf => 'Printable A4 table.',
            }, style: TextStyle(color: p.mutedText, fontSize: 13, height: 1.35)),
            const SizedBox(height: KsSpace.s),
            Text(
              'Change columns in Settings › Export.',
              style: TextStyle(color: p.mutedText, fontSize: 13),
            ),
            const SizedBox(height: KsSpace.l),
            Builder(
              builder: (ctx) => PrimaryButton(
                label: _busy ? 'Preparing…' : 'Export ${_format.label}',
                icon: CupertinoIcons.square_arrow_up,
                onPressed: _busy ? null : () => _export(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export(BuildContext buttonContext) async {
    final s = AppScope.read(context);
    setState(() => _busy = true);
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    String? path;
    try {
      final rows = await widget.loadRows();
      final file = await buildExport(
        format: _format,
        preset: s.settings.value.exportPreset,
        rows: rows,
        title: 'KernalScan ${widget.title}',
        filePrefix: widget.filePrefix,
        spreadsheetSafe: s.settings.value.spreadsheetSafe,
        pdfFonts: s.pdfFonts,
      );
      path = await s.files.writeTemp(file.fileName, file.bytes);
      final outcome = await s.share.shareFile(
        path,
        mimeType: file.mimeType,
        subject: file.fileName,
        origin: origin,
      );
      if (mounted) Navigator.pop(context, outcome);
    } on Object catch (e) {
      if (mounted) {
        await showNotice(
          context,
          title: 'Export failed',
          message: 'The file could not be created ($e).',
        );
      }
    } finally {
      if (path != null) await s.files.deleteQuietly(path);
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: p.mutedText, fontSize: 13)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(color: p.text, fontSize: 15)),
      ],
    );
  }
}
