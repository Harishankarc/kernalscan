// LAYOUT PREVIEWS: simulated camera, not hardware tests.
//
// Renders every screen to PNG for visual review with long data, large text,
// light/dark and compact/Pro Max sizes. The camera area is a flat placeholder
// labelled "PREVIEW · simulated camera"; codes are injected by the test.
//
//   $env:KS_PREVIEWS = "1"; flutter test test/previews; Remove-Item Env:KS_PREVIEWS
//
// Output: build/previews/*.png. Text uses Segoe UI from Windows as a
// stand-in for San Francisco (preview only; nothing is bundled).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/app/app.dart';
import 'package:kernalscan/features/batch/ui/batch_review_screen.dart';
import 'package:kernalscan/features/catalog/domain/product.dart';
import 'package:kernalscan/features/catalog/ui/catalog_screen.dart';
import 'package:kernalscan/features/history/domain/scan_record.dart';
import 'package:kernalscan/features/scanner/data/scanner_backend.dart';
import 'package:kernalscan/features/scanner/domain/code_format.dart';
import 'package:kernalscan/features/scanner/ui/scan_screen.dart';

import '../support/harness.dart';

final _enabled = Platform.environment['KS_PREVIEWS'] == '1';

Future<void> _loadFonts() async {
  Future<ByteData> f(String p) async =>
      ByteData.sublistView(File(p).readAsBytesSync());
  const win = r'C:\Windows\Fonts';
  for (final family in [
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    '.SF Pro Text',
    '.SF Pro Display',
    '.SF UI Text',
    '.SF UI Display',
    'Roboto',
  ]) {
    final l = FontLoader(family)
      ..addFont(f('$win/segoeui.ttf'))
      ..addFont(f('$win/seguisb.ttf'))
      ..addFont(f('$win/segoeuib.ttf'));
    await l.load();
  }
  final pkgs = File('.dart_tool/package_config.json').readAsStringSync();
  final m = RegExp(
    r'"rootUri":\s*"file:///([^"]*cupertino_icons[^"]*)"',
  ).firstMatch(pkgs)!;
  await (FontLoader(
        'packages/cupertino_icons/CupertinoIcons',
      )..addFont(f('${Uri.decodeFull(m.group(1)!)}/assets/CupertinoIcons.ttf')))
      .load();
  final flutterRoot = File(Platform.resolvedExecutable)
      .parent
      .parent
      .parent
      .parent
      .parent
      .parent
      .path; // bin/cache/dart-sdk/bin/dart(.exe)
  final mi =
      '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf';
  if (File(mi).existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(f(mi))).load();
  }
}

Future<void> _snap(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 50));
  final el = find.byType(KernalScanApp).evaluate().single;
  await tester.runAsync(() async {
    final img = await captureImage(el);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final out = File('build/previews/$name.png')..createSync(recursive: true);
    out.writeAsBytesSync(bytes!.buffer.asUint8List());
    img.dispose();
  });
}

ScanScreenState _scan(WidgetTester t) =>
    t.state<ScanScreenState>(find.byType(ScanScreen));

Future<void> _emit(
  WidgetTester t,
  Harness h,
  List<(String, CodeFormat, Offset)> codes,
) async {
  final st = _scan(t);
  h.backend.emit([
    for (final (v, f, o) in codes)
      codeAt(v, st.guide.center + o, st.viewSize, format: f),
  ]);
  await t.pump();
  await t.pump();
}

const _longText =
    'KS-LOT-2026-12-16/WAREHOUSE-NORTH/AISLE-07/BAY-14/SHELF-B3/BIN-0042\n'
    'Serial: 000981723400019872; Batch: 2026W50; Expires: 2028-06-30\n'
    'Notes: fragile, keep upright, do not stack more than four cartons high.';

Future<void> _seedHistory(Harness h) async {
  final now = h.clock.value;
  final recs = [
    ScanRecord(
      id: '1',
      value: '4006381333931',
      format: CodeFormat.ean13,
      scannedAt: now.subtract(const Duration(minutes: 3)),
      favorite: true,
      label: 'Pen, blue',
    ),
    ScanRecord(
      id: '2',
      value:
          'https://example.com/products/very-long-path/with/many/segments?ref=shelf-label&utm=none',
      format: CodeFormat.qr,
      scannedAt: now.subtract(const Duration(minutes: 41)),
    ),
    ScanRecord(
      id: '3',
      value: 'KS-000042',
      format: CodeFormat.code128,
      scannedAt: now.subtract(const Duration(hours: 2)),
      source: ScanSource.batch,
      quantity: 12,
    ),
    ScanRecord(
      id: '4',
      value: 'WIFI:T:WPA;S:Kernalscape Guest;P:correct-horse;;',
      format: CodeFormat.qr,
      scannedAt: now.subtract(const Duration(days: 1, hours: 1)),
      favorite: true,
    ),
    ScanRecord(
      id: '5',
      value: _longText,
      format: CodeFormat.dataMatrix,
      scannedAt: now.subtract(const Duration(days: 1, hours: 3)),
      label: 'Inbound pallet label from the north warehouse',
    ),
    ScanRecord(
      id: '6',
      value: '0012345678905',
      format: CodeFormat.ean13,
      scannedAt: now.subtract(const Duration(days: 6)),
    ),
    ScanRecord(
      id: '7',
      value: 'PDF417 DRIVER LICENCE-LIKE PAYLOAD 00112233',
      format: CodeFormat.pdf417,
      scannedAt: now.subtract(const Duration(days: 9)),
    ),
  ];
  await h.services.history.addAll(recs);
}

Future<void> _seedCatalog(Harness h) async {
  await h.catalogRepo.upsertAll(const [
    Product(
      barcode: '4006381333931',
      name: 'Ballpoint pen, blue, medium tip, box of 10',
      sku: 'PEN-BLU-10',
      unit: 'box',
      price: '4.90',
    ),
    Product(
      barcode: '012345678905',
      name: 'Green tea 20 bags',
      sku: 'TEA-GRN-20',
      unit: 'pcs',
    ),
    Product(
      barcode: 'KS-000042',
      name: 'Storage bin, grey',
      sku: 'BIN-42',
      unit: 'pcs',
    ),
  ]);
  await h.services.catalog.load();
}

typedef Scene = Future<void> Function(WidgetTester t, Harness h);

void main() {
  setUpAll(() async {
    if (_enabled) await _loadFonts();
  });

  void scene(
    String name,
    Scene body, {
    Device device = Device.pro,
    double text = 1.0,
    Brightness brightness = Brightness.light,
    CameraAuthorization auth = CameraAuthorization.authorized,
    Map<String, Object> prefs = const {},
  }) {
    testWidgets(name, skip: !_enabled, (t) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
      final h = await Harness.create(auth: auth, prefs: prefs);
      await pumpApp(
        t,
        h,
        device: device,
        textScale: text,
        platformBrightness: brightness,
        dpr: 3,
      );
      await t.pumpAndSettle();
      await body(t, h);
      await _snap(t, name);
    });
  }

  Future<void> tab(WidgetTester t, String label) async {
    await t.tap(find.text(label).last);
    await t.pumpAndSettle();
  }

  // Scanner
  scene('01_scan_idle_pro', (t, h) async {});
  scene('02_scan_idle_se', (t, h) async {}, device: Device.se);
  scene('03_scan_two_codes_picker_promax', (t, h) async {
    await _emit(t, h, [
      ('4006381333931', CodeFormat.ean13, const Offset(-80, 0)),
      ('KS-000042', CodeFormat.code128, const Offset(80, 10)),
    ]);
  }, device: Device.proMax);
  scene('04_scan_large_text_se', (t, h) async {}, device: Device.se, text: 2.0);
  scene(
    '05_scan_permission_denied',
    (t, h) async {},
    auth: CameraAuthorization.denied,
  );
  scene(
    '06_scan_consent',
    (t, h) async {},
    auth: CameraAuthorization.notDetermined,
    device: Device.se,
  );

  // Result
  scene('10_result_ean_upc_product', (t, h) async {
    await _seedCatalog(h);
    await _emit(t, h, [('0012345678905', CodeFormat.ean13, Offset.zero)]);
    await t.pumpAndSettle();
  });
  scene('11_result_long_text_dark', (t, h) async {
    await _emit(t, h, [(_longText * 3, CodeFormat.dataMatrix, Offset.zero)]);
    await t.pumpAndSettle();
  }, brightness: Brightness.dark);
  scene('12_result_link', (t, h) async {
    await _emit(t, h, [
      (
        'https://bank.example@login.example.net/verify?session=12345',
        CodeFormat.qr,
        Offset.zero,
      ),
    ]);
    await t.pumpAndSettle();
  });
  scene(
    '13_result_wifi_large_text_se',
    (t, h) async {
      await _emit(t, h, [
        (
          'WIFI:T:WPA;S:Kernalscape Guest;P:correct-horse;;',
          CodeFormat.qr,
          Offset.zero,
        ),
      ]);
      await t.pumpAndSettle();
    },
    device: Device.se,
    text: 1.6,
    prefs: {'save_history': false},
  );

  // Batch
  Future<void> batch(WidgetTester t, Harness h) async {
    await _seedCatalog(h);
    await t.tap(find.text('Batch'));
    await t.pumpAndSettle();
    for (final (v, f) in [
      ('4006381333931', CodeFormat.ean13),
      ('KS-000042', CodeFormat.code128),
      ('0012345678905', CodeFormat.ean13),
      ('Lot 2026-12, "quoted", =SUM(A1)', CodeFormat.qr),
    ]) {
      h.clock.advance(const Duration(seconds: 1));
      await _emit(t, h, [(v, f, Offset.zero)]);
    }
    h.services.batch.increment(h.services.batch.session.lines.first.key);
    h.services.batch.session.setQuantity(
      h.services.batch.session.lines[1].key,
      24,
    );
    await t.pumpAndSettle();
  }

  scene('20_batch_tray', batch);
  scene('21_batch_tray_large_text_se', batch, device: Device.se, text: 1.8);
  scene('22_batch_review', (t, h) async {
    await batch(t, h);
    await t.tap(find.text('Finish'));
    await t.pumpAndSettle();
    expect(find.byType(BatchReviewScreen), findsOneWidget);
  });
  scene(
    '23_batch_review_dark_promax',
    (t, h) async {
      await batch(t, h);
      await t.tap(find.text('Finish'));
      await t.pumpAndSettle();
    },
    brightness: Brightness.dark,
    device: Device.proMax,
  );
  scene('24_export_sheet', (t, h) async {
    await batch(t, h);
    await t.tap(find.text('Finish'));
    await t.pumpAndSettle();
    await t.tap(find.text('Export…'));
    await t.pumpAndSettle();
  });

  // History
  scene('30_history_light', (t, h) async {
    await _seedHistory(h);
    await tab(t, 'History');
  });
  scene('31_history_dark', (t, h) async {
    await _seedHistory(h);
    await tab(t, 'History');
  }, brightness: Brightness.dark);
  scene(
    '32_history_large_text_se',
    (t, h) async {
      await _seedHistory(h);
      await tab(t, 'History');
    },
    device: Device.se,
    text: 2.0,
  );
  scene('33_history_empty', (t, h) async => tab(t, 'History'));
  scene('34_history_detail', (t, h) async {
    await _seedHistory(h);
    await tab(t, 'History');
    await t.tap(find.text('Inbound pallet label from the north warehouse'));
    await t.pumpAndSettle();
  });
  scene('35_history_no_match', (t, h) async {
    await _seedHistory(h);
    await tab(t, 'History');
    await t.enterText(find.byType(CupertinoSearchTextField), 'zzz-nothing');
    await t.pumpAndSettle();
  });

  // Create, Settings, Catalogue
  scene('40_create_wifi', (t, h) async {
    await tab(t, 'Create');
    await t.tap(find.text('Wi-Fi'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byType(CupertinoTextField).at(0),
      'Kernalscape Guest',
    );
    await t.enterText(find.byType(CupertinoTextField).at(1), 'correct-horse');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
  });
  scene('41_create_text_dark', (t, h) async {
    await tab(t, 'Create');
    await t.enterText(find.byType(CupertinoTextField).first, 'KS-000042');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
  }, brightness: Brightness.dark);
  scene('50_settings', (t, h) async => tab(t, 'Settings'));
  scene(
    '51_settings_dark_large',
    (t, h) async => tab(t, 'Settings'),
    brightness: Brightness.dark,
    text: 1.6,
  );
  scene('52_catalogue', (t, h) async {
    await _seedCatalog(h);
    await tab(t, 'Settings');
    await t.ensureVisible(find.text('Product catalogue'));
    await t.pumpAndSettle();
    await t.drag(find.byType(Scrollable).last, const Offset(0, 300));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Product catalogue'));
    await t.drag(find.byType(Scrollable).last, const Offset(0, 250));
    await t.pumpAndSettle();
    await t.tap(find.text('Product catalogue'));
    await t.pumpAndSettle();
    expect(find.byType(CatalogScreen), findsOneWidget);
  });
}
