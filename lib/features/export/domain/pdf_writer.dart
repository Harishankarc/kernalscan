import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'export_model.dart';

/// A4 table report rendered with the bundled Noto Sans (Latin, Greek,
/// Cyrillic). Scripts outside Noto Sans (e.g. CJK) are not covered by the
/// font; use CSV/Excel/JSON for those values.
class PdfWriter {
  const PdfWriter({required this.regular, required this.bold});

  final ByteData regular;
  final ByteData bold;

  Future<Uint8List> encode(
    ExportPreset preset,
    List<ExportRow> rows, {
    required String title,
    required DateTime at,
  }) async {
    final theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    );
    final doc = pw.Document(
      theme: theme,
      title: title,
      creator: 'KernalScan by Kernalscape',
    );
    const ink = PdfColor.fromInt(0xFF0B1015);
    const muted = PdfColor.fromInt(0xFF55616D);
    const rule = PdfColor.fromInt(0xFFD9DEE3);
    final units = rows.fold<int>(0, (s, r) => s + r.quantity);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                title,
                style: pw.TextStyle(
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                  color: ink,
                ),
              ),
              pw.Text(
                isoWithOffset(at),
                style: const pw.TextStyle(fontSize: 9, color: muted),
              ),
            ],
          ),
        ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'KernalScan by Kernalscape · ${rows.length} lines · $units units',
              style: const pw.TextStyle(fontSize: 8, color: muted),
            ),
            pw.Text(
              'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: muted),
            ),
          ],
        ),
        build: (ctx) => [
          pw.TableHelper.fromTextArray(
            headers: [for (final c in preset.columns) preset.headerFor(c)],
            data: [
              for (final r in rows)
                [for (final c in preset.columns) r.cell(c).toString()],
            ],
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9, color: ink),
            headerDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: ink, width: 1)),
            ),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: rule, width: .5)),
            ),
            cellAlignments: {
              for (var i = 0; i < preset.columns.length; i++)
                if (preset.columns[i] == ExportColumn.quantity)
                  i: pw.Alignment.centerRight,
            },
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 4,
              vertical: 5,
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }
}
