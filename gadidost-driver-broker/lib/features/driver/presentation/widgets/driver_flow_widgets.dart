import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/widgets/app_bottom_bar.dart';

/// The driver's tabs on the same docked bar as the client app.
class DriverBottomBar extends StatelessWidget {
  const DriverBottomBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const double barHeight = AppBottomBar.barHeight;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppBottomBar(
      currentIndex: currentIndex,
      onTap: onTap,
      items: [
        AppBottomBarItem(label: l10n.navHome, icon: LucideIcons.house),
        AppBottomBarItem(
          label: l10n.driverEarningsTrips,
          icon: LucideIcons.receipt_text,
        ),
        AppBottomBarItem(label: l10n.navEarnings, icon: LucideIcons.wallet),
        AppBottomBarItem(label: l10n.navProfile, icon: LucideIcons.circle_user),
      ],
    );
  }
}
