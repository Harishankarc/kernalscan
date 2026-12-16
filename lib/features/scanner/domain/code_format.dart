/// Barcode symbologies KernalScan knows about, independent of the plugin.
enum CodeFormat {
  ean13('EAN-13', 'ean13', linear: true),
  ean8('EAN-8', 'ean8', linear: true),
  upcA('UPC-A', 'upca', linear: true),
  upcE('UPC-E', 'upce', linear: true),
  code128('Code 128', 'code128', linear: true),
  code39('Code 39', 'code39', linear: true),
  code93('Code 93', 'code93', linear: true),
  codabar('Codabar', 'codabar', linear: true),
  itf('ITF', 'itf', linear: true),
  qr('QR', 'qr', linear: false),
  dataMatrix('Data Matrix', 'datamatrix', linear: false),
  pdf417('PDF417', 'pdf417', linear: false),
  aztec('Aztec', 'aztec', linear: false),
  unknown('Unknown', 'unknown', linear: false);

  const CodeFormat(this.label, this.id, {required this.linear});

  /// Human label shown in badges and exports.
  final String label;

  /// Stable identifier stored in the database. Never change these.
  final String id;
  final bool linear;

  static CodeFormat fromId(String id) =>
      values.firstWhere((f) => f.id == id, orElse: () => CodeFormat.unknown);

  /// Formats requested in the brief. On iOS the scanner reads all of them
  /// except UPC-A as a distinct symbology (see [iosUpcANote]).
  static const requested = <CodeFormat>[
    ean13,
    ean8,
    upcA,
    upcE,
    code128,
    code39,
    qr,
    dataMatrix,
    pdf417,
  ];

  /// Formats the camera is configured to look for. Apple Vision (used by
  /// mobile_scanner on iOS) has no UPC-A symbology, so UPC-A is not in this
  /// list: it is detected through EAN-13.
  static const scanned = <CodeFormat>[
    ean13,
    ean8,
    upcE,
    code128,
    code39,
    qr,
    dataMatrix,
    pdf417,
  ];

  static const iosUpcANote =
      'iOS reads UPC-A as EAN-13 with a leading 0. KernalScan keeps that '
      '13-digit value and shows the 12-digit UPC-A form separately.';
}
