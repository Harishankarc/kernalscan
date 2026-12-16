import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme/ks_colors.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../../batch/domain/batch_session.dart';
import '../../batch/ui/batch_review_screen.dart';
import '../../batch/ui/batch_tray.dart';
import '../../history/data/history_store.dart';
import '../../history/domain/scan_record.dart';
import '../../result/result_sheet.dart';
import '../data/scanner_backend.dart';
import '../data/scanner_service.dart';
import '../domain/detected_code.dart';
import '../domain/payload.dart';
import '../domain/selection.dart';
import 'scan_overlay.dart';

enum ScanMode { single, batch }

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => ScanScreenState();
}

class ScanScreenState extends State<ScanScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  ScanMode _mode = ScanMode.single;
  Size _viewSize = Size.zero;
  Rect _guide = Rect.zero;
  List<PlacedCode> _placed = const [];
  DateTime _placedAt = DateTime.fromMillisecondsSinceEpoch(0);
  List<PlacedCode> _ambiguous = const [];
  Timer? _staleTimer;
  ScannerStatus? _lastStatus;
  double? _zoomStart;
  bool _delivering = false;

  late AppServices _s;

  ScanMode get mode => _mode;

  /// Guide rectangle in view coordinates (tests place simulated codes in it).
  @visibleForTesting
  Rect get guide => _guide;

  @visibleForTesting
  Size get viewSize => _viewSize;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _s = AppScope.of(context);
  }

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    final s = AppScope.read(context);
    s.scanner
      ..onFrame = _onFrame
      ..addListener(_onScannerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) s.scanner.attachView();
    });
    _staleTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_placed.isNotEmpty &&
          _s.now().difference(_placedAt) > const Duration(milliseconds: 700)) {
        setState(() {
          _placed = const [];
          _ambiguous = const [];
        });
      }
    });
  }

  @override
  void dispose() {
    _staleTimer?.cancel();
    _s.scanner
      ..onFrame = null
      ..removeListener(_onScannerChanged);
    _pulse.dispose();
    super.dispose();
  }

  void _onScannerChanged() {
    final st = _s.scanner.status;
    if (st == ScannerStatus.running && _lastStatus != ScannerStatus.running) {
      // Time spent paused/stopped is never "absence" for batch counting.
      _s.batch.cameraResumed(_s.now());
    }
    _lastStatus = st;
    if (mounted) setState(() {});
  }

  // ---- detection ----------------------------------------------------------

  void _onFrame(DetectionFrame frame) {
    if (!mounted || _viewSize.isEmpty) return;
    final now = _s.now();
    final placed = placeCodes(frame.codes, _viewSize);
    final sel = selectCode(placed, _guide);
    setState(() {
      _placed = placed;
      _placedAt = now;
      _ambiguous = sel is AmbiguousSelection ? sel.candidates : const [];
    });
    if (_mode == ScanMode.single) {
      if (sel is ClearSelection) _deliver(sel.code.code);
      return;
    }
    _s.batch.countAllInView = _s.settings.value.batchCountAll;
    _s.batch.policy = _s.settings.value.duplicatePolicy;
    final events = _s.batch.onFrame(placed, sel, now);
    if (events.isNotEmpty) _celebrate();
  }

  void _celebrate() {
    unawaited(_s.haptics.success());
    _pulse.forward(from: 0);
  }

  /// Single mode: pause detection *first*, then show the result. Resumes
  /// exactly once when the sheet closes.
  Future<void> _deliver(
    DetectedCode code, {
    ScanSource source = ScanSource.camera,
  }) async {
    if (_delivering) return;
    _delivering = true;
    final token = _s.scanner.beginModal(); // holds detections synchronously
    try {
      _celebrate();
      final record = ScanRecord(
        id: newId(),
        value: code.value,
        format: code.format,
        scannedAt: _s.now(),
        source: source,
      );
      final settings = _s.settings.value;
      final save = shouldAutoSave(settings, code.value);
      if (save) await _s.history.add(record);
      String? reason;
      if (!save) {
        reason = !settings.saveHistory
            ? 'History is off, so this scan isn’t saved. Tap Favorite to keep it.'
            : 'Contains a password or secret, so it isn’t saved. Tap Favorite to keep it.';
      }
      if (!mounted) return;
      setState(() {
        _placed = const [];
        _ambiguous = const [];
      });
      await showResultSheet(
        context,
        record: record,
        saved: save,
        notSavedReason: reason,
      );
    } finally {
      _delivering = false;
      token.end();
    }
  }

  Future<void> _chooseAmong(List<PlacedCode> candidates) async {
    final token = _s.scanner.beginModal();
    DetectedCode? chosen;
    try {
      chosen = await showCodePicker(context, [
        for (final c in candidates) c.code,
      ]);
    } finally {
      token.end();
    }
    if (chosen != null && mounted) await _handleChosen(chosen);
  }

  Future<void> _handleChosen(DetectedCode code, {ScanSource? source}) async {
    if (_mode == ScanMode.batch) {
      _s.batch.addExplicit([(code.value, code.format)], _s.now());
      _celebrate();
    } else {
      await _deliver(code, source: source ?? ScanSource.camera);
    }
  }

  void _onTapPreview(Offset p) {
    for (final c in _placed) {
      if (c.hitTest(p)) {
        _s.haptics.selection();
        _handleChosen(c.code);
        return;
      }
    }
  }

  // ---- image import -------------------------------------------------------

  Future<void> _importImage() async {
    final token = _s.scanner.beginModal();
    List<DetectedCode> codes;
    String? path;
    try {
      path = await _s.media.pickImage();
      if (path == null) return; // cancelled
      codes = await _s.scanner.backend.analyzeImage(path);
    } on Object {
      if (mounted) {
        await showNotice(
          context,
          title: 'Couldn’t read the image',
          message:
              'iOS could not analyze this image. Try a sharper photo or a screenshot of the code.',
        );
      }
      return;
    } finally {
      if (path != null) unawaited(_s.files.deleteQuietly(path));
      token.end();
    }
    if (!mounted) return;
    final unique = <String, DetectedCode>{
      for (final c in codes.where((c) => !c.isEmptyRead)) c.key: c,
    }.values.toList();
    if (unique.isEmpty) {
      await showNotice(
        context,
        title: 'No code found',
        message:
            'KernalScan didn’t find a supported barcode or QR code in that image.',
      );
      return;
    }
    if (_mode == ScanMode.batch) {
      _s.batch.addExplicit([
        for (final c in unique) (c.value, c.format),
      ], _s.now());
      _celebrate();
      if (mounted) {
        showToast(
          context,
          unique.length == 1
              ? 'Added 1 code from the image'
              : 'Added ${unique.length} codes from the image',
        );
      }
      return;
    }
    if (unique.length == 1) {
      await _deliver(unique.first, source: ScanSource.image);
      return;
    }
    final t2 = _s.scanner.beginModal();
    DetectedCode? chosen;
    try {
      chosen = await showCodePicker(context, unique);
    } finally {
      t2.end();
    }
    if (chosen != null && mounted) {
      await _deliver(chosen, source: ScanSource.image);
    }
  }

  // ---- batch --------------------------------------------------------------

  Future<void> openReview() async {
    final token = _s.scanner.beginModal();
    try {
      await Navigator.of(context).push(
        CupertinoPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => const BatchReviewScreen(),
        ),
      );
    } finally {
      token.end();
    }
  }

  void _setMode(ScanMode m) {
    if (m == _mode) return;
    _s.haptics.selection();
    setState(() {
      _mode = m;
      _placed = const [];
      _ambiguous = const [];
    });
  }

  // ---- layout -------------------------------------------------------------

  Rect _computeGuide(Size size, EdgeInsets pad, double bottomReserve) {
    final top = pad.top + 64;
    final bottom = size.height - pad.bottom - bottomReserve;
    final avail = math.max(120.0, bottom - top - 40);
    final w = math.min(size.width - 2 * KsSpace.xl, 340.0);
    final h = math.min(w * 0.66, avail);
    final cy = top + (bottom - top - 40) / 2;
    return Rect.fromCenter(
      center: Offset(size.width / 2, cy),
      width: w,
      height: h,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final status = s.scanner.status;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final pad = MediaQuery.paddingOf(context);
    final batchMode = _mode == ScanMode.batch;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            final controlsH = 72.0 * math.min(textScale, 1.4);
            final trayH = batchMode
                ? (textScale > 1.3 ? 168.0 : 132.0) * math.min(textScale, 1.6)
                : 0.0;
            final trayTop = size.height - pad.bottom - controlsH - trayH;
            final guide = _computeGuide(size, pad, controlsH + trayH);
            // Hide the hint rather than let it slide under the batch tray.
            final hintFits =
                !batchMode ||
                guide.bottom + KsSpace.m + 56 * math.min(textScale, 2) <=
                    trayTop;
            _viewSize = size;
            _guide = guide;
            final previewReady =
                status == ScannerStatus.running ||
                status == ScannerStatus.paused;

            return Stack(
              fit: StackFit.expand,
              children: [
                // Camera preview; the scan window equals the visible guide.
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: s.scanner.backend.buildPreview(scanWindow: guide),
                  ),
                ),
                if (previewReady)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapUp: (d) => _onTapPreview(d.localPosition),
                      onScaleStart: (_) =>
                          _zoomStart = s.scanner.backend.zoom.value,
                      onScaleUpdate: (d) {
                        final z0 = _zoomStart;
                        if (z0 == null || d.pointerCount < 2) return;
                        final next = (z0 + math.log(d.scale) / math.ln2 * 0.35)
                            .clamp(0.0, 1.0);
                        s.scanner.backend.setZoom(next);
                      },
                      child: AnimatedBuilder(
                        animation: _pulse,
                        builder: (_, _) => CustomPaint(
                          painter: GuidePainter(
                            guide: guide,
                            pulse: _pulse.value,
                            reduceMotion: reduceMotion,
                          ),
                          foregroundPainter: CodeOutlinePainter(
                            codes: _placed,
                            counted: batchMode
                                ? {for (final l in s.batch.session.lines) l.key}
                                : const {},
                          ),
                        ),
                      ),
                    ),
                  ),
                if (previewReady && (hintFits || _ambiguous.length > 1))
                  Positioned(
                    left: KsSpace.l,
                    right: KsSpace.l,
                    top: guide.bottom + KsSpace.m,
                    child: _HintPill(
                      text: _hintText(batchMode),
                      action: _ambiguous.length > 1 && !batchMode
                          ? ('Choose', () => _chooseAmong(_ambiguous))
                          : null,
                    ),
                  ),
                // Top bar.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: _TopBar(padding: pad.top),
                ),
                if (previewReady)
                  Positioned(
                    top: guide.top - 40,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: _ZoomChip(zoom: s.scanner.backend.zoom),
                    ),
                  ),
                // Status panels (permission, errors).
                if (!previewReady) Positioned.fill(child: _statusPanel(status)),
                // Bottom controls + batch tray.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: pad.bottom,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (batchMode)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KsSpace.m,
                          ),
                          child: BatchTray(onFinish: openReview),
                        ),
                      _Controls(
                        mode: _mode,
                        onMode: _setMode,
                        onImport: _importImage,
                        batchCount: s.batch.session.totalUnits,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _hintText(bool batch) {
    if (_ambiguous.length > 1) {
      return batch && !_s.settings.value.batchCountAll
          ? '${_ambiguous.length} codes in view. Center one, or tap it to add.'
          : '${_ambiguous.length} codes in view. Tap the one you want.';
    }
    if (batch) {
      final ignored = _s.batch.lastIgnored;
      if (ignored != null &&
          _s.settings.value.duplicatePolicy == DuplicatePolicy.ignore &&
          _placed.any((p) => p.code.key == ignored.key)) {
        return 'Already in batch. Repeats are ignored.';
      }
      return 'Same code counts again after it leaves the frame for 2 s, or tap +1.';
    }
    return 'Align the code inside the frame';
  }

  Widget _statusPanel(ScannerStatus status) {
    final s = _s;
    switch (status) {
      case ScannerStatus.needsConsent:
        return _StatusPanel(
          icon: CupertinoIcons.camera,
          title: 'Scan with your camera',
          message:
              'KernalScan reads barcodes and QR codes on this iPhone. Nothing is uploaded and no photos are saved.',
          primary: ('Continue', s.scanner.grantConsent),
          secondary: ('Import an image instead', _importImage),
        );
      case ScannerStatus.permissionDenied:
        return _StatusPanel(
          icon: CupertinoIcons.camera,
          title: 'Camera access is off',
          message:
              'Turn on Camera for KernalScan in Settings. If it is greyed out, Screen Time or a device profile restricts it. You can still import an image or open History.',
          primary: (
            'Open Settings',
            () async {
              await s.links.openAppSettings();
            },
          ),
          secondary: ('Import an image', _importImage),
        );
      case ScannerStatus.noCamera:
        return _StatusPanel(
          icon: CupertinoIcons.camera,
          title: 'No camera available',
          message:
              'This device has no usable camera right now. You can import an image or open History.',
          primary: ('Try again', s.scanner.retry),
          secondary: ('Import an image', _importImage),
        );
      case ScannerStatus.failed:
        return _StatusPanel(
          icon: CupertinoIcons.exclamationmark_triangle,
          title: 'The camera couldn’t start',
          message:
              'Another app may be using the camera. Close it and try again.${s.scanner.failureDetail == null ? '' : '\n(${s.scanner.failureDetail})'}',
          primary: ('Try again', s.scanner.retry),
          secondary: ('Import an image', _importImage),
        );
      case ScannerStatus.idle:
      case ScannerStatus.starting:
      case ScannerStatus.stopped:
      case ScannerStatus.running:
      case ScannerStatus.paused:
        return const SizedBox.shrink();
    }
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.padding});
  final double padding;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Container(
      color: KsColors.scrim,
      padding: EdgeInsets.fromLTRB(KsSpace.m, padding + 4, KsSpace.s, 4),
      child: Row(
        children: [
          const Wordmark(color: KsColors.white),
          const Spacer(),
          ValueListenableBuilder<TorchStatus>(
            valueListenable: s.scanner.backend.torch,
            builder: (_, torch, _) => GlassIconButton(
              icon: torch == TorchStatus.on
                  ? CupertinoIcons.bolt_fill
                  : CupertinoIcons.bolt,
              semanticLabel: switch (torch) {
                TorchStatus.on => 'Flashlight on',
                TorchStatus.off => 'Flashlight off',
                TorchStatus.unavailable => 'Flashlight unavailable',
              },
              active: torch == TorchStatus.on,
              onPressed: torch == TorchStatus.unavailable
                  ? null
                  : () {
                      s.haptics.selection();
                      s.scanner.backend.toggleTorch();
                    },
            ),
          ),
        ],
      ),
    );
  }
}

class _ZoomChip extends StatelessWidget {
  const _ZoomChip({required this.zoom});
  final ValueNotifier<double?> zoom;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double?>(
    valueListenable: zoom,
    builder: (_, z, _) {
      if (z == null || z < 0.01) return const SizedBox.shrink();
      // Plugin maps 0…1 to 1×…5× (capped by the device).
      final factor = 1 + 4 * z;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: KsColors.scrim,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '${factor.toStringAsFixed(1)}×',
          style: const TextStyle(
            color: KsColors.white,
            fontSize: 13,
            fontFeatures: tabularFigures,
          ),
        ),
      );
    },
  );
}

class _HintPill extends StatelessWidget {
  const _HintPill({required this.text, this.action});
  final String text;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: KsColors.scrim,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: KsColors.white, fontSize: 15),
                ),
              ),
              if (action != null) ...[
                const SizedBox(width: KsSpace.s),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(KsSpace.touch, 32),
                  onPressed: action!.$2,
                  child: Text(
                    action!.$1,
                    style: const TextStyle(
                      color: KsColors.mint,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.mode,
    required this.onMode,
    required this.onImport,
    required this.batchCount,
  });

  final ScanMode mode;
  final ValueChanged<ScanMode> onMode;
  final VoidCallback onImport;
  final int batchCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KsSpace.m,
        KsSpace.s,
        KsSpace.m,
        KsSpace.s,
      ),
      child: Row(
        children: [
          GlassIconButton(
            icon: CupertinoIcons.photo,
            semanticLabel: 'Scan from photo',
            onPressed: onImport,
          ),
          const SizedBox(width: KsSpace.m),
          Expanded(
            child: CupertinoSlidingSegmentedControl<ScanMode>(
              groupValue: mode,
              backgroundColor: KsColors.scrim,
              thumbColor: KsColors.graphite,
              padding: const EdgeInsets.all(3),
              onValueChanged: (m) {
                if (m != null) onMode(m);
              },
              children: {
                ScanMode.single: const _Seg('Single'),
                ScanMode.batch: _Seg(
                  batchCount > 0 && mode == ScanMode.single
                      ? 'Batch · $batchCount'
                      : 'Batch',
                ),
              },
            ),
          ),
          const SizedBox(width: KsSpace.m + KsSpace.touch),
        ],
      ),
    );
  }
}

class _Seg extends StatelessWidget {
  const _Seg(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 36),
    child: Center(
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: KsColors.white,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          fontFeatures: tabularFigures,
        ),
      ),
    ),
  );
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.icon,
    required this.title,
    required this.message,
    required this.primary,
    this.secondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final (String, VoidCallback) primary;
  final (String, VoidCallback)? secondary;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: KsColors.ink,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(KsSpace.l, 72, KsSpace.l, 120),
            child: Theme(
              data: KsTheme.dark(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 44, color: KsColors.mint),
                  const SizedBox(height: KsSpace.m),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: KsColors.frost,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: KsSpace.s),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: KsColors.mutedOnDark,
                      fontSize: 15,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: KsSpace.l),
                  SizedBox(
                    width: double.infinity,
                    child: PrimaryButton(
                      label: primary.$1,
                      onPressed: primary.$2,
                    ),
                  ),
                  if (secondary != null) ...[
                    const SizedBox(height: KsSpace.s),
                    CupertinoButton(
                      onPressed: secondary!.$2,
                      child: Text(
                        secondary!.$1,
                        style: const TextStyle(color: KsColors.mint),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Picker for frames/images with several codes. Returns the chosen code.
Future<DetectedCode?> showCodePicker(
  BuildContext context,
  List<DetectedCode> codes,
) {
  return showKsSheet<DetectedCode>(
    context,
    builder: (ctx) {
      final p = KsPalette.of(ctx);
      return SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KsSpace.l,
                0,
                KsSpace.l,
                KsSpace.s,
              ),
              child: Text(
                '${codes.length} codes found',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: codes.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, indent: KsSpace.l, color: p.separator),
                itemBuilder: (_, i) {
                  final c = codes[i];
                  return ListTile(
                    minTileHeight: 56,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: KsSpace.l,
                    ),
                    leading: Icon(formatIcon(c.format), color: p.accentText),
                    title: Text(
                      maskedPreview(c.value),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.text),
                    ),
                    subtitle: Text(
                      c.format.label,
                      style: TextStyle(color: p.mutedText),
                    ),
                    trailing: Icon(
                      CupertinoIcons.chevron_right,
                      size: 16,
                      color: p.mutedText,
                    ),
                    onTap: () => Navigator.pop(ctx, c),
                  );
                },
              ),
            ),
            const SizedBox(height: KsSpace.s),
          ],
        ),
      );
    },
  );
}
