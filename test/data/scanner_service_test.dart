import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/features/scanner/data/scanner_backend.dart';
import 'package:kernalscan/features/scanner/data/scanner_service.dart';
import 'package:kernalscan/features/scanner/domain/code_format.dart';
import 'package:kernalscan/features/scanner/domain/detected_code.dart';
import 'package:kernalscan/preview/preview_backend.dart';

Future<void> settle() => Future<void>.delayed(
  Duration.zero,
).then((_) => Future<void>.delayed(Duration.zero));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeScannerBackend b;
  late ScannerService s;

  Future<void> boot({
    CameraAuthorization auth = CameraAuthorization.authorized,
  }) async {
    b = FakeScannerBackend(auth: auth);
    s = ScannerService(b);
    s.attachView();
    await settle();
  }

  tearDown(() => s.dispose());

  test('starts once when the view attaches on the Scan tab', () async {
    await boot();
    expect(s.status, ScannerStatus.running);
    expect(b.startCalls, 1);
  });

  test('rapid tab switching never starts twice and ends stopped', () async {
    await boot();
    for (var i = 0; i < 10; i++) {
      s.setTabActive(false);
      s.setTabActive(true);
    }
    s.setTabActive(false);
    await settle();
    await settle();
    expect(s.status, ScannerStatus.stopped);
    expect(b.running, isFalse);
    // Never more starts than stops+1 (no overlapping sessions).
    expect(b.startCalls - b.stopCalls, lessThanOrEqualTo(1));
    s.setTabActive(true);
    await settle();
    expect(s.status, ScannerStatus.running);
    expect(b.running, isTrue);
  });

  test('background stops; foreground restarts', () async {
    await boot();
    s.didChangeAppLifecycleState(AppLifecycleState.paused);
    await settle();
    expect(s.status, ScannerStatus.stopped);
    expect(b.stopCalls, 1);
    s.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await settle();
    expect(s.status, ScannerStatus.running);
    expect(b.startCalls, 2);
  });

  test('interruption (inactive) stops the running camera', () async {
    await boot();
    s.didChangeAppLifecycleState(AppLifecycleState.inactive);
    await settle();
    expect(s.status, ScannerStatus.stopped);
  });

  test('modal: detections held synchronously, resume exactly once', () async {
    await boot();
    final got = <DetectionFrame>[];
    s.onFrame = got.add;
    b.emit(const [DetectedCode(value: '1', format: CodeFormat.qr)]);
    await settle();
    expect(got, hasLength(1));

    final token = s.beginModal();
    // Synchronously gated, before any await.
    expect(s.acceptingDetections, isFalse);
    b.emit(const [DetectedCode(value: '2', format: CodeFormat.qr)]);
    await settle();
    expect(got, hasLength(1));
    expect(s.status, ScannerStatus.paused);
    expect(b.pauseCalls, 1);

    token.end();
    token.end(); // dismissal + Scan Next both firing must not double-resume
    await settle();
    expect(s.status, ScannerStatus.running);
    expect(b.startCalls, 2); // initial + one resume
    b.emit(const [DetectedCode(value: '3', format: CodeFormat.qr)]);
    await settle();
    expect(got, hasLength(2));
  });

  test('nested modals resume only after the last closes', () async {
    await boot();
    final t1 = s.beginModal();
    final t2 = s.beginModal();
    await settle();
    t1.end();
    await settle();
    expect(s.status, ScannerStatus.paused);
    t2.end();
    await settle();
    expect(s.status, ScannerStatus.running);
    expect(b.startCalls, 2);
  });

  test('empty reads are ignored', () async {
    await boot();
    final got = <DetectionFrame>[];
    s.onFrame = got.add;
    b.emit(const [DetectedCode(value: '', format: CodeFormat.qr)]);
    await settle();
    expect(got, isEmpty);
  });

  test('first launch asks for consent before the system prompt', () async {
    await boot(auth: CameraAuthorization.notDetermined);
    expect(s.status, ScannerStatus.needsConsent);
    expect(b.startCalls, 0);
    s.grantConsent();
    await settle();
    expect(b.startCalls, 1);
    expect(s.status, ScannerStatus.running);
  });

  test(
    'inactive while the permission alert shows does not tear down',
    () async {
      b = FakeScannerBackend(auth: CameraAuthorization.notDetermined)
        ..startGate = Completer<void>();
      s = ScannerService(b)..attachView();
      await settle();
      s.grantConsent();
      await settle();
      expect(s.status, ScannerStatus.starting); // system alert is showing
      s.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await settle();
      b.startGate!.complete(); // user tapped Allow
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(b.stopCalls, 0);
      expect(s.status, ScannerStatus.running);
    },
  );

  test(
    'permission denied → panel; returning from Settings re-checks',
    () async {
      await boot(auth: CameraAuthorization.denied);
      expect(s.status, ScannerStatus.permissionDenied);
      expect(b.startCalls, 0);
      // User enables camera in Settings and comes back.
      b.auth = CameraAuthorization.authorized;
      s.didChangeAppLifecycleState(AppLifecycleState.inactive);
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(s.status, ScannerStatus.running);
    },
  );

  test('denied at the system prompt', () async {
    b = FakeScannerBackend(
      auth: CameraAuthorization.notDetermined,
      authAfterPrompt: CameraAuthorization.denied,
    );
    s = ScannerService(b)..attachView();
    await settle();
    s.grantConsent();
    await settle();
    expect(s.status, ScannerStatus.permissionDenied);
  });

  test('no camera and generic failures wait for retry', () async {
    b = FakeScannerBackend()..failNextStart = StartFailureKind.noCamera;
    s = ScannerService(b)..attachView();
    await settle();
    expect(s.status, ScannerStatus.noCamera);
    s.setTabActive(false);
    s.setTabActive(true);
    await settle();
    expect(s.status, ScannerStatus.noCamera); // no silent retry loop
    s.retry();
    await settle();
    expect(s.status, ScannerStatus.running);

    b.failNextStart = StartFailureKind.other;
    s.setTabActive(false);
    await settle();
    s.setTabActive(true);
    await settle();
    expect(s.status, ScannerStatus.failed);
    expect(s.failureDetail, 'simulated');
  });

  test('dispose releases the backend', () async {
    await boot();
    s.dispose();
    s = ScannerService(FakeScannerBackend()); // for tearDown
  });
}
