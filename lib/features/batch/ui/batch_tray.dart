import 'package:flutter/cupertino.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme/ks_colors.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../../scanner/domain/payload.dart';

/// Live batch summary over the camera: latest value, totals, Undo, +1,
/// Finish. The camera keeps running underneath.
class BatchTray extends StatelessWidget {
  const BatchTray({super.key, required this.onFinish});
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ListenableBuilder(
      listenable: s.batch,
      builder: (context, _) {
        final session = s.batch.session;
        final latest = session.latest;
        final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
        final counts = Semantics(
          label:
              '${plural(session.totalUnits, 'unit')}, ${session.uniqueCount} unique',
          child: ExcludeSemantics(
            child: Text(
              '${plural(session.totalUnits, 'unit')} · ${session.uniqueCount} unique',
              style: const TextStyle(
                color: KsColors.mutedOnDark,
                fontSize: 15,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
        );
        final product = latest == null
            ? null
            : s.catalog.cached(latest.value, latest.format);
        if (latest != null && product == null) {
          s.catalog.lookup(latest.value, latest.format);
        }
        return Container(
          padding: const EdgeInsets.fromLTRB(KsSpace.m, 10, KsSpace.s, 6),
          decoration: BoxDecoration(
            color: const Color(0xD918212A),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                label: latest == null
                    ? 'Batch empty'
                    : 'Latest: ${product?.name ?? maskedPreview(latest.value)}, '
                          'quantity ${latest.quantity}',
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          latest == null
                              ? 'Point at the first item'
                              : (product?.name ?? maskedPreview(latest.value)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: KsColors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (latest != null) ...[
                        const SizedBox(width: KsSpace.s),
                        Text(
                          '×${latest.quantity}',
                          style: const TextStyle(
                            color: KsColors.mint,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                        const SizedBox(width: KsSpace.s),
                        FormatBadge(latest.format, onDark: true),
                        const SizedBox(width: KsSpace.s),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              if (stacked) ...[counts, const SizedBox(height: KsSpace.xs)],
              Row(
                children: [
                  if (stacked) const Spacer() else Expanded(child: counts),
                  _TrayButton(
                    icon: CupertinoIcons.arrow_uturn_left,
                    label: 'Undo',
                    semantic: session.undoDescription ?? 'Undo',
                    onPressed: session.canUndo
                        ? () {
                            s.batch.undo();
                            s.haptics.selection();
                          }
                        : null,
                  ),
                  _TrayButton(
                    icon: CupertinoIcons.plus,
                    label: '+1',
                    semantic: 'Add one more of the latest item',
                    onPressed: latest == null
                        ? null
                        : () {
                            s.batch.increment(latest.key);
                            s.haptics.success();
                          },
                  ),
                  const SizedBox(width: 4),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(KsSpace.touch, KsSpace.touch),
                    color: KsColors.mint,
                    borderRadius: BorderRadius.circular(10),
                    onPressed: session.isEmpty ? null : onFinish,
                    disabledColor: KsColors.mint.withValues(alpha: 0.35),
                    child: const Text(
                      'Finish',
                      style: TextStyle(
                        color: KsColors.ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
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

class _TrayButton extends StatelessWidget {
  const _TrayButton({
    required this.icon,
    required this.label,
    required this.semantic,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final String semantic;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: semantic,
    child: ExcludeSemantics(
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(KsSpace.touch, KsSpace.touch),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: onPressed == null ? KsColors.mutedOnDark : KsColors.white,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                color: onPressed == null
                    ? KsColors.mutedOnDark
                    : KsColors.white,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
