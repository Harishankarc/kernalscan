// Widget tests with a SIMULATED scanner (FakeScannerBackend). They verify
// app logic and layout, not camera hardware.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/features/result/result_sheet.dart';
import 'package:kernalscan/features/scanner/data/scanner_backend.dart';
import 'package:kernalscan/features/scanner/data/scanner_service.dart';
import 'package:kernalscan/features/scanner/domain/code_format.dart';
import 'package:kernalscan/features/scanner/ui/scan_screen.dart';

import '../support/harness.dart';

ScanScreenState scanState(WidgetTester t) =>
    t.state<ScanScreenState>(find.byType(ScanScreen));

Future<void> showCode(
  WidgetTester tester,
  Harness h,
  String value, {
  CodeFormat format = CodeFormat.ean13,
  Offset offset = Offset.zero,
}) async {
  final st = scanState(tester);
  h.backend.emit([
    codeAt(value, st.guide.center + offset, st.viewSize, format: format),
  ]);
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  late List<MethodCall> clipboard;

  setUp(() {
    clipboard = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') clipboard.add(call);
          return null;
        });
  });

  testWidgets('opens straight on the live scanner', (tester) async {
    final h = await Harness.create();
    await pumpApp(tester, h);
    expect(find.byType(ScanScreen), findsOneWidget);
    expect(find.text('Align the code inside the frame'), findsOneWidget);
    expect(h.scanner.status, ScannerStatus.running);
    expect(h.backend.startCalls, 1);
  });

  testWidgets(
    'scan → result sheet (exact value) → Copy → Scan Next resumes once',
    (tester) async {
      final h = await Harness.create();
      await pumpApp(tester, h);
      await showCode(tester, h, '0012345678905');

      expect(find.byType(ResultSheet), findsOneWidget);
      expect(find.text('0012345678905'), findsOneWidget);
      expect(find.text('012345678905'), findsOneWidget); // UPC-A form, separate
      expect(h.scanner.status, ScannerStatus.paused);
      expect(h.scanner.acceptingDetections, isFalse);
      expect(h.services.history.records.single.value, '0012345678905');

      // Detections while the sheet is open are ignored.
      await showCode(tester, h, '4006381333931');
      expect(find.text('4006381333931'), findsNothing);

      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(clipboard.single.arguments['text'], '0012345678905');
      expect(find.text('Copied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));

      final startsBefore = h.backend.startCalls;
      await tester.tap(find.text('Scan Next'));
      await tester.pumpAndSettle();
      expect(find.byType(ResultSheet), findsNothing);
      expect(h.scanner.status, ScannerStatus.running);
      expect(h.backend.startCalls, startsBefore + 1);

      // The next item scans immediately.
      await showCode(tester, h, '4006381333931');
      expect(find.text('4006381333931'), findsOneWidget);
    },
  );

  testWidgets('dismissing by drag resumes exactly once', (tester) async {
    final h = await Harness.create();
    await pumpApp(tester, h);
    await showCode(tester, h, 'KS-000042', format: CodeFormat.code128);
    final startsBefore = h.backend.startCalls;
    await tester.drag(find.byType(ResultSheet), const Offset(0, 700));
    await tester.pumpAndSettle();
    expect(find.byType(ResultSheet), findsNothing);
    expect(h.scanner.status, ScannerStatus.running);
    expect(h.backend.startCalls, startsBefore + 1);
  });

  testWidgets('links are never opened without tap + confirmation', (
    tester,
  ) async {
    final h = await Harness.create();
    await pumpApp(tester, h);
    await showCode(tester, h, 'https://example.com/', format: CodeFormat.qr);
    expect(find.text('example.com'), findsWidgets);
    expect(h.links.opened, isEmpty);
    await tester.tap(find.text('Open in Browser…'));
    await tester.pumpAndSettle();
    expect(h.links.opened, isEmpty); // confirmation first
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(h.links.opened.single.toString(), 'https://example.com/');
  });

  testWidgets('non-web schemes are shown as text only', (tester) async {
    final h = await Harness.create();
    await pumpApp(tester, h);
    await showCode(tester, h, 'javascript:alert(1)', format: CodeFormat.qr);
    expect(find.text('Open in Browser…'), findsNothing);
    expect(find.text('javascript:alert(1)'), findsOneWidget);
  });

  testWidgets('history off: not saved, Favorite saves explicitly', (
    tester,
  ) async {
    final h = await Harness.create(prefs: {'save_history': false});
    await pumpApp(tester, h);
    await showCode(tester, h, '4006381333931');
    expect(h.services.history.records, isEmpty);
    expect(find.textContaining('History is off'), findsOneWidget);
    await tester.tap(find.text('Favorite'));
    await tester.pumpAndSettle();
    expect(h.services.history.records.single.favorite, isTrue);
    expect(find.text('Favorited'), findsOneWidget);
  });

  testWidgets('two codes at equal distance → picker, no auto-pick', (
    tester,
  ) async {
    final h = await Harness.create();
    await pumpApp(tester, h);
    final st = scanState(tester);
    h.backend.emit([
      codeAt(
        'LEFT-1',
        st.guide.center - const Offset(70, 0),
        st.viewSize,
        format: CodeFormat.code128,
      ),
      codeAt(
        'RIGHT-2',
        st.guide.center + const Offset(70, 0),
        st.viewSize,
        format: CodeFormat.code128,
      ),
    ]);
    await tester.pump();
    await tester.pump();
    expect(find.byType(ResultSheet), findsNothing);
    expect(find.text('Choose'), findsOneWidget);
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RIGHT-2').last);
    await tester.pumpAndSettle();
    expect(find.byType(ResultSheet), findsOneWidget);
  });

  testWidgets('switching tabs stops the camera; returning restarts it', (
    tester,
  ) async {
    final h = await Harness.create();
    await pumpApp(tester, h);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(h.scanner.status, ScannerStatus.stopped);
    expect(h.backend.running, isFalse);
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    expect(h.scanner.status, ScannerStatus.running);
    expect(h.backend.startCalls, 2);
  });

  testWidgets(
    'permission denied: explains, opens Settings, History reachable',
    (tester) async {
      final h = await Harness.create(auth: CameraAuthorization.denied);
      await pumpApp(tester, h);
      await tester.pumpAndSettle();
      expect(find.text('Camera access is off'), findsOneWidget);
      expect(h.backend.startCalls, 0);
      await tester.tap(find.text('Open Settings'));
      await tester.pump();
      expect(h.links.settingsOpened, 1);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.text('No scans yet'), findsOneWidget);
    },
  );

  testWidgets('first run asks in context before the system prompt', (
    tester,
  ) async {
    final h = await Harness.create(auth: CameraAuthorization.notDetermined);
    await pumpApp(tester, h);
    await tester.pumpAndSettle();
    expect(find.text('Scan with your camera'), findsOneWidget);
    expect(h.backend.startCalls, 0);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(h.scanner.status, ScannerStatus.running);
  });

  testWidgets('batch: held code counts once, leaves and returns, +1, Undo', (
    tester,
  ) async {
    final h = await Harness.create();
    await pumpApp(tester, h);
    await tester.tap(find.text('Batch'));
    await tester.pumpAndSettle();

    // Held still for 5 s with detections every 150 ms.
    for (var i = 0; i < 34; i++) {
      h.clock.advance(const Duration(milliseconds: 150));
      await showCode(tester, h, '4006381333931');
    }
    expect(h.services.batch.session.totalUnits, 1);
    expect(find.text('1 unit · 1 unique'), findsOneWidget);
    expect(find.byType(ResultSheet), findsNothing); // camera keeps running

    // Another item scans immediately.
    h.clock.advance(const Duration(milliseconds: 150));
    await showCode(tester, h, 'KS-000042', format: CodeFormat.code128);
    expect(h.services.batch.session.uniqueCount, 2);

    // First item leaves for 2.5 s of running camera and returns.
    h.clock.advance(const Duration(milliseconds: 2500));
    await showCode(tester, h, '4006381333931');
    expect(h.services.batch.session.totalUnits, 3);

    await tester.tap(find.text('+1'));
    await tester.pump();
    expect(h.services.batch.session.totalUnits, 4);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(h.services.batch.session.totalUnits, 3);

    // The batch survives switching back to Single.
    await tester.tap(find.text('Single'));
    await tester.pumpAndSettle();
    expect(find.text('Batch · 3'), findsOneWidget);
  });
}
