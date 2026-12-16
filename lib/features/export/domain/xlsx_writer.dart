import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'export_model.dart';

/// Minimal Office Open XML workbook (one sheet) written without a spreadsheet
/// library.
///
/// Text cells are inline strings with the Text number format (@), so
/// barcodes keep leading zeros and are never evaluated as formulas.
/// Quantity is numeric. Characters XML 1.0 cannot carry (control characters
/// other than TAB, LF and CR) are replaced with U+FFFD in the file only.
class XlsxWriter {
  const XlsxWriter();

  Uint8List encode(
    ExportPreset preset,
    List<ExportRow> rows, {
    String sheetName = 'Scans',
  }) {
    final archive = Archive()
      ..addFile(_file('[Content_Types].xml', _contentTypes))
      ..addFile(_file('_rels/.rels', _rootRels))
      ..addFile(_file('xl/workbook.xml', _workbook(sheetName)))
      ..addFile(_file('xl/_rels/workbook.xml.rels', _workbookRels))
      ..addFile(_file('xl/styles.xml', _styles))
      ..addFile(_file('xl/worksheets/sheet1.xml', _sheet(preset, rows)));
    return ZipEncoder().encodeBytes(archive);
  }

  ArchiveFile _file(String name, String content) =>
      ArchiveFile.bytes(name, utf8.encode(content));

  static String columnName(int index) {
    var n = index + 1;
    var s = '';
    while (n > 0) {
      final r = (n - 1) % 26;
      s = String.fromCharCode(65 + r) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  static String xmlText(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      final legal =
          r == 0x9 ||
          r == 0xA ||
          r == 0xD ||
          (r >= 0x20 && r <= 0xD7FF) ||
          (r >= 0xE000 && r <= 0xFFFD) ||
          (r >= 0x10000 && r <= 0x10FFFF);
      if (!legal) {
        b.write('�');
        continue;
      }
      switch (r) {
        case 0x26:
          b.write('&amp;');
        case 0x3C:
          b.write('&lt;');
        case 0x3E:
          b.write('&gt;');
        case 0x22:
          b.write('&quot;');
        case 0xD:
          b.write('&#13;');
        default:
          b.writeCharCode(r);
      }
    }
    return b.toString();
  }

  String _sheet(ExportPreset preset, List<ExportRow> rows) {
    final cols = preset.columns;
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      )
      ..write(
        '<sheetViews><sheetView workbookViewId="0">'
        '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
        '</sheetView></sheetViews>',
      )
      ..write('<cols>');
    for (var i = 0; i < cols.length; i++) {
      final w = switch (cols[i]) {
        ExportColumn.value || ExportColumn.productName => 32,
        ExportColumn.timestamp => 27,
        ExportColumn.quantity => 10,
        _ => 16,
      };
      b.write(
        '<col min="${i + 1}" max="${i + 1}" width="$w" customWidth="1"/>',
      );
    }
    b
      ..write('</cols><sheetData>')
      ..write('<row r="1">');
    for (var i = 0; i < cols.length; i++) {
      b.write(_textCell('${columnName(i)}1', preset.headerFor(cols[i]), 1));
    }
    b.write('</row>');
    for (var r = 0; r < rows.length; r++) {
      final rowNum = r + 2;
      b.write('<row r="$rowNum">');
      for (var i = 0; i < cols.length; i++) {
        final ref = '${columnName(i)}$rowNum';
        final cell = rows[r].cell(cols[i]);
        if (cell is int) {
          b.write('<c r="$ref" s="0"><v>$cell</v></c>');
        } else {
          b.write(_textCell(ref, cell.toString(), 2));
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData></worksheet>');
    return b.toString();
  }

  String _textCell(String ref, String text, int style) =>
      '<c r="$ref" t="inlineStr" s="$style"><is>'
      '<t xml:space="preserve">${xmlText(text)}</t></is></c>';

  static const _contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '</Types>';

  static const _rootRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>';

  static String _workbook(String sheetName) =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets><sheet name="${xmlText(sheetName)}" sheetId="1" r:id="rId1"/></sheets>'
      '</workbook>';

  static const _workbookRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>';

  // Styles: 0 default, 1 bold header (text), 2 text (@) with wrap.
  static const _styles =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
      '<fills count="2"><fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill></fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="3">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="49" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyNumberFormat="1"/>'
      '<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1">'
      '<alignment wrapText="1" vertical="top"/></xf>'
      '</cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>';
}
