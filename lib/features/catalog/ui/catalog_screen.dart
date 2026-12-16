import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../domain/catalog_import.dart';
import '../domain/product.dart';

/// The user's own product list, imported from CSV. Scans that match show
/// the product name; nothing is ever looked up online.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  String _query = '';
  Future<List<Product>>? _results;
  bool _importing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _results ??= AppScope.read(context).catalog.search('');
  }

  void _refresh() => setState(() {
    _results = AppScope.read(context).catalog.search(_query);
  });

  Future<void> _import() async {
    final s = AppScope.read(context);
    setState(() => _importing = true);
    try {
      final bytes = await s.media.pickCatalogFile();
      if (bytes == null || !mounted) return; // cancelled
      final r = await s.catalog.importCsv(bytes);
      if (!mounted) return;
      _refresh();
      await showNotice(
        context,
        title: 'Imported ${r.products.length} products',
        message: [
          'Columns used: ${r.columnsUsed.entries.map((e) => '${e.key} ← “${e.value}”').join(', ')}.',
          if (r.skippedRows.isNotEmpty)
            'Skipped ${r.skippedRows.length} rows without a barcode or name '
                '(rows ${r.skippedRows.take(8).join(', ')}${r.skippedRows.length > 8 ? '…' : ''}).',
          if (r.duplicateBarcodes > 0)
            '${r.duplicateBarcodes} repeated barcodes: the last row was kept.',
        ].join('\n\n'),
      );
    } on CatalogImportException catch (e) {
      if (mounted) {
        await showNotice(context, title: 'Can’t import', message: e.message);
      }
    } on Object catch (e) {
      if (mounted) {
        await showNotice(
          context,
          title: 'Can’t import',
          message: 'The file could not be read ($e).',
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _shareTemplate(BuildContext ctx) async {
    final s = AppScope.read(context);
    final box = ctx.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    final path = await s.files.writeTemp(
      'KernalScan-catalogue-template.csv',
      Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode(catalogTemplateCsv),
      ]),
    );
    await s.share.shareFile(path, mimeType: 'text/csv', origin: origin);
    await s.files.deleteQuietly(path);
  }

  Future<void> _clear() async {
    final s = AppScope.read(context);
    final ok = await confirmAction(
      context,
      title: 'Remove all products?',
      message:
          'The ${s.catalog.count} products in your catalogue will be deleted. Scan history is not affected.',
      confirmLabel: 'Remove All',
    );
    if (!ok) return;
    await s.catalog.clear();
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    return Scaffold(
      appBar: CupertinoNavigationBar(
        backgroundColor: p.surface.withValues(alpha: 0.92),
        previousPageTitle: 'Settings',
        middle: Text('Product Catalogue', style: TextStyle(color: p.text)),
        trailing: s.catalog.isEmpty
            ? null
            : CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: _clear,
                child: Icon(
                  CupertinoIcons.trash,
                  color: p.danger,
                  semanticLabel: 'Remove all products',
                ),
              ),
      ),
      body: ListenableBuilder(
        listenable: s.catalog,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(
            KsSpace.m,
            KsSpace.m,
            KsSpace.m,
            KsSpace.xl,
          ),
          children: [
            Text(
              s.catalog.isEmpty
                  ? 'Import a CSV of your products to see names, SKUs and units when you scan. Required columns: barcode and name. Optional: sku, unit, price.'
                  : '${s.catalog.count} products on this iPhone.',
              style: TextStyle(color: p.mutedText, fontSize: 15, height: 1.35),
            ),
            const SizedBox(height: KsSpace.m),
            PrimaryButton(
              label: _importing ? 'Importing…' : 'Import CSV…',
              icon: CupertinoIcons.tray_arrow_down,
              onPressed: _importing ? null : _import,
            ),
            const SizedBox(height: KsSpace.s),
            Builder(
              builder: (ctx) => SecondaryButton(
                label: 'Share template CSV',
                icon: CupertinoIcons.doc_text,
                onPressed: () => _shareTemplate(ctx),
              ),
            ),
            if (!s.catalog.isEmpty) ...[
              const SizedBox(height: KsSpace.l),
              CupertinoSearchTextField(
                placeholder: 'Search name, barcode or SKU',
                style: TextStyle(color: p.text),
                onChanged: (q) {
                  _query = q;
                  _refresh();
                },
              ),
              const SizedBox(height: KsSpace.s),
              FutureBuilder<List<Product>>(
                future: _results,
                builder: (context, snap) {
                  final items = snap.data ?? const <Product>[];
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(KsSpace.l),
                      child: CupertinoActivityIndicator(),
                    );
                  }
                  if (items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(KsSpace.l),
                      child: Text(
                        'No matching products.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.mutedText),
                      ),
                    );
                  }
                  return Container(
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              indent: KsSpace.m,
                              color: p.separator,
                            ),
                          Dismissible(
                            key: ValueKey(items[i].barcode),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: p.danger,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: KsSpace.l),
                              child: const Icon(
                                CupertinoIcons.delete,
                                color: Colors.white,
                              ),
                            ),
                            onDismissed: (_) async {
                              await s.catalog.delete(items[i].barcode);
                              _refresh();
                            },
                            child: ListTile(
                              minTileHeight: 56,
                              title: Text(
                                items[i].name,
                                style: TextStyle(color: p.text),
                              ),
                              subtitle: Text(
                                [
                                  items[i].barcode,
                                  ?items[i].sku,
                                  ?items[i].unit,
                                ].join(' · '),
                                style: TextStyle(
                                  color: p.mutedText,
                                  fontFeatures: tabularFigures,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
              if (s.catalog.count > 100)
                Padding(
                  padding: const EdgeInsets.only(top: KsSpace.s),
                  child: Text(
                    'Showing up to 100 matches. Search to narrow down.',
                    style: TextStyle(color: p.mutedText, fontSize: 13),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
