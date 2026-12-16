// Generates the offline scan test sheet: docs/test-sheet/test-sheet.html plus
// one SVG per code. Run: dart run tool/make_test_sheet.dart
//
// The codes are generated with package:barcode and must be verified with an
// independent decoder (see docs/test-sheet/README.md) before relying on them.
import 'dart:io';

import 'package:barcode/barcode.dart';

class Sample {
  const Sample(
    this.id,
    this.title,
    this.barcode,
    this.value,
    this.expect, {
    this.w = 360,
    this.h = 160,
  });
  final String id;
  final String title;
  final Barcode barcode;
  final String value;
  final String expect;
  final double w;
  final double h;
}

String esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

void main() {
  final samples = [
    Sample(
      'ean13',
      'EAN-13 (product)',
      Barcode.ean13(),
      '400638133393',
      'EAN-13 · 4006381333931',
    ),
    Sample(
      'code128',
      'Code 128',
      Barcode.code128(),
      'KS-000042',
      'Code 128 · KS-000042',
    ),
    Sample(
      'qr',
      'QR (link)',
      Barcode.qrCode(),
      'https://example.com/',
      'QR · https://example.com/ (shows host example.com, never opens by itself)',
      w: 220,
      h: 220,
    ),
    Sample(
      'upca',
      'UPC-A',
      Barcode.upcA(),
      '01234567890',
      'iOS reports EAN-13 · 0012345678905, with "UPC-A form 012345678905" shown separately',
    ),
  ];

  final out = Directory('docs/test-sheet')..createSync(recursive: true);
  final cells = StringBuffer();
  for (final s in samples) {
    final svg = s.barcode.toSvg(
      s.value,
      width: s.w,
      height: s.h,
      drawText: s.id != 'qr',
      fontHeight: 18,
    );
    File('${out.path}/${s.id}.svg').writeAsStringSync(svg);
    cells.writeln(
      '<section id="${s.id}"><h2>${esc(s.title)}</h2>'
      '<div class="code" style="width:${s.w.toInt()}px">$svg</div><p>Expected: <b>${esc(s.expect)}</b></p></section>',
    );
  }

  // Two-code test: two different codes side by side at the same distance from
  // the centre. Expect the "2 codes in view · Choose" picker in Single mode.
  final a = Barcode.code128().toSvg(
    'KS-LEFT-01',
    width: 220,
    height: 110,
    fontHeight: 16,
  );
  final b = Barcode.code128().toSvg(
    'KS-RIGHT-02',
    width: 220,
    height: 110,
    fontHeight: 16,
  );
  File('${out.path}/two-codes-left.svg').writeAsStringSync(a);
  File('${out.path}/two-codes-right.svg').writeAsStringSync(b);
  cells.writeln(
    '<section id="two"><h2>Two codes</h2>'
    '<div class="pair"><div>$a</div><div>$b</div></div>'
    '<p>Expected: Single mode shows both outlines and <b>Choose</b>; tap one to get '
    '<b>KS-LEFT-01</b> or <b>KS-RIGHT-02</b>. Batch mode counts the one nearest the centre '
    '(or both with “Count every code in view”).</p></section>',
  );

  File('${out.path}/test-sheet.html').writeAsStringSync('''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<title>KernalScan scan test sheet</title>
<style>
body{font:15px/1.4 system-ui,sans-serif;margin:24px;color:#0B1015;background:#fff}
h1{font-size:20px;margin:0 0 4px} h2{font-size:16px;margin:0 0 8px}
section{border:1px solid #D9DEE3;border-radius:8px;padding:16px;margin:0 0 16px;break-inside:avoid}
.code{padding:12px;background:#fff} .code svg{display:block;width:100%;height:auto}
.pair{display:flex;gap:72px;padding:12px} .pair>div{width:240px} .pair svg{display:block;width:100%;height:auto}
p{margin:8px 0 0}
</style></head><body>
<h1>KernalScan scan test sheet</h1>
<p>Print at 100% or show on a second screen at full brightness. Every value is decoded by an
independent decoder before release; see README.md next to this file.</p>
$cells
</body></html>
''');
  stdout.writeln(
    'Wrote ${samples.length + 2} SVGs and test-sheet.html to ${out.path}',
  );
}
