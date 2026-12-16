import 'dart:convert';

import 'product.dart';

/// Parses RFC 4180 text. Handles quoted fields, doubled quotes, embedded
/// newlines, CRLF/LF, and a UTF-8 BOM. [delimiter] is `,`, `;` or TAB.
List<List<String>> parseDelimited(String text, {String delimiter = ','}) {
  if (text.startsWith('﻿')) text = text.substring(1);
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  var i = 0;
  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    if (!(row.length == 1 && row.first.isEmpty)) rows.add(row);
    row = <String>[];
  }

  while (i < text.length) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i += 2;
          continue;
        }
        inQuotes = false;
      } else {
        field.write(ch);
      }
      i++;
      continue;
    }
    if (ch == '"' && field.isEmpty) {
      inQuotes = true;
    } else if (ch == delimiter) {
      endField();
    } else if (ch == '\r') {
      if (i + 1 < text.length && text[i + 1] == '\n') i++;
      endRow();
    } else if (ch == '\n') {
      endRow();
    } else {
      field.write(ch);
    }
    i++;
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

String sniffDelimiter(String text) {
  final firstLine = text.split(RegExp(r'\r?\n')).first;
  final counts = {
    ',': ','.allMatches(firstLine).length,
    ';': ';'.allMatches(firstLine).length,
    '\t': '\t'.allMatches(firstLine).length,
  };
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

class CatalogImportResult {
  const CatalogImportResult({
    required this.products,
    required this.skippedRows,
    required this.duplicateBarcodes,
    required this.columnsUsed,
  });

  final List<Product> products;

  /// 1-based CSV record numbers (header = 1) of rows without a barcode or
  /// name. Records differ from text lines when a quoted field spans lines.
  final List<int> skippedRows;
  final int duplicateBarcodes;
  final Map<String, String> columnsUsed;
}

class CatalogImportException implements Exception {
  CatalogImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Imports a product catalogue CSV.
///
/// Required columns: a barcode column (`barcode`, `ean`, `upc`, `gtin`,
/// `code`) and a name column (`name`, `description`, `product`, `title`).
/// Optional: `sku`/`item code`, `unit`/`uom`, `price`/`mrp`.
/// Barcodes are kept as text (leading zeros preserved); only surrounding
/// spaces are trimmed. A later row with the same barcode replaces an earlier
/// one.
CatalogImportResult importCatalogCsv(List<int> bytes) {
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = latin1.decode(bytes);
  }
  final rows = parseDelimited(text, delimiter: sniffDelimiter(text));
  if (rows.isEmpty) throw CatalogImportException('The file is empty.');

  String norm(String h) => h.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  const synonyms = {
    'barcode': [
      'barcode',
      'ean',
      'ean13',
      'upc',
      'gtin',
      'code',
      'itembarcode',
    ],
    'name': [
      'name',
      'description',
      'product',
      'productname',
      'title',
      'itemname',
    ],
    'sku': [
      'sku',
      'itemcode',
      'articlenumber',
      'article',
      'partnumber',
      'itemno',
    ],
    'unit': ['unit', 'uom', 'unitofmeasure'],
    'price': ['price', 'mrp', 'rate', 'unitprice'],
  };
  final header = rows.first.map(norm).toList();
  final idx = <String, int>{};
  final used = <String, String>{};
  for (final entry in synonyms.entries) {
    for (final syn in entry.value) {
      final i = header.indexOf(syn);
      if (i >= 0 && !idx.containsValue(i)) {
        idx[entry.key] = i;
        used[entry.key] = rows.first[i].trim();
        break;
      }
    }
  }
  if (!idx.containsKey('barcode')) {
    throw CatalogImportException(
      'No barcode column found. Name one column “barcode” (or EAN, UPC, GTIN).',
    );
  }
  if (!idx.containsKey('name')) {
    throw CatalogImportException(
      'No name column found. Name one column “name” (or description, product).',
    );
  }

  String? at(List<String> row, String key) {
    final i = idx[key];
    if (i == null || i >= row.length) return null;
    final v = row[i].trim();
    return v.isEmpty ? null : v;
  }

  final byBarcode = <String, Product>{};
  final skipped = <int>[];
  var dupes = 0;
  for (var r = 1; r < rows.length; r++) {
    final row = rows[r];
    final barcode = at(row, 'barcode');
    final name = at(row, 'name');
    if (barcode == null || name == null) {
      skipped.add(r + 1);
      continue;
    }
    if (byBarcode.containsKey(barcode)) dupes++;
    byBarcode[barcode] = Product(
      barcode: barcode,
      name: name,
      sku: at(row, 'sku'),
      unit: at(row, 'unit'),
      price: at(row, 'price'),
    );
  }
  return CatalogImportResult(
    products: byBarcode.values.toList(),
    skippedRows: skipped,
    duplicateBarcodes: dupes,
    columnsUsed: used,
  );
}

/// A ready-to-fill template users can share to themselves from Settings.
const catalogTemplateCsv =
    'barcode,name,sku,unit,price\r\n'
    '4006381333931,Example product,SKU-001,pcs,\r\n';
