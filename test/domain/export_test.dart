import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/features/catalog/domain/product.dart';
import 'package:kernalscan/features/export/domain/csv_writer.dart';
import 'package:kernalscan/features/export/domain/export_model.dart';
import 'package:kernalscan/features/export/domain/json_writer.dart';
import 'package:kernalscan/features/export/domain/pdf_writer.dart';
import 'package:kernalscan/features/export/domain/xlsx_writer.dart';

void main() {
  final at = DateTime(2026, 12, 16, 17, 5, 9);
  ExportRow row(String v, {String? label, int q = 1, Product? product}) =>
      ExportRow(
        value: v,
        formatLabel: 'Code 128',
        quantity: q,
        timestamp: at,
        label: label,
        product: product,
      );

  group('CSV', () {
    const csv = CsvWriter();

    test('header, CRLF, BOM, ISO 8601 with offset', () {
      final bytes = csv.encodeBytes(ExportPreset.standard, [row('A', q: 3)]);
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      final text = utf8.decode(bytes.sublist(3));
      final lines = text.split('\r\n');
      expect(lines[0], 'value,format,quantity,label,timestamp');
      expect(lines[1], startsWith('A,Code 128,3,,2026-12-16T17:05:09'));
      expect(lines[1], matches(RegExp(r'[+-]\d\d:\d\d$')));
      expect(text.endsWith('\r\n'), isTrue);
    });

    test('commas, quotes, newlines and Unicode', () {
      expect(csv.encodeField('a,b'), '"a,b"');
      expect(csv.encodeField('say "hi"'), '"say ""hi"""');
      expect(csv.encodeField('l1\nl2'), '"l1\nl2"');
      expect(csv.encodeField('l1\r\nl2'), '"l1\r\nl2"');
      expect(csv.encodeField(' padded '), '" padded "');
      expect(csv.encodeField('Grüße 你好 🍎'), 'Grüße 你好 🍎');
    });

    test('leading zeros are written verbatim', () {
      expect(csv.encodeField('0012345678905'), '0012345678905');
    });

    test('formula injection is neutralised (export only)', () {
      for (final v in ['=1+1', '+SUM(A1)', '-2', '@cmd', '\tx', '\rx']) {
        expect(
          csv.encodeField(v),
          anyOf(startsWith("'"), startsWith("\"'")),
          reason: v,
        );
      }
      expect(csv.encodeField('=HYPERLINK("x")'), '"\'=HYPERLINK(""x"")"');
      // Raw mode for systems that import exact values.
      expect(
        const CsvWriter(spreadsheetSafe: false).encodeField('=1+1'),
        '=1+1',
      );
      // Numbers are not touched.
      expect(csv.encodeField(-5), '-5');
    });

    test('ERP preset uses catalogue fields and ERP headers', () {
      const p = Product(
        barcode: '0012',
        name: 'Tea, green',
        sku: 'T-1',
        unit: 'pcs',
      );
      final text = csv.encode(ExportPreset.erp, [
        row('0012', q: 4, product: p),
      ]);
      final lines = text.split('\r\n');
      expect(lines[0], 'ItemCode,Barcode,Description,Qty,UOM,CountedAt');
      expect(lines[1], startsWith('T-1,0012,"Tea, green",4,pcs,'));
    });
  });

  group('XLSX', () {
    test('valid zip, text cells keep leading zeros, XML escaped', () {
      final bytes = const XlsxWriter().encode(ExportPreset.standard, [
        row('0012345678905', label: '<b>&"x"'),
        row('=1+1\u0001', q: 7),
      ]);
      final zip = ZipDecoder().decodeBytes(bytes);
      final names = zip.files.map((f) => f.name).toSet();
      expect(
        names,
        containsAll([
          '[Content_Types].xml',
          '_rels/.rels',
          'xl/workbook.xml',
          'xl/_rels/workbook.xml.rels',
          'xl/styles.xml',
          'xl/worksheets/sheet1.xml',
        ]),
      );
      final sheet = utf8.decode(
        zip.findFile('xl/worksheets/sheet1.xml')!.content,
      );
      expect(sheet, contains('<t xml:space="preserve">0012345678905</t>'));
      expect(sheet, contains('&lt;b&gt;&amp;&quot;x&quot;'));
      expect(sheet, contains('<v>7</v>'));
      expect(sheet, contains('=1+1\uFFFD')); // illegal XML char replaced
      expect(sheet, isNot(contains('<f>'))); // never a formula
    });

    test('column names beyond Z', () {
      expect(XlsxWriter.columnName(0), 'A');
      expect(XlsxWriter.columnName(25), 'Z');
      expect(XlsxWriter.columnName(26), 'AA');
    });
  });

  test('JSON keeps raw values and numeric quantity', () {
    final s = const JsonWriter().encode(ExportPreset.standard, [
      row('0012\n"x"', q: 2),
    ], at);
    final doc = jsonDecode(s) as Map<String, dynamic>;
    final item = (doc['items'] as List).single as Map<String, dynamic>;
    expect(item['value'], '0012\n"x"');
    expect(item['quantity'], 2);
    expect(doc['columns'], [
      'value',
      'format',
      'quantity',
      'label',
      'timestamp',
    ]);
  });

  test('PDF renders with bundled Noto Sans', () async {
    ByteData font(String f) =>
        ByteData.sublistView(File('assets/fonts/$f').readAsBytesSync());
    final pdf =
        await PdfWriter(
          regular: font('NotoSans-Regular.ttf'),
          bold: font('NotoSans-Bold.ttf'),
        ).encode(
          ExportPreset.standard,
          [
            for (var i = 0; i < 80; i++)
              row('Ünïcödé 0012 #$i', label: 'Привет'),
          ],
          title: 'KernalScan batch',
          at: at,
        );
    expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
    expect(pdf.length, greaterThan(2000));
  });

  test('custom preset order follows the column list', () {
    final p = ExportPreset.custom([ExportColumn.quantity, ExportColumn.value]);
    expect(
      const CsvWriter().encode(p, [row('X', q: 2)]),
      'quantity,value\r\n2,X\r\n',
    );
  });
}
