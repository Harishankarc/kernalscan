import 'dart:async';

import 'package:flutter/widgets.dart';

import '../domain/detected_code.dart';
import 'scanner_backend.dart';

enum ScannerStatus {
  /// Not started yet / waiting for the Scan tab.
  idle,

  /// First launch: explain the camera before iOS asks.
  needsConsent,
  starting,
  running,

  /// Camera frozen behind a sheet or dialog.
  paused,

  /// Released because the tab is hidden or the app is in the background.
  stopped,
  permissionDenied,
  noCamera,
  failed,
}

/// Owns the camera lifecycle so it is started exactly when it should run:
///
///   run  ⇔  Scan tab active ∧ app in foreground ∧ no modal covering the
///           scanner ∧ permission available ∧ preview attached
///
/// All transitions go through one serialized [_reconcile] loop, so rapid
/// tab switches, lifecycle events and sheet dismissals never start the
/// camera twice. Detection delivery is gated synchronously ([holdDetections])
/// before any awaited result action.
class ScannerService extends ChangeNotifier with WidgetsBindingObserver {
  ScannerService(this.backend) {
    _subscription = backend.frames.listen(_onFrame, onError: (_) {});
  }

  final ScannerBackend backend;
  late final StreamSubscription<DetectionFrame> _subscription;

  /// Single consumer of live detections (the Scan screen).
  void Function(DetectionFrame frame)? onFrame;

  ScannerStatus _status = ScannerStatus.idle;
  ScannerStatus get status => _status;
  String? _failure;
  String? get failureDetail => _failure;

  bool _tabActive = true;
  bool _foreground = true;
  bool _viewAttached = false;
  bool _consented = false;
  int _modalDepth = 0;
  bool _accepting = true;
  bool _disposed = false;

  bool _busy = false;
  bool _again = false;

  /// Number of successful camera starts (diagnostics and tests).
  int startCount = 0;

  bool get acceptingDetections =>
      _accepting && _status == ScannerStatus.running && _modalDepth == 0;
  bool get modalOpen => _modalDepth > 0;

  void _set(ScannerStatus s, {String? failure}) {
    if (_disposed) return;
    if (_status == s && failure == _failure) return;
    _status = s;
    _failure = failure;
    notifyListeners();
  }

  void _onFrame(DetectionFrame frame) {
    if (!acceptingDetections) return;
    final codes = frame.codes.where((c) => !c.isEmptyRead).toList();
    if (codes.isEmpty) return;
    onFrame?.call(DetectionFrame(codes));
  }

  // ---- inputs -------------------------------------------------------------

  void attachView() {
    _viewAttached = true;
    _reconcile();
  }

  void setTabActive(bool active) {
    if (_tabActive == active) return;
    _tabActive = active;
    _reconcile();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // While the camera is starting, iOS shows the permission alert, which
    // makes the app briefly `inactive`. Do not tear down for that.
    if (state == AppLifecycleState.inactive &&
        _status == ScannerStatus.starting) {
      return;
    }
    final fg = state == AppLifecycleState.resumed;
    if (fg == _foreground) return;
    _foreground = fg;
    _reconcile();
  }

  /// The user tapped "Continue" on the camera explainer.
  void grantConsent() {
    _consented = true;
    _reconcile();
  }

  /// Retry after a failure, or re-check after returning from Settings.
  void retry() {
    if (_status == ScannerStatus.failed ||
        _status == ScannerStatus.noCamera ||
        _status == ScannerStatus.permissionDenied) {
      _set(ScannerStatus.idle);
    }
    _reconcile();
  }

  /// Stops delivering detections immediately (synchronous).
  void holdDetections() => _accepting = false;
  void releaseDetections() => _accepting = true;

  /// Call before showing anything that covers the scanner. Detections stop
  /// synchronously; the camera pauses. The returned token resumes scanning
  /// exactly once, however many times [ModalToken.end] is called.
  ModalToken beginModal() {
    _modalDepth++;
    holdDetections();
    _reconcile();
    return ModalToken._(this);
  }

  void _endModal() {
    if (_modalDepth == 0) return;
    _modalDepth--;
    if (_modalDepth == 0) releaseDetections();
    _reconcile();
  }

  // ---- reconcile ----------------------------------------------------------

  bool get _shouldRun =>
      _tabActive && _foreground && _viewAttached && _modalDepth == 0;

  Future<void> _reconcile() async {
    if (_disposed) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await _step();
      } while (_again && !_disposed);
    } finally {
      _busy = false;
    }
  }

  Future<void> _step() async {
    final cameraLive =
        _status == ScannerStatus.running || _status == ScannerStatus.paused;
    if (!_shouldRun) {
      final onlyCovered =
          _modalDepth > 0 && _tabActive && _foreground && _viewAttached;
      if (onlyCovered) {
        if (_status == ScannerStatus.running) {
          await backend.pause();
          _set(ScannerStatus.paused);
        }
      } else if (cameraLive) {
        await backend.stop();
        _set(ScannerStatus.stopped);
      }
      return;
    }
    if (_status == ScannerStatus.running) return;
    if (_status == ScannerStatus.noCamera || _status == ScannerStatus.failed) {
      return; // wait for retry()
    }

    final auth = await backend.authorization();
    if (auth == CameraAuthorization.denied) {
      if (cameraLive) await backend.stop();
      _set(ScannerStatus.permissionDenied);
      return;
    }
    if (auth == CameraAuthorization.authorized) _consented = true;
    if (!_consented) {
      _set(ScannerStatus.needsConsent);
      return;
    }

    _set(ScannerStatus.starting);
    try {
      await backend.start();
      if (_disposed) return;
      startCount++;
      _set(ScannerStatus.running);
      if (!_shouldRun) _again = true; // something changed while starting
    } on ScannerStartException catch (e) {
      _set(switch (e.kind) {
        StartFailureKind.permissionDenied => ScannerStatus.permissionDenied,
        StartFailureKind.noCamera => ScannerStatus.noCamera,
        StartFailureKind.other => ScannerStatus.failed,
      }, failure: e.detail);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription.cancel();
    unawaited(backend.dispose());
    super.dispose();
  }
}

class ModalToken {
  ModalToken._(this._service);
  final ScannerService _service;
  bool _ended = false;

  bool get ended => _ended;

  void end() {
    if (_ended) return;
    _ended = true;
    _service._endModal();
  }
}
