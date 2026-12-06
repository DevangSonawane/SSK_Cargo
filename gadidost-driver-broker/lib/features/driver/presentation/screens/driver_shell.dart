import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_driver_broker/features/driver/data/driver_dashboard_models.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_theme.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/widgets/driver_flow_widgets.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';

/// Driver tabs: Home, Trips, Earnings, Profile on the client app's docked
/// bar, under a plain title row (no coloured header) like the client app.
class DriverShell extends ConsumerStatefulWidget {
  const DriverShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends ConsumerState<DriverShell> {
  @override
  void didUpdateWidget(covariant DriverShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationShell.currentIndex !=
            widget.navigationShell.currentIndex &&
        widget.navigationShell.currentIndex == 1) {
      ref.invalidate(driverDashboardProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.watch(authSessionProvider).valueOrNull;
    final displayName = session?.user.displayName;
    final firstName = displayName?.split(' ').first ?? l10n.driver;
    final index = widget.navigationShell.currentIndex;
    final title = switch (index) {
      0 => l10n.helloName(firstName),
      1 => l10n.driverEarningsTrips,
      2 => l10n.navEarnings,
      _ => l10n.navProfile,
    };

    return Theme(
      data: AppTheme.clientLight,
      child: Builder(
        builder: (context) => Scaffold(
          extendBody: true,
          backgroundColor: context.colors.canvas,
          body: Stack(
            children: [
              Positioned.fill(
                child: Column(
                  children: [
                    _DriverTitleBar(
                      title: title,
                      onNotifications: () =>
                          context.push('/driver/notifications'),
                    ),
                    // The title bar already sits below the status bar.
                    Expanded(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeTop: true,
                        child: widget.navigationShell,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: DriverBottomBar(
                  currentIndex: index,
                  onTap: (next) {
                    if (next == index) return;
                    widget.navigationShell.goBranch(
                      next,
                      initialLocation: false,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DriverTitleBar extends StatelessWidget {
  const _DriverTitleBar({required this.title, required this.onNotifications});

  final String title;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.page + 4,
        MediaQuery.paddingOf(context).top + 8,
        AppSpace.page - 4,
        4,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.screenTitle(context),
            ),
          ),
          IconButton(
            onPressed: onNotifications,
            tooltip: AppLocalizations.of(context)!.notifications,
            icon: Icon(
              AppIcons.notifications_none_rounded,
              color: context.colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
