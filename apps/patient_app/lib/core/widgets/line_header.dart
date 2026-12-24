import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// The green top of the pages drawn with the line (boards P17 and P17b): back, a title with a small line under it, and at
/// most one small pill on the right. Its height is [height], so rings and lines keep their place from page to page.
class LineHeader extends StatelessWidget {
  const LineHeader({super.key, required this.title, required this.subtitle, this.onBack, this.back = true, this.action, this.onAction});
  final String title;
  final String subtitle;
  final bool back;
  final VoidCallback? onBack;
  final String? action;
  final VoidCallback? onAction;

  static double height(BuildContext context) =>
      MediaQuery.paddingOf(context).top + 88 * MediaQuery.textScalerOf(context).scale(10).clamp(10, 15) / 10;

  @override
  Widget build(BuildContext context) => Container(
        height: height(context),
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top, 14, 0),
        decoration: AppColors.headerBox(32),
        child: Row(children: [
          if (back) ...[HeaderBackButton(onPressed: onBack), const SizedBox(width: 12)],
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.reduced(context) ? Duration.zero : Motion.base,
              layoutBuilder: (now, old) => Stack(alignment: Alignment.centerLeft, children: [...old, ?now]),
              child: Column(
                key: ValueKey(title),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.titleMedium.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.onPrimary)),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(subtitle,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelSmall.copyWith(fontSize: 12.5, color: AppColors.onPrimaryMuted)),
                ],
              ),
            ),
          ),
          if (action != null)
            // 48 dp to press, a 34 dp pill to see.
            Semantics(
              button: true,
              label: action,
              excludeSemantics: true,
              onTap: onAction,
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onAction,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Center(
                    widthFactor: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(color: AppColors.headerChip, borderRadius: BorderRadius.circular(Radii.pill)),
                      child: Text(action!, style: AppText.labelMedium.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.onPrimary)),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}
