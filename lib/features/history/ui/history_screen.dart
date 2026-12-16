import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../../export/domain/export_model.dart';
import '../../export/ui/export_sheet.dart';
import '../../scanner/domain/code_format.dart';
import '../../scanner/domain/payload.dart';
import '../domain/history_query.dart';
import '../domain/scan_record.dart';
import 'history_detail_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  HistoryFilter _filter = const HistoryFilter();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<ScanRecord> _visible(AppServices s) => s.history.records.where((r) {
    final name = s.catalog.cached(r.value, r.format)?.name;
    return _filter.matches(r, productName: name);
  }).toList();

  Future<void> _pickFormats(List<ScanRecord> all) async {
    final present = {for (final r in all) r.format}.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final next = await showKsSheet<Set<CodeFormat>>(
      context,
      builder: (_) =>
          _FormatFilterSheet(available: present, selected: _filter.formats),
    );
    if (next != null) setState(() => _filter = _filter.copyWith(formats: next));
  }

  Future<void> _clearAll() async {
    final s = AppScope.read(context);
    final n = s.history.records.length;
    final ok = await confirmAction(
      context,
      title: 'Clear all history?',
      message:
          'All $n saved scans, including favorites, will be deleted from this iPhone.',
      confirmLabel: 'Clear History',
    );
    if (!ok) return;
    await s.history.clear();
    if (mounted) showToast(context, 'History cleared');
  }

  Future<void> _export(List<ScanRecord> records) async {
    final s = AppScope.read(context);
    await showExportSheet(
      context,
      title: _filter.isActive ? 'filtered history' : 'history',
      filePrefix: 'History',
      loadRows: () async => [
        for (final r in records)
          ExportRow(
            value: r.value,
            formatLabel: r.format.label,
            quantity: r.quantity,
            timestamp: r.scannedAt,
            label: r.label,
            product: await s.catalog.lookup(r.value, r.format),
          ),
      ],
    );
  }

  Future<void> _delete(ScanRecord r) async {
    final s = AppScope.read(context);
    final removed = await s.history.remove(r.id);
    if (removed == null || !mounted) return;
    showToast(
      context,
      'Scan deleted',
      actionLabel: 'Undo',
      onAction: () => s.history.add(removed),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([s.history, s.catalog]),
      builder: (context, _) {
        final all = s.history.records;
        final visible = _visible(s);
        final groups = groupByLocalDay(visible);
        final now = DateTime.now();
        return CustomScrollView(
          slivers: [
            CupertinoSliverNavigationBar(
              largeTitle: const Text('History'),
              backgroundColor: p.background.withValues(alpha: 0.92),
              border: null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(KsSpace.touch, KsSpace.touch),
                    onPressed: visible.isEmpty ? null : () => _export(visible),
                    child: Icon(
                      CupertinoIcons.square_arrow_up,
                      semanticLabel: 'Export history',
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(KsSpace.touch, KsSpace.touch),
                    onPressed: all.isEmpty ? null : _clearAll,
                    child: Icon(
                      CupertinoIcons.trash,
                      semanticLabel: 'Clear all history',
                    ),
                  ),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KsSpace.m,
                  KsSpace.s,
                  KsSpace.m,
                  KsSpace.s,
                ),
                child: Column(
                  children: [
                    CupertinoSearchTextField(
                      controller: _search,
                      placeholder: 'Search values, labels, products',
                      style: TextStyle(color: p.text),
                      onChanged: (q) =>
                          setState(() => _filter = _filter.copyWith(query: q)),
                    ),
                    const SizedBox(height: KsSpace.s),
                    Row(
                      children: [
                        Expanded(
                          child: CupertinoSlidingSegmentedControl<bool>(
                            groupValue: _filter.favoritesOnly,
                            onValueChanged: (v) => setState(
                              () => _filter = _filter.copyWith(
                                favoritesOnly: v ?? false,
                              ),
                            ),
                            children: const {
                              false: Padding(
                                padding: EdgeInsets.symmetric(vertical: 6),
                                child: Text('All'),
                              ),
                              true: Padding(
                                padding: EdgeInsets.symmetric(vertical: 6),
                                child: Text('Favorites'),
                              ),
                            },
                          ),
                        ),
                        const SizedBox(width: KsSpace.s),
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(KsSpace.touch, KsSpace.touch),
                          onPressed: all.isEmpty
                              ? null
                              : () => _pickFormats(all),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _filter.formats.isEmpty
                                    ? CupertinoIcons
                                          .line_horizontal_3_decrease_circle
                                    : CupertinoIcons
                                          .line_horizontal_3_decrease_circle_fill,
                                size: 22,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _filter.formats.isEmpty
                                    ? 'Formats'
                                    : 'Formats (${_filter.formats.length})',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (!s.history.loaded)
              const SliverFillRemaining(
                child: Center(child: CupertinoActivityIndicator()),
              )
            else if (all.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: CupertinoIcons.clock,
                  title: 'No scans yet',
                  message: s.settings.value.saveHistory
                      ? 'Codes you scan appear here, grouped by day. Everything stays on this iPhone.'
                      : 'History is off. Scans are only kept when you tap Favorite. Turn history on in Settings.',
                ),
              )
            else if (visible.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: CupertinoIcons.search,
                  title: 'No matches',
                  message: 'Nothing matches these filters.',
                  action: CupertinoButton(
                    onPressed: () {
                      _search.clear();
                      setState(() => _filter = const HistoryFilter());
                    },
                    child: const Text('Clear filters'),
                  ),
                ),
              )
            else
              for (final g in groups) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      KsSpace.l,
                      KsSpace.m,
                      KsSpace.l,
                      KsSpace.s,
                    ),
                    child: SectionHeader(dayTitle(g.day, now)),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: KsSpace.m),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < g.records.length; i++) ...[
                          if (i > 0)
                            Divider(height: 1, indent: 56, color: p.separator),
                          _HistoryRow(
                            record: g.records[i],
                            onDelete: () => _delete(g.records[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        );
      },
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.record, required this.onDelete});
  final ScanRecord record;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    final product = s.catalog.cached(record.value, record.format);
    if (product == null && !s.catalog.isEmpty) {
      s.catalog.lookup(record.value, record.format);
    }
    final preview = maskedPreview(record.value);
    final title = product?.name ?? record.label ?? preview;
    final secondary = [
      if (product != null || record.label != null) preview,
      record.format.label,
      timeOfDay(record.scannedAt),
      if (record.source == ScanSource.batch) 'Batch',
    ].join(' · ');

    return Dismissible(
      key: ValueKey(record.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: p.danger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: KsSpace.l),
        child: const Icon(
          CupertinoIcons.delete,
          color: Colors.white,
          semanticLabel: 'Delete',
        ),
      ),
      onDismissed: (_) => onDelete(),
      child: Semantics(
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Delete'): onDelete,
        },
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            CupertinoPageRoute<void>(
              builder: (_) => HistoryDetailScreen(recordId: record.id),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KsSpace.m,
                vertical: 8,
              ),
              child: Row(
                children: [
                  Icon(
                    formatIcon(record.format),
                    color: p.accentText,
                    size: 24,
                  ),
                  const SizedBox(width: KsSpace.m),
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
                        Text(
                          secondary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: p.mutedText),
                        ),
                      ],
                    ),
                  ),
                  if (record.quantity > 1) ...[
                    const SizedBox(width: KsSpace.s),
                    Text(
                      '×${record.quantity}',
                      semanticsLabel: 'quantity ${record.quantity}',
                      style: TextStyle(
                        color: p.text,
                        fontWeight: FontWeight.w600,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ],
                  if (record.favorite) ...[
                    const SizedBox(width: KsSpace.s),
                    Icon(
                      CupertinoIcons.star_fill,
                      size: 18,
                      color: p.accentText,
                      semanticLabel: 'Favorite',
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

class _FormatFilterSheet extends StatefulWidget {
  const _FormatFilterSheet({required this.available, required this.selected});
  final List<CodeFormat> available;
  final Set<CodeFormat> selected;

  @override
  State<_FormatFilterSheet> createState() => _FormatFilterSheetState();
}

class _FormatFilterSheetState extends State<_FormatFilterSheet> {
  late final Set<CodeFormat> _sel = {...widget.selected};

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: KsSpace.l),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Show formats',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                ),
                CupertinoButton(
                  onPressed: () => setState(_sel.clear),
                  child: const Text('All'),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final f in widget.available)
                  CheckboxListTile.adaptive(
                    value: _sel.contains(f),
                    title: Text(f.label, style: TextStyle(color: p.text)),
                    onChanged: (v) => setState(() {
                      v == true ? _sel.add(f) : _sel.remove(f);
                    }),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(KsSpace.m),
            child: PrimaryButton(
              label: 'Apply',
              onPressed: () => Navigator.pop(context, _sel),
            ),
          ),
        ],
      ),
    );
  }
}
