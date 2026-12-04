import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_core/widgets/truck_art.dart';

/// The three booking modes home offers (web BookTruck.jsx step 1).
enum HomeService { fullTruck, partTruck, bookLater }

/// "Choose your service" sheet opened from a truck card (or the pickup bar)
/// on home. Shows the truck the user picked so it is clear what will be
/// pre-selected in the booking flow, then the three booking modes.
Future<HomeService?> showHomeServiceSheet(
  BuildContext context, {
  VehicleOption? vehicle,
  String? vehicleLabel,
}) {
  return showModalBottomSheet<HomeService>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    elevation: 0,
    builder: (context) =>
        _HomeServiceSheet(vehicle: vehicle, vehicleLabel: vehicleLabel),
  );
}

class _HomeServiceSheet extends StatelessWidget {
  const _HomeServiceSheet({this.vehicle, this.vehicleLabel});

  final VehicleOption? vehicle;
  final String? vehicleLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final selected = vehicle;

    void pick(HomeService service) {
      HapticFeedback.lightImpact();
      Navigator.of(context).pop(service);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 16, bottom: 16),
          child: Material(
            color: context.colors.surface,
            shape: const CircleBorder(),
            elevation: 2,
            shadowColor: Colors.black26,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).pop(),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  AppIcons.close_rounded,
                  size: 24,
                  color: context.colors.textPrimary,
                  semanticLabel: MaterialLocalizations.of(
                    context,
                  ).closeButtonLabel,
                ),
              ),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(
            AppSpace.page,
            20,
            AppSpace.page,
            AppSpace.page + bottomInset,
          ),
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppSpace.sheetRadius),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Choose your service', style: AppType.title(context)),
              if (selected != null) ...[
                const SizedBox(height: 14),
                _SelectedTruckStrip(
                  vehicle: selected,
                  label: vehicleLabel ?? selected.label,
                ),
              ],
              const SizedBox(height: 16),
              _ServiceCard(
                title: l10n.tripTypeFullTruck,
                subtitle: 'The whole truck for your load',
                art: const _ServiceArt('22ft'),
                onTap: () => pick(HomeService.fullTruck),
              ),
              const SizedBox(height: AppSpace.gap),
              _ServiceCard(
                title: l10n.tripTypePartTruck,
                subtitle: 'Share space on a truck going your way',
                art: const _ServiceArt('part'),
                onTap: () => pick(HomeService.partTruck),
              ),
              const SizedBox(height: AppSpace.gap),
              _ServiceCard(
                title: l10n.checkoutBookLater,
                subtitle: 'Pick a date and time for pickup',
                art: const _ServiceArt(
                  '14ft',
                  badge: AppIcons.calendar_clock_rounded,
                ),
                onTap: () => pick(HomeService.bookLater),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SelectedTruckStrip extends StatelessWidget {
  const _SelectedTruckStrip({required this.vehicle, required this.label});

  final VehicleOption vehicle;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        color: context.colors.brandFill,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        border: Border.all(color: context.colors.brandBorder),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 60,
            height: 40,
            child: TruckArt(
              category: vehicle.id.isNotEmpty ? vehicle.id : vehicle.label,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.title(context),
                ),
                if (vehicle.capacity.trim().isNotEmpty)
                  Text(
                    vehicle.capacity,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body(context),
                  ),
              ],
            ),
          ),
          Icon(AppIcons.check_circle_rounded, size: 20, color: AppColors.brand),
        ],
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.title,
    required this.subtitle,
    required this.art,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Widget art;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.fillSubtle,
      borderRadius: BorderRadius.circular(AppSpace.cardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 104,
          child: Row(
            children: [
              SizedBox(width: 150, child: art),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppType.title(context),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body(context),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, right: 12),
                child: Icon(
                  AppIcons.chevron_right_rounded,
                  size: 20,
                  color: context.colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceArt extends StatelessWidget {
  const _ServiceArt(this.category, {this.badge});

  final String category;
  final IconData? badge;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 4, 8),
          child: TruckArt(category: category),
        ),
        if (badge != null)
          Positioned(
            right: 4,
            top: 10,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: AppColors.brand,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.surface, width: 2),
              ),
              child: Icon(badge, size: 14, color: Colors.white),
            ),
          ),
      ],
    );
  }
}
