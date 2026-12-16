import '../../scanner/domain/code_format.dart';
import '../../scanner/domain/payload.dart';

/// A product the user imported into their local catalogue. KernalScan never
/// invents product data: every field here came from the user's own file.
class Product {
  const Product({
    required this.barcode,
    required this.name,
    this.sku,
    this.unit,
    this.price,
  });

  final String barcode;
  final String name;
  final String? sku;
  final String? unit;

  /// Kept as the text from the file (no currency assumptions).
  final String? price;
}

/// The catalogue lookup keys to try for a scanned value, most exact first.
///
/// Besides the exact value, a 13-digit EAN-13 with a leading 0 also matches
/// a catalogue row stored as 12-digit UPC-A, and a 12-digit value matches a
/// row stored as zero-padded EAN-13.
List<String> catalogKeysFor(String value, CodeFormat format) {
  final keys = <String>[value];
  final upc = upcAAlternate(value, format);
  if (upc != null) keys.add(upc);
  if (RegExp(r'^\d{12}$').hasMatch(value)) keys.add('0$value');
  return keys;
}
