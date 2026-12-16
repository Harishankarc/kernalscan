import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../features/scanner/domain/code_format.dart';
import '../theme/ks_colors.dart';
import '../theme/ks_theme.dart';

/// The supplied Kernalscape mark on a small white tile (legible on camera).
class BrandTile extends StatelessWidget {
  const BrandTile({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.16),
      decoration: BoxDecoration(
        color: KsColors.white,
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      child: Image.asset('assets/images/mark.png', fit: BoxFit.contain),
    ),
  );
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.color, this.size = 28});
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: 'KernalScan',
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandTile(size: size),
          const SizedBox(width: KsSpace.s),
          Text(
            'KernalScan',
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Format label. Text + outline, never colour alone.
class FormatBadge extends StatelessWidget {
  const FormatBadge(this.format, {super.key, this.onDark = false});
  final CodeFormat format;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final p = onDark ? KsPalette.dark : KsPalette.of(context);
    return Semantics(
      label: 'Format ${format.label}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            border: Border.all(color: p.accentText, width: 1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            format.label,
            style: TextStyle(
              color: p.accentText,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
    );
  }
}

IconData formatIcon(CodeFormat f) =>
    f.linear ? CupertinoIcons.barcode : CupertinoIcons.qrcode;

/// Mint fill, dark ink text. The single primary action on a screen.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: KsColors.mint,
            disabledColor: KsColors.mint.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
            onPressed: onPressed,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: KsColors.ink, size: 20),
                  const SizedBox(width: KsSpace.s),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: KsColors.ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tinted secondary button (same height as [PrimaryButton]).
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.destructive = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    final fg = destructive ? p.danger : p.accentText;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: fg.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            onPressed: onPressed,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: fg, size: 20),
                  const SizedBox(width: KsSpace.s),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: fg,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Icon over a short label; used for the result sheet action row.
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.semanticLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel ?? label,
      child: ExcludeSemantics(
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          minimumSize: const Size(KsSpace.touch, KsSpace.touch),
          onPressed: onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: p.accentText),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(fontSize: 13, color: p.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round translucent control for use over the camera.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.active = false,
    this.size = 44,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: active,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox(
            width: KsSpace.touch,
            height: KsSpace.touch,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active ? KsColors.mint : KsColors.scrim,
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: onPressed == null
                      ? KsColors.mutedOnDark
                      : (active ? KsColors.ink : KsColors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Native-feeling bottom sheet with a drag handle.
Future<T?> showKsSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool expand = false,
}) {
  final p = KsPalette.of(context);
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: p.surface,
    barrierColor: const Color(0x66000000),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (ctx) => expand
        ? FractionallySizedBox(heightFactor: 0.92, child: builder(ctx))
        : builder(ctx),
  );
}

/// Cupertino confirmation. Returns true only on the confirming action.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = true,
  String cancelLabel = 'Cancel',
}) async {
  final ok = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelLabel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: destructive,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<void> showNotice(
  BuildContext context, {
  required String title,
  required String message,
}) => showCupertinoDialog<void>(
  context: context,
  builder: (ctx) => CupertinoAlertDialog(
    title: Text(title),
    content: Text(message),
    actions: [
      CupertinoDialogAction(
        isDefaultAction: true,
        onPressed: () => Navigator.pop(ctx),
        child: const Text('OK'),
      ),
    ],
  ),
);

void showToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        action: actionLabel == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
      ),
    );
}

/// Grouped-list section header in iOS style.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 13,
        letterSpacing: 0.3,
        color: KsPalette.of(context).mutedText,
      ),
    ),
  );
}

/// Centered empty/no-match state.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(KsSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: p.mutedText),
            const SizedBox(height: KsSpace.m),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: p.text,
              ),
            ),
            const SizedBox(height: KsSpace.s),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: p.mutedText, height: 1.35),
            ),
            if (action != null) ...[const SizedBox(height: KsSpace.l), action!],
          ],
        ),
      ),
    );
  }
}

String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

/// Tabular figures for counts.
const countStyle = TextStyle(fontFeatures: tabularFigures);
