import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// Encodes [data] as UTF-8 byte-mode QR (error correction M). Null if too long.
QrImage? encodeQr(String data) {
  try {
    return QrImage(
      QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M),
    );
  } on Object {
    return null;
  }
}

void _paintQr(Canvas canvas, Size size, QrImage qr, {int quiet = 4}) {
  final n = qr.moduleCount + quiet * 2;
  final cell = size.shortestSide / n;
  canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
  final dark = Paint()
    ..color = const Color(0xFF000000)
    ..isAntiAlias = false;
  for (var r = 0; r < qr.moduleCount; r++) {
    for (var c = 0; c < qr.moduleCount; c++) {
      if (qr.isDark(r, c)) {
        canvas.drawRect(
          Rect.fromLTWH(
            (c + quiet) * cell,
            (r + quiet) * cell,
            cell + 0.5,
            cell + 0.5,
          ),
          dark,
        );
      }
    }
  }
}

/// Black-on-white QR with a 4-module quiet zone (always, also in dark mode,
/// so every scanner can read it).
class QrView extends StatelessWidget {
  const QrView({super.key, required this.qr, this.semanticLabel});
  final QrImage qr;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: semanticLabel ?? 'QR code',
    child: AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(painter: _QrPainter(qr)),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.qr);
  final QrImage qr;
  @override
  void paint(Canvas canvas, Size size) => _paintQr(canvas, size, qr);
  @override
  bool shouldRepaint(_QrPainter old) => old.qr != qr;
}

/// PNG of the QR at [pixels] × [pixels] for sharing.
Future<Uint8List> qrPng(QrImage qr, {int pixels = 1024}) async {
  final n = qr.moduleCount + 8;
  final px = (pixels ~/ n) * n; // whole pixels per module: crisp edges
  final recorder = ui.PictureRecorder();
  _paintQr(Canvas(recorder), Size.square(px.toDouble()), qr);
  final image = await recorder.endRecording().toImage(px, px);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
