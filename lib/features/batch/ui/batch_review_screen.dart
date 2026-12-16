import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../../app/app_scope.dart';
import '../../../core/services/platform_services.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../../export/domain/export_model.dart';
import '../../export/ui/export_sheet.dart';
import '../../scanner/domain/code_format.dart';
import '../../scanner/domain/payload.dart';
import '../domain/batch_session.dart';

/// Review, edit and export the batch. Closing returns to scanning with the
/// batch intact; only Discard (confirmed) or Done ends it.
class BatchReviewScreen extends StatelessWidget {
  const BatchReviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    return ListenableBuilder(
      listenable: s.batch,
      builder: (context, _) {
        final session = s.batch.session;
        final groups = <CodeFormat, List<BatchLine>>{};
        for (final l in session.lines) {
          groups.putIfAbsent(l.format, () => []).add(l);
        }
        return Scaffold(
          appBar: CupertinoNavigationBar(
            backgroundColor: p.surface.withValues(alpha: 0.92),
            leading: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => Navigator.pop(context),
              child: const Text('Scan More'),
            ),
            middle: Text('Batch', style: TextStyle(color: p.text)),
            trailing: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: session.canUndo
                  ? () {
                      s.batch.undo();
                      s.haptics.selection();
                    }
                  : null,
              child: const Text('Undo'),
            ),
          ),
          body: session.isEmpty
              ? const EmptyState(
                  icon: CupertinoIcons.cube_box,
                  title: 'Batch is empty',
                  message: 'Scan items to add them, or undo the last change.',
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 180),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        KsSpace.l,
                        KsSpace.m,
                        KsSpace.l,
                        KsSpace.s,
                      ),
                      child: Row(
                        children: [
                          _Stat(
                            value: session.totalUnits,
                            label: session.totalUnits == 1 ? 'unit' : 'units',
                          ),
                          const SizedBox(width: KsSpace.xl),
                          _Stat(value: session.uniqueCount, label: 'unique'),
                        ],
                      ),
                    ),
                    for (final entry in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          KsSpace.l,
                          KsSpace.m,
                          KsSpace.l,
                          KsSpace.s,
                        ),
                        child: SectionHeader(entry.key.label),
                      ),
                      Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: KsSpace.m,
                        ),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var i = 0; i < entry.value.length; i++) ...[
                              if (i > 0)
                                Divider(
                                  height: 1,
                                  indent: KsSpace.m,
                                  color: p.separator,
                                ),
                              _LineRow(line: entry.value[i]),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
          bottomNavigationBar: session.isEmpty
              ? null
              : _ReviewActions(lineCount: session.uniqueCount),
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Semantics(
      label: '$value $label',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: p.text,
                fontFeatures: tabularFigures,
              ),
            ),
            Text(label, style: TextStyle(color: p.mutedText, fontSize: 15)),
          ],
        ),
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line});
  final BatchLine line;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    final product = s.catalog.cached(line.value, line.format);
    if (product == null) s.catalog.lookup(line.value, line.format);
    final title = product?.name ?? line.label ?? maskedPreview(line.value);
    final sub = [
      if (product != null || line.label != null) maskedPreview(line.value),
      if (product != null && line.label != null) line.label!,
    ].join(' · ');

    return Dismissible(
      key: ValueKey(line.key),
      direction: DismissDirection.endToStart,
      background: Container(
        color: p.danger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: KsSpace.l),
        child: const Icon(CupertinoIcons.delete, color: Colors.white),
      ),
      onDismissed: (_) {
        s.batch.remove(line.key);
        showToast(
          context,
          'Removed from batch',
          actionLabel: 'Undo',
          onAction: s.batch.undo,
        );
      },
      child: Semantics(
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Delete'): () =>
              s.batch.remove(line.key),
        },
        child: InkWell(
          onTap: () => _edit(context, line),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(KsSpace.m, 6, KsSpace.xs, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          color: p.text,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: p.mutedText),
                        ),
                    ],
                  ),
                ),
                _Stepper(line: line),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, BatchLine line) async {
    await showKsSheet<void>(
      context,
      builder: (_) => _EditLineSheet(line: line),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.line});
  final BatchLine line;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    return Semantics(
      label: 'Quantity',
      value: '${line.quantity}',
      increasedValue: '${line.quantity + 1}',
      decreasedValue: line.quantity > 1 ? '${line.quantity - 1}' : null,
      onIncrease: () => s.batch.increment(line.key),
      onDecrease: line.quantity > 1 ? () => s.batch.decrement(line.key) : null,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(KsSpace.touch, KsSpace.touch),
              onPressed: line.quantity > 1
                  ? () => s.batch.decrement(line.key)
                  : null,
              child: const Icon(CupertinoIcons.minus_circle, size: 26),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 32),
              child: Text(
                '${line.quantity}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                  fontFeatures: tabularFigures,
                ),
              ),
            ),
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(KsSpace.touch, KsSpace.touch),
              onPressed: () => s.batch.increment(line.key),
              child: const Icon(CupertinoIcons.plus_circle, size: 26),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditLineSheet extends StatefulWidget {
  const _EditLineSheet({required this.line});
  final BatchLine line;

  @override
  State<_EditLineSheet> createState() => _EditLineSheetState();
}

class _EditLineSheetState extends State<_EditLineSheet> {
  late final _label = TextEditingController(text: widget.line.label ?? '');
  late final _qty = TextEditingController(text: '${widget.line.quantity}');

  @override
  void dispose() {
    _label.dispose();
    _qty.dispose();
    super.dispose();
  }

  void _save() {
    final s = AppScope.read(context);
    final q = int.tryParse(_qty.text.trim());
    if (q != null && q >= 1) s.batch.setQuantity(widget.line.key, q);
    s.batch.setLabel(widget.line.key, _label.text);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    final s = AppScope.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          KsSpace.l,
          0,
          KsSpace.l,
          KsSpace.m + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [FormatBadge(widget.line.format)]),
            const SizedBox(height: KsSpace.s),
            SelectableText(
              widget.line.value,
              style: TextStyle(
                fontSize: 19,
                color: p.text,
                fontFeatures: tabularFigures,
              ),
            ),
            const SizedBox(height: KsSpace.m),
            Text('Label', style: TextStyle(color: p.mutedText, fontSize: 13)),
            const SizedBox(height: 4),
            CupertinoTextField(
              controller: _label,
              placeholder: 'Optional, e.g. Shelf B3',
              textInputAction: TextInputAction.next,
              style: TextStyle(color: p.text),
              padding: const EdgeInsets.all(12),
            ),
            const SizedBox(height: KsSpace.m),
            Text(
              'Quantity',
              style: TextStyle(color: p.mutedText, fontSize: 13),
            ),
            const SizedBox(height: 4),
            CupertinoTextField(
              controller: _qty,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: TextStyle(color: p.text, fontFeatures: tabularFigures),
              padding: const EdgeInsets.all(12),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: KsSpace.l),
            PrimaryButton(label: 'Save', onPressed: _save),
            const SizedBox(height: KsSpace.s),
            SecondaryButton(
              label: 'Delete from batch',
              destructive: true,
              icon: CupertinoIcons.delete,
              onPressed: () {
                s.batch.remove(widget.line.key);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewActions extends StatelessWidget {
  const _ReviewActions({required this.lineCount});
  final int lineCount;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.separator)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            KsSpace.m,
            KsSpace.s,
            KsSpace.m,
            KsSpace.s,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PrimaryButton(
                label: 'Export…',
                icon: CupertinoIcons.square_arrow_up,
                onPressed: () => _export(context),
              ),
              Row(
                children: [
                  Expanded(
                    child: CupertinoButton(
                      onPressed: () => _discard(context),
                      child: Text('Discard', style: TextStyle(color: p.danger)),
                    ),
                  ),
                  Expanded(
                    child: CupertinoButton(
                      onPressed: () => _done(context),
                      child: Text(
                        s.settings.value.saveHistory
                            ? 'Save to History'
                            : 'End Batch',
                        style: TextStyle(
                          color: p.accentText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _export(BuildContext context) async {
    final s = AppScope.read(context);
    final outcome = await showExportSheet(
      context,
      title: 'batch',
      filePrefix: 'Batch',
      loadRows: () async => [
        for (final l in s.batch.session.lines)
          ExportRow(
            value: l.value,
            formatLabel: l.format.label,
            quantity: l.quantity,
            timestamp: l.firstScannedAt,
            label: l.label,
            product: await s.catalog.lookup(l.value, l.format),
          ),
      ],
    );
    if (!context.mounted) return;
    if (outcome == ShareOutcome.dismissed) {
      showToast(context, 'Export cancelled. Your batch is still here.');
    } else if (outcome == ShareOutcome.shared) {
      showToast(context, 'Exported. The batch is kept until you end it.');
    }
  }

  Future<void> _discard(BuildContext context) async {
    final s = AppScope.read(context);
    final ok = await confirmAction(
      context,
      title: 'Discard this batch?',
      message:
          '${plural(s.batch.session.totalUnits, 'unit')} in ${plural(lineCount, 'line')} will be removed. This can’t be undone.',
      confirmLabel: 'Discard',
    );
    if (!ok || !context.mounted) return;
    s.batch.reset();
    Navigator.pop(context);
  }

  Future<void> _done(BuildContext context) async {
    final s = AppScope.read(context);
    if (!s.settings.value.saveHistory) {
      final ok = await confirmAction(
        context,
        title: 'End without saving?',
        message:
            'History is off, so this batch won’t be saved. Export it first if you need it.',
        confirmLabel: 'End Batch',
      );
      if (!ok || !context.mounted) return;
      s.batch.reset();
      Navigator.pop(context);
      return;
    }
    await s.history.addAll(s.batch.toRecords());
    s.batch.reset();
    if (!context.mounted) return;
    showToast(context, 'Batch saved to History');
    Navigator.pop(context);
  }
}
