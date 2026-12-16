import '../../catalog/domain/product.dart';

enum ExportFormat {
  csv('CSV', 'csv', 'text/csv'),
  xlsx(
    'Excel',
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  ),
  json('JSON', 'json', 'application/json'),
  pdf('PDF', 'pdf', 'application/pdf');

  const ExportFormat(this.label, this.extension, this.mimeType);
  final String label;
  final String extension;
  final String mimeType;
}

enum ExportColumn {
  value('value', 'Value'),
  format('format', 'Format'),
  quantity('quantity', 'Quantity'),
  label('label', 'Label'),
  productName('product_name', 'Product'),
  sku('sku', 'SKU'),
  unit('unit', 'Unit'),
  timestamp('timestamp', 'Timestamp');

  const ExportColumn(this.id, this.title);

  /// Stable machine key (JSON keys, saved preferences).
  final String id;
  final String title;

  static ExportColumn? fromId(String id) {
    for (final c in values) {
      if (c.id == id) return c;
    }
    return null;
  }
}

/// A named column layout. [headers] overrides the header text per column.
class ExportPreset {
  const ExportPreset({
    required this.id,
    required this.name,
    required this.columns,
    this.headers = const {},
    this.description = '',
  });

  final String id;
  final String name;
  final List<ExportColumn> columns;
  final Map<ExportColumn, String> headers;
  final String description;

  String headerFor(ExportColumn c) => headers[c] ?? c.id;

  /// The brief's CSV: value, format, quantity, optional label, ISO 8601 time.
  static const standard = ExportPreset(
    id: 'standard',
    name: 'Standard',
    columns: [
      ExportColumn.value,
      ExportColumn.format,
      ExportColumn.quantity,
      ExportColumn.label,
      ExportColumn.timestamp,
    ],
    description: 'value, format, quantity, label, timestamp',
  );

  /// Generic stock-count import layout used by most ERP / inventory systems
  /// (item code, barcode, description, quantity, unit of measure).
  static const erp = ExportPreset(
    id: 'erp',
    name: 'ERP stock count',
    columns: [
      ExportColumn.sku,
      ExportColumn.value,
      ExportColumn.productName,
      ExportColumn.quantity,
      ExportColumn.unit,
      ExportColumn.timestamp,
    ],
    headers: {
      ExportColumn.sku: 'ItemCode',
      ExportColumn.value: 'Barcode',
      ExportColumn.productName: 'Description',
      ExportColumn.quantity: 'Qty',
      ExportColumn.unit: 'UOM',
      ExportColumn.timestamp: 'CountedAt',
    },
    description: 'ItemCode, Barcode, Description, Qty, UOM, CountedAt',
  );

  static ExportPreset custom(List<ExportColumn> columns) => ExportPreset(
    id: 'custom',
    name: 'Custom',
    columns: columns,
    description: columns.map((c) => c.id).join(', '),
  );
}

/// One exported line. Values are the raw stored values.
class ExportRow {
  const ExportRow({
    required this.value,
    required this.formatLabel,
    required this.quantity,
    required this.timestamp,
    this.label,
    this.product,
  });

  final String value;
  final String formatLabel;
  final int quantity;
  final DateTime timestamp;
  final String? label;
  final Product? product;

  /// Cell content for [c]; quantity is the only numeric column.
  Object cell(ExportColumn c) => switch (c) {
    ExportColumn.value => value,
    ExportColumn.format => formatLabel,
    ExportColumn.quantity => quantity,
    ExportColumn.label => label ?? '',
    ExportColumn.productName => product?.name ?? '',
    ExportColumn.sku => product?.sku ?? '',
    ExportColumn.unit => product?.unit ?? '',
    ExportColumn.timestamp => isoWithOffset(timestamp),
  };
}

/// ISO 8601 local time with numeric UTC offset, e.g. 2026-12-16T17:05:09+05:30.
String isoWithOffset(DateTime t) {
  final local = t.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  final off = local.timeZoneOffset;
  final sign = off.isNegative ? '-' : '+';
  final mins = off.inMinutes.abs();
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-'
      '${two(local.day)}T${two(local.hour)}:${two(local.minute)}:'
      '${two(local.second)}$sign${two(mins ~/ 60)}:${two(mins % 60)}';
}

String exportFileStem(String prefix, DateTime at) {
  String two(int v) => v.toString().padLeft(2, '0');
  final l = at.toLocal();
  return 'KernalScan-$prefix-${l.year}${two(l.month)}${two(l.day)}-'
      '${two(l.hour)}${two(l.minute)}${two(l.second)}';
}
