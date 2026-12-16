import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../../result/result_sheet.dart';
import '../domain/history_query.dart';
import '../domain/scan_record.dart';

/// Detail of one saved scan: value actions, custom label, delete.
class HistoryDetailScreen extends StatefulWidget {
  const HistoryDetailScreen({super.key, required this.recordId});
  final String recordId;

  @override
  State<HistoryDetailScreen> createState() => _HistoryDetailScreenState();
}

class _HistoryDetailScreenState extends State<HistoryDetailScreen> {
  TextEditingController? _label;

  @override
  void dispose() {
    _label?.dispose();
    super.dispose();
  }

  Future<void> _saveLabel(ScanRecord r) async {
    final text = _label!.text;
    final clean = text.trim().isEmpty ? null : text;
    if (clean == r.label) return;
    await AppScope.read(
      context,
    ).history.update(r.copyWith(label: clean, clearLabel: clean == null));
  }

  Future<void> _delete(ScanRecord r) async {
    final ok = await confirmAction(
      context,
      title: 'Delete this scan?',
      message: 'It will be removed from History on this iPhone.',
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    await AppScope.read(context).history.remove(r.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    return ListenableBuilder(
      listenable: s.history,
      builder: (context, _) {
        final r = s.history.byId(widget.recordId);
        if (r == null) {
          return const Scaffold(
            body: EmptyState(
              icon: CupertinoIcons.trash,
              title: 'Scan deleted',
              message: 'This scan is no longer in History.',
            ),
          );
        }
        _label ??= TextEditingController(text: r.label ?? '');
        return Scaffold(
          appBar: CupertinoNavigationBar(
            backgroundColor: p.surface.withValues(alpha: 0.92),
            previousPageTitle: 'History',
            middle: Text(r.format.label, style: TextStyle(color: p.text)),
            trailing: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => _delete(r),
              child: Icon(
                CupertinoIcons.trash,
                color: p.danger,
                semanticLabel: 'Delete scan',
              ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.only(top: KsSpace.m, bottom: KsSpace.xl),
            children: [
              Container(
                margin: const EdgeInsets.symmetric(horizontal: KsSpace.m),
                padding: const EdgeInsets.only(top: KsSpace.m),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ResultSheet(
                  key: ValueKey('${r.id}-${r.favorite}'),
                  record: r,
                  initiallySaved: true,
                  showScanNext: false,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  KsSpace.l,
                  KsSpace.l,
                  KsSpace.l,
                  KsSpace.s,
                ),
                child: const SectionHeader('Label'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: KsSpace.m),
                child: Focus(
                  onFocusChange: (f) {
                    if (!f) _saveLabel(r);
                  },
                  child: CupertinoTextField(
                    controller: _label,
                    placeholder: 'Add a label to find this later',
                    padding: const EdgeInsets.all(14),
                    style: TextStyle(color: p.text),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onSubmitted: (_) => _saveLabel(r),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  KsSpace.l,
                  KsSpace.l,
                  KsSpace.l,
                  0,
                ),
                child: Text(
                  [
                    'Scanned ${fullTimestamp(r.scannedAt)}',
                    switch (r.source) {
                      ScanSource.camera => 'Camera',
                      ScanSource.image => 'Imported image',
                      ScanSource.batch => 'Batch · quantity ${r.quantity}',
                      ScanSource.manual => 'Entered manually',
                    },
                  ].join('\n'),
                  style: TextStyle(
                    color: p.mutedText,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
