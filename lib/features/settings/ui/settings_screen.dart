import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../../batch/domain/batch_session.dart';
import '../../catalog/ui/catalog_screen.dart';
import '../../export/domain/export_model.dart';
import '../../scanner/domain/code_format.dart';
import '../data/settings_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([s.settings, s.history, s.catalog]),
      builder: (context, _) {
        final v = s.settings.value;
        void set(AppSettingsUpdate f) => s.settings.update(f(v));

        return CustomScrollView(
          slivers: [
            CupertinoSliverNavigationBar(
              largeTitle: const Text('Settings'),
              backgroundColor: p.background.withValues(alpha: 0.92),
              border: null,
            ),
            SliverList.list(
              children: [
                _Section(
                  header: 'Appearance',
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(KsSpace.m),
                      child: CupertinoSlidingSegmentedControl<ThemeMode>(
                        groupValue: v.themeMode,
                        onValueChanged: (m) =>
                            set((x) => x.copyWith(themeMode: m ?? x.themeMode)),
                        children: const {
                          ThemeMode.system: _Seg('System'),
                          ThemeMode.light: _Seg('Light'),
                          ThemeMode.dark: _Seg('Dark'),
                        },
                      ),
                    ),
                  ],
                ),
                _Section(
                  header: 'Scanning',
                  footer:
                      'In Batch mode a code held still is counted once. It counts again after it has been out of the frame for 2 seconds, or when you tap +1.',
                  children: [
                    _SwitchTile(
                      title: 'Haptics',
                      value: v.haptics,
                      onChanged: (b) => set((x) => x.copyWith(haptics: b)),
                    ),
                    _ChoiceTile<DuplicatePolicy>(
                      title: 'Batch repeats',
                      value: v.duplicatePolicy,
                      options: {
                        for (final d in DuplicatePolicy.values) d: d.label,
                      },
                      onChanged: (d) =>
                          set((x) => x.copyWith(duplicatePolicy: d)),
                    ),
                    _SwitchTile(
                      title: 'Count every code in view',
                      subtitle:
                          'Batch: count all codes inside the frame at once',
                      value: v.batchCountAll,
                      onChanged: (b) =>
                          set((x) => x.copyWith(batchCountAll: b)),
                    ),
                    _NavTile(
                      title: 'Supported formats',
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => const FormatsScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
                _Section(
                  header: 'History',
                  footer: v.saveHistory
                      ? 'Scans and finished batches are saved on this iPhone. Wi-Fi passwords and one-time-password codes are not saved unless you allow it below or tap Favorite.'
                      : 'New scans and batches are not saved. Existing history stays until you clear it. Tapping Favorite still saves that one scan, and you can always export a batch.',
                  children: [
                    _SwitchTile(
                      title: 'Save history',
                      value: v.saveHistory,
                      onChanged: (b) => set((x) => x.copyWith(saveHistory: b)),
                    ),
                    _SwitchTile(
                      title: 'Save codes with passwords',
                      subtitle: 'Wi-Fi passwords, one-time-password secrets',
                      value: v.saveSensitive,
                      onChanged: v.saveHistory
                          ? (b) => set((x) => x.copyWith(saveSensitive: b))
                          : null,
                    ),
                  ],
                ),
                _Section(
                  header: 'Products and export',
                  children: [
                    _NavTile(
                      title: 'Product catalogue',
                      detail: s.catalog.isEmpty ? 'None' : '${s.catalog.count}',
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => const CatalogScreen(),
                        ),
                      ),
                    ),
                    _NavTile(
                      title: 'Export columns',
                      detail: v.exportPreset.name,
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => const ExportColumnsScreen(),
                        ),
                      ),
                    ),
                    _SwitchTile(
                      title: 'Spreadsheet-safe CSV',
                      subtitle:
                          'Prefix values starting with = + - @ with an apostrophe',
                      value: v.spreadsheetSafe,
                      onChanged: (b) =>
                          set((x) => x.copyWith(spreadsheetSafe: b)),
                    ),
                  ],
                ),
                _Section(
                  header: 'Saved data',
                  footer:
                      'Clears scan history and the product catalogue. Settings are kept.',
                  children: [
                    CupertinoListTile(
                      title: Text(
                        'Clear saved data',
                        style: TextStyle(color: p.danger),
                      ),
                      onTap: () async {
                        final ok = await confirmAction(
                          context,
                          title: 'Clear all saved data?',
                          message:
                              '${s.history.records.length} scans and ${s.catalog.count} products will be deleted from this iPhone.',
                          confirmLabel: 'Clear',
                        );
                        if (!ok) return;
                        await s.history.clear();
                        await s.catalog.clear();
                        if (context.mounted) {
                          showToast(context, 'Saved data cleared');
                        }
                      },
                    ),
                  ],
                ),
                _Section(
                  header: 'Privacy',
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(KsSpace.m),
                      child: Text(
                        'KernalScan works offline. It has no account, server, analytics, ads or trackers, and never looks codes up online. '
                        'The camera is used only while the Scan tab is open, and camera frames are never saved. '
                        'Scans, batches and your product catalogue are stored only on this iPhone and leave it only when you copy, share or export them. '
                        'Links open only after you confirm.',
                        style: TextStyle(
                          color: p.text,
                          fontSize: 15,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KsSpace.l,
                    KsSpace.l,
                    KsSpace.l,
                    140,
                  ),
                  child: Column(
                    children: [
                      const BrandTile(size: 40),
                      const SizedBox(height: KsSpace.s),
                      Text(
                        'KernalScan by Kernalscape',
                        style: TextStyle(
                          color: p.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Version ${s.versionLabel}',
                        style: TextStyle(
                          color: p.mutedText,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

typedef AppSettingsUpdate = AppSettings Function(AppSettings);

class _Section extends StatelessWidget {
  const _Section({required this.header, required this.children, this.footer});
  final String header;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(KsSpace.m, KsSpace.m, KsSpace.m, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(KsSpace.m, 0, KsSpace.m, 6),
            child: SectionHeader(header),
          ),
          Container(
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, indent: KsSpace.m, color: p.separator),
                  children[i],
                ],
              ],
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(KsSpace.m, 6, KsSpace.m, 0),
              child: Text(
                footer!,
                style: TextStyle(
                  color: p.mutedText,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: KsSpace.m,
            vertical: 8,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: onChanged == null ? p.mutedText : p.text,
                        fontSize: 17,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: TextStyle(color: p.mutedText, fontSize: 13),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: KsSpace.s),
              CupertinoSwitch(
                value: value,
                activeTrackColor: p.accentFill,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.title, required this.onTap, this.detail});
  final String title;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KsSpace.m,
              vertical: 8,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(color: p.text, fontSize: 17),
                  ),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: TextStyle(
                      color: p.mutedText,
                      fontSize: 17,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                const SizedBox(width: KsSpace.s),
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 16,
                  color: p.mutedText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return _NavTile(
      title: title,
      detail: options[value],
      onTap: () => showCupertinoModalPopup<void>(
        context: context,
        builder: (ctx) => CupertinoActionSheet(
          title: Text(title),
          actions: [
            for (final e in options.entries)
              CupertinoActionSheetAction(
                isDefaultAction: e.key == value,
                onPressed: () {
                  onChanged(e.key);
                  Navigator.pop(ctx);
                },
                child: Text(e.key == value ? '${e.value}  ✓' : e.value),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ),
      ),
    );
  }
}

class _Seg extends StatelessWidget {
  const _Seg(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

/// Choose the export layout: Standard, ERP, or a custom column set.
class ExportColumnsScreen extends StatelessWidget {
  const ExportColumnsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = KsPalette.of(context);
    return ListenableBuilder(
      listenable: s.settings,
      builder: (context, _) {
        final v = s.settings.value;
        Widget preset(ExportPreset e) => InkWell(
          onTap: () => s.settings.update(v.copyWith(exportPresetId: e.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KsSpace.m,
              vertical: 12,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.name,
                        style: TextStyle(color: p.text, fontSize: 17),
                      ),
                      Text(
                        e.description,
                        style: TextStyle(color: p.mutedText, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                if (v.exportPresetId == e.id)
                  Icon(
                    CupertinoIcons.checkmark_alt,
                    color: p.accentText,
                    semanticLabel: 'Selected',
                  ),
              ],
            ),
          ),
        );
        return Scaffold(
          appBar: CupertinoNavigationBar(
            backgroundColor: p.surface.withValues(alpha: 0.92),
            previousPageTitle: 'Settings',
            middle: Text('Export Columns', style: TextStyle(color: p.text)),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: KsSpace.xl),
            children: [
              _Section(
                header: 'Layout',
                footer:
                    'ERP stock count uses item code, barcode, description and unit from your product catalogue. Import with the barcode column as Text to keep leading zeros.',
                children: [
                  preset(ExportPreset.standard),
                  preset(ExportPreset.erp),
                  preset(ExportPreset.custom(v.customColumns)),
                ],
              ),
              if (v.exportPresetId == 'custom')
                _Section(
                  header: 'Custom columns',
                  footer: 'Columns are exported in this order.',
                  children: [
                    for (final c in ExportColumn.values)
                      _SwitchTile(
                        title: c.title,
                        value: v.customColumns.contains(c),
                        onChanged: (on) {
                          final next = [
                            for (final x in ExportColumn.values)
                              if (x == c ? on : v.customColumns.contains(x)) x,
                          ];
                          if (next.isEmpty) return; // keep at least one
                          s.settings.update(v.copyWith(customColumns: next));
                        },
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class FormatsScreen extends StatelessWidget {
  const FormatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Scaffold(
      appBar: CupertinoNavigationBar(
        backgroundColor: p.surface.withValues(alpha: 0.92),
        previousPageTitle: 'Settings',
        middle: Text('Supported Formats', style: TextStyle(color: p.text)),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: KsSpace.xl),
        children: [
          _Section(
            header: 'Read by the camera and from images',
            footer: CodeFormat.iosUpcANote,
            children: [
              for (final f in CodeFormat.requested)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KsSpace.m,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(formatIcon(f), color: p.accentText),
                      const SizedBox(width: KsSpace.m),
                      Expanded(
                        child: Text(
                          f.label,
                          style: TextStyle(color: p.text, fontSize: 17),
                        ),
                      ),
                      Text(
                        f == CodeFormat.upcA ? 'as EAN-13' : 'Yes',
                        style: TextStyle(color: p.mutedText),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
