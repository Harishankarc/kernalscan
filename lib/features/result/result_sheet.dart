import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart' show QrImage;

import '../../app/app_scope.dart';
import '../../core/theme/ks_theme.dart';
import '../../core/widgets/ks_components.dart';
import '../catalog/domain/product.dart';
import '../export/domain/export_model.dart';
import '../generator/ui/qr_view.dart';
import '../history/domain/history_query.dart';
import '../history/domain/scan_record.dart';
import '../scanner/domain/payload.dart';

enum ResultExit { scanNext, dismissed }

/// Shows a decoded value. Nothing is opened, copied or shared until the user
/// taps the matching action. The returned future completes once, when the
/// sheet closes by any route (Scan Next, swipe down, tap outside, VoiceOver
/// escape) — callers resume scanning from that single completion.
Future<ResultExit> showResultSheet(
  BuildContext context, {
  required ScanRecord record,
  required bool saved,
  String? notSavedReason,
}) async {
  final exit = await showKsSheet<ResultExit>(
    context,
    builder: (_) => ResultSheet(
      record: record,
      initiallySaved: saved,
      notSavedReason: notSavedReason,
    ),
  );
  return exit ?? ResultExit.dismissed;
}

class ResultSheet extends StatefulWidget {
  const ResultSheet({
    super.key,
    required this.record,
    required this.initiallySaved,
    this.notSavedReason,
    this.showScanNext = true,
  });

  final ScanRecord record;
  final bool initiallySaved;
  final String? notSavedReason;
  final bool showScanNext;

  @override
  State<ResultSheet> createState() => _ResultSheetState();
}

class _ResultSheetState extends State<ResultSheet> {
  late ScanRecord _record = widget.record;
  late bool _saved = widget.initiallySaved;
  bool _copied = false;
  Timer? _copiedTimer;
  Product? _product;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.read(context).catalog.lookup(_record.value, _record.format).then((
      p,
    ) {
      if (mounted && p != null) setState(() => _product = p);
    });
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy(String text, {String what = 'Value'}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    unawaited(AppScope.read(context).haptics.selection());
    SemanticsService.sendAnnouncement(
      View.of(context),
      '$what copied',
      Directionality.of(context),
    );
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Rect? _origin(BuildContext ctx) {
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _share(BuildContext ctx) async {
    await AppScope.read(
      context,
    ).share.shareText(_record.value, origin: _origin(ctx));
  }

  Future<void> _toggleFavorite() async {
    final s = AppScope.read(context);
    final next = _record.copyWith(favorite: !_record.favorite);
    if (next.favorite || _saved) {
      // Favouriting is an explicit save, also when history is off.
      await s.history.upsert(next);
      _saved = true;
    }
    if (!mounted) return;
    setState(() => _record = next);
    unawaited(s.haptics.selection());
  }

  Future<void> _openLink(WebLink link) async {
    final ok = await confirmOpenLink(context, link);
    if (!ok || !mounted) return;
    final opened = await AppScope.read(context).links.openWeb(link.uri);
    if (!opened && mounted) {
      await showNotice(
        context,
        title: 'Couldn’t open link',
        message: 'No app on this iPhone accepted ${link.host}.',
      );
    }
  }

  void _showQr() {
    final qr = encodeQr(_record.value);
    if (qr == null) return;
    showKsSheet<void>(
      context,
      builder: (ctx) => _QrShareSheet(value: _record.value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    final payload = Payload.classify(_record.value);
    final upc = upcAAlternate(_record.value, _record.format);
    final maxValueHeight = MediaQuery.sizeOf(context).height * 0.32;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(KsSpace.l, 0, KsSpace.l, KsSpace.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                FormatBadge(_record.format),
                const SizedBox(width: KsSpace.s),
                Expanded(
                  child: Text(
                    '${_record.source == ScanSource.image ? 'From image · ' : ''}'
                    '${timeOfDay(_record.scannedAt)}',
                    style: TextStyle(color: p.mutedText, fontSize: 13),
                  ),
                ),
                if (encodeQr(_record.value) != null)
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(KsSpace.touch, KsSpace.touch),
                    onPressed: _showQr,
                    child: Icon(
                      CupertinoIcons.qrcode,
                      color: p.accentText,
                      semanticLabel: 'Show as QR code',
                    ),
                  ),
              ],
            ),
            if (_product != null) ...[
              const SizedBox(height: KsSpace.m),
              _ProductBlock(product: _product!),
            ],
            const SizedBox(height: KsSpace.m),
            _ValueBlock(
              payload: payload,
              maxHeight: maxValueHeight,
              onCopy: _copy,
            ),
            if (upc != null) ...[
              const SizedBox(height: KsSpace.s),
              _AltRow(
                label: 'UPC-A form',
                value: upc,
                note:
                    'iOS reported this UPC-A as EAN-13. Saved value: 13 digits.',
                onCopy: () => _copy(upc, what: 'UPC-A value'),
              ),
            ],
            if (payload is WebLink) ...[
              const SizedBox(height: KsSpace.m),
              _LinkBlock(link: payload, onOpen: () => _openLink(payload)),
            ],
            if (!_saved && widget.notSavedReason != null) ...[
              const SizedBox(height: KsSpace.m),
              Row(
                children: [
                  Icon(CupertinoIcons.lock, size: 16, color: p.mutedText),
                  const SizedBox(width: KsSpace.s),
                  Expanded(
                    child: Text(
                      widget.notSavedReason!,
                      style: TextStyle(color: p.mutedText, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: KsSpace.l),
            PrimaryButton(
              label: _copied ? 'Copied' : 'Copy',
              icon: _copied
                  ? CupertinoIcons.checkmark_alt
                  : CupertinoIcons.doc_on_doc,
              onPressed: () => _copy(_record.value),
            ),
            const SizedBox(height: KsSpace.s),
            Row(
              children: [
                Expanded(
                  child: Builder(
                    builder: (ctx) => ActionTile(
                      icon: CupertinoIcons.square_arrow_up,
                      label: 'Share',
                      onPressed: () => _share(ctx),
                    ),
                  ),
                ),
                Expanded(
                  child: ActionTile(
                    icon: _record.favorite
                        ? CupertinoIcons.star_fill
                        : CupertinoIcons.star,
                    label: _record.favorite ? 'Favorited' : 'Favorite',
                    semanticLabel: _record.favorite
                        ? 'Remove from favorites'
                        : 'Add to favorites',
                    selected: _record.favorite,
                    onPressed: _toggleFavorite,
                  ),
                ),
                if (widget.showScanNext)
                  Expanded(
                    child: ActionTile(
                      icon: CupertinoIcons.viewfinder,
                      label: 'Scan Next',
                      onPressed: () =>
                          Navigator.of(context).pop(ResultExit.scanNext),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ValueBlock extends StatefulWidget {
  const _ValueBlock({
    required this.payload,
    required this.maxHeight,
    required this.onCopy,
  });

  final Payload payload;
  final double maxHeight;
  final Future<void> Function(String text, {String what}) onCopy;

  @override
  State<_ValueBlock> createState() => _ValueBlockState();
}

class _ValueBlockState extends State<_ValueBlock> {
  bool _reveal = false;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    final payload = widget.payload;
    if (payload is WifiPayload) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Wi-Fi network',
            style: TextStyle(color: p.mutedText, fontSize: 13),
          ),
          const SizedBox(height: 4),
          SelectableText(
            payload.ssid,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          const SizedBox(height: KsSpace.s),
          Text(
            'Security: ${payload.security}${payload.hidden ? ' · hidden network' : ''}',
            style: TextStyle(color: p.mutedText, fontSize: 15),
          ),
          if (payload.password != null && payload.password!.isNotEmpty) ...[
            const SizedBox(height: KsSpace.s),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: KsSpace.s,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 96),
                  child: _reveal
                      ? SelectableText(
                          payload.password!,
                          style: TextStyle(fontSize: 17, color: p.text),
                        )
                      : Text(
                          '•' * 8,
                          softWrap: false,
                          semanticsLabel: 'Password hidden',
                          style: TextStyle(fontSize: 17, color: p.text),
                        ),
                ),
                CupertinoButton(
                  minimumSize: const Size(KsSpace.touch, KsSpace.touch),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: () => setState(() => _reveal = !_reveal),
                  child: Text(_reveal ? 'Hide' : 'Show'),
                ),
                CupertinoButton(
                  minimumSize: const Size(KsSpace.touch, KsSpace.touch),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: () =>
                      widget.onCopy(payload.password!, what: 'Password'),
                  child: const Text('Copy password'),
                ),
              ],
            ),
          ],
          const SizedBox(height: KsSpace.s),
          Text(
            'Copy copies the full Wi-Fi code text. KernalScan never joins networks.',
            style: TextStyle(color: p.mutedText, fontSize: 13),
          ),
        ],
      );
    }
    if (payload is OneTimePasswordPayload && !_reveal) {
      return Row(
        children: [
          Expanded(
            child: Text(
              'One-time password setup (secret hidden)',
              style: TextStyle(fontSize: 17, color: p.text),
            ),
          ),
          CupertinoButton(
            minimumSize: const Size(KsSpace.touch, KsSpace.touch),
            onPressed: () => setState(() => _reveal = true),
            child: const Text('Show'),
          ),
        ],
      );
    }
    final raw = payload.raw;
    final short = raw.length <= 24 && !raw.contains('\n');
    final digits = RegExp(r'^\d+$').hasMatch(raw);
    return Semantics(
      label: digits ? 'Value, digits: ${raw.split('').join(' ')}' : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: Scrollbar(
          child: SingleChildScrollView(
            child: SelectableText(
              raw,
              style: TextStyle(
                fontSize: short ? 30 : 19,
                height: 1.25,
                fontWeight: short ? FontWeight.w600 : FontWeight.w400,
                fontFeatures: tabularFigures,
                letterSpacing: digits ? 0.5 : 0,
                color: p.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AltRow extends StatelessWidget {
  const _AltRow({
    required this.label,
    required this.value,
    required this.note,
    required this.onCopy,
  });

  final String label;
  final String value;
  final String note;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: p.mutedText, fontSize: 13)),
              SelectableText(
                value,
                style: TextStyle(
                  fontSize: 17,
                  color: p.text,
                  fontFeatures: tabularFigures,
                ),
              ),
              Text(note, style: TextStyle(color: p.mutedText, fontSize: 12)),
            ],
          ),
        ),
        CupertinoButton(
          minimumSize: const Size(KsSpace.touch, KsSpace.touch),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          onPressed: onCopy,
          child: Icon(
            CupertinoIcons.doc_on_doc,
            semanticLabel: 'Copy $label',
            color: p.accentText,
          ),
        ),
      ],
    );
  }
}

class _ProductBlock extends StatelessWidget {
  const _ProductBlock({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    final meta = [
      if (product.sku != null) 'SKU ${product.sku}',
      if (product.unit != null) product.unit!,
      if (product.price != null) product.price!,
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          product.name,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: p.text,
          ),
        ),
        if (meta.isNotEmpty)
          Text(meta, style: TextStyle(fontSize: 15, color: p.mutedText)),
        Text(
          'From your product catalogue',
          style: TextStyle(fontSize: 12, color: p.mutedText),
        ),
      ],
    );
  }
}

class _LinkBlock extends StatelessWidget {
  const _LinkBlock({required this.link, required this.onOpen});
  final WebLink link;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Web link to', style: TextStyle(color: p.mutedText, fontSize: 13)),
        Text(
          link.host,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: p.text,
          ),
        ),
        for (final w in link.warnings)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  CupertinoIcons.exclamationmark_triangle,
                  size: 16,
                  color: p.danger,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    w,
                    style: TextStyle(color: p.danger, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: KsSpace.s),
        SecondaryButton(
          label: 'Open in Browser…',
          icon: CupertinoIcons.compass,
          onPressed: onOpen,
        ),
      ],
    );
  }
}

/// Confirmation showing the real host and full destination.
Future<bool> confirmOpenLink(BuildContext context, WebLink link) async {
  final ok = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text('Open ${link.host}?'),
      content: Column(
        children: [
          const SizedBox(height: 6),
          Text(link.destination, style: const TextStyle(fontSize: 13)),
          for (final w in link.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                w,
                style: const TextStyle(
                  fontSize: 13,
                  color: CupertinoColors.destructiveRed,
                ),
              ),
            ),
        ],
      ),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Open'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class _QrShareSheet extends StatelessWidget {
  const _QrShareSheet({required this.value});
  final String value;

  @override
  Widget build(BuildContext context) {
    final qr = encodeQr(value)!;
    final p = KsPalette.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(KsSpace.l, 0, KsSpace.l, KsSpace.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: QrView(
                  qr: qr,
                  semanticLabel: 'QR code of the scanned value',
                ),
              ),
            ),
            const SizedBox(height: KsSpace.m),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.mutedText),
            ),
            const SizedBox(height: KsSpace.m),
            Builder(
              builder: (ctx) => PrimaryButton(
                label: 'Share QR image',
                icon: CupertinoIcons.square_arrow_up,
                onPressed: () => shareQrImage(ctx, qr),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders a PNG and opens the share sheet; the temp file is removed after.
Future<void> shareQrImage(BuildContext ctx, QrImage qr) async {
  final s = AppScope.read(ctx);
  final box = ctx.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  final bytes = await qrPng(qr);
  final path = await s.files.writeTemp(
    '${exportFileStem('QR', DateTime.now())}.png',
    bytes,
  );
  await s.share.shareFile(path, mimeType: 'image/png', origin: origin);
  await s.files.deleteQuietly(path);
}
