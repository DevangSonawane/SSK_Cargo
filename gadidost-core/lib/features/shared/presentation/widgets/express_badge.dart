import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';

class ExpressBadge extends StatelessWidget {
  const ExpressBadge({super.key, this.compact = false, this.invert = false});

  final bool compact;
  final bool invert;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: invert ? Colors.white.withValues(alpha: 0.16) : const Color(
            0xFFFFF7ED,
          ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: invert
              ? Colors.white.withValues(alpha: 0.28)
              : const Color(0xFFFED7AA),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            AppIcons.bolt_rounded,
            size: compact ? 13 : 14,
            color: invert ? Colors.white : const Color(0xFFEA580C),
          ),
          const SizedBox(width: 3),
          Text(
            AppLocalizations.of(context)!.sharedExpressLabel,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: invert ? Colors.white : const Color(0xFFC2410C),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
