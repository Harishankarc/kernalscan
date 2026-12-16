import '../../scanner/domain/code_format.dart';

enum ScanSource {
  camera('camera'),
  image('image'),
  batch('batch'),
  manual('manual');

  const ScanSource(this.id);
  final String id;
  static ScanSource fromId(String id) =>
      values.firstWhere((s) => s.id == id, orElse: () => ScanSource.camera);
}

/// A saved scan. [value] is stored byte-for-byte as decoded.
class ScanRecord {
  const ScanRecord({
    required this.id,
    required this.value,
    required this.format,
    required this.scannedAt,
    this.label,
    this.favorite = false,
    this.source = ScanSource.camera,
    this.quantity = 1,
    this.batchId,
  });

  final String id;
  final String value;
  final CodeFormat format;

  /// Local time of the scan (stored as UTC epoch ms).
  final DateTime scannedAt;
  final String? label;
  final bool favorite;
  final ScanSource source;
  final int quantity;
  final String? batchId;

  ScanRecord copyWith({
    String? label,
    bool clearLabel = false,
    bool? favorite,
    int? quantity,
  }) => ScanRecord(
    id: id,
    value: value,
    format: format,
    scannedAt: scannedAt,
    label: clearLabel ? null : (label ?? this.label),
    favorite: favorite ?? this.favorite,
    source: source,
    quantity: quantity ?? this.quantity,
    batchId: batchId,
  );
}
