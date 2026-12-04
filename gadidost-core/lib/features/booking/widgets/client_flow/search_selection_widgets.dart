part of '../client_flow_widgets.dart';

class _SheetGrabber extends StatelessWidget {
  const _SheetGrabber();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: context.colors.line,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

/// Two-way "Trucks | Brokers" switch at the top of the vehicle sheet, with a
/// sliding white thumb behind the active option.
class _SearchModeSwitch extends StatelessWidget {
  const _SearchModeSwitch({
    required this.brokerMode,
    required this.trucksLabel,
    required this.brokersLabel,
    required this.onChanged,
  });

  final bool brokerMode;
  final String trucksLabel;
  final String brokersLabel;
  final ValueChanged<bool> onChanged;

  static const Duration _duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    Widget option(String label, IconData icon, bool isBroker) {
      final active = brokerMode == isBroker;
      final color = active ? AppColors.brand : context.colors.textSecondary;
      return Expanded(
        child: Semantics(
          button: true,
          selected: active,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(isBroker);
            },
            child: SizedBox(
              height: 44,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 8),
                  AnimatedDefaultTextStyle(
                    duration: _duration,
                    style: AppType.title(context).copyWith(
                      color: color,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    ),
                    child: Text(label),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.colors.fillSubtle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: _duration,
            curve: Curves.easeOutCubic,
            alignment: brokerMode
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              option(trucksLabel, AppIcons.local_shipping_rounded, false),
              option(brokersLabel, AppIcons.handshake_rounded, true),
            ],
          ),
        ],
      ),
    );
  }
}

class _CollapsedTruckSearchBar extends StatelessWidget {
  const _CollapsedTruckSearchBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: context.colors.brandFill,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              AppIcons.local_shipping_rounded,
              color: Color(0xFF2FA56E),
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.clientChooseTrucks,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: context.colors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Icon(
            AppIcons.keyboard_arrow_up_rounded,
            color: context.colors.textSecondary,
          ),
        ],
      ),
    );
  }
}

class _SearchModeCard extends StatelessWidget {
  const _SearchModeCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected
        ? context.colors.brandEmphasis
        : context.colors.textSecondary;
    return InkWell(
      onTap: () {
        HapticFeedback.mediumImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? context.colors.brandFill
              : context.colors.fillSubtle,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? const Color(0xFF2FA56E) : context.colors.line,
            width: selected ? 1.6 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(
                0xFF0B1F3A,
              ).withValues(alpha: selected ? 0.08 : 0.035),
              blurRadius: selected ? 16 : 10,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: foreground, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style:
                    Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ) ??
                    const TextStyle(),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchMethodSheet extends StatelessWidget {
  const _SearchMethodSheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpace.sheetRadius),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _EligibleBrokerTile extends StatelessWidget {
  const _EligibleBrokerTile({
    required this.broker,
    required this.selected,
    required this.onTap,
  });

  final _EligibleBroker broker;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final statusColor = broker.isOnline
        ? const Color(0xFF2FA56E)
        : const Color(0xFF98A2B3);
    final initials = broker.name.trim().isEmpty
        ? 'B'
        : broker.name
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((part) => part.characters.first.toUpperCase())
              .join();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(
          color: selected ? context.colors.brandFill : context.colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? const Color(0xFF2FA56E) : context.colors.line,
            width: selected ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0B1F3A).withValues(alpha: 0.045),
              blurRadius: 14,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: selected
                    ? const LinearGradient(
                        colors: [Color(0xFF2FA56E), Color(0xFF1F8F5F)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: selected ? null : context.colors.fillSubtle,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: Text(
                  initials,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected
                        ? Colors.white
                        : context.colors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          broker.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: context.colors.textPrimary,
                              ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          broker.isOnline ? 'Online' : 'Offline',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _BrokerMetaPill(
                        icon: AppIcons.local_shipping_rounded,
                        label:
                            '${broker.truckCount} truck${broker.truckCount == 1 ? '' : 's'}',
                        highlighted: true,
                      ),
                      if (broker.serviceCity.isNotEmpty)
                        _BrokerMetaPill(
                          icon: AppIcons.location_city_rounded,
                          label: broker.serviceCity,
                        ),
                      if (broker.phone.isNotEmpty)
                        _BrokerMetaPill(
                          icon: AppIcons.call_rounded,
                          label: broker.phone,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF2FA56E)
                    : context.colors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? const Color(0xFF2FA56E)
                      : context.colors.line,
                ),
              ),
              child: selected
                  ? const Icon(
                      AppIcons.check_rounded,
                      color: Colors.white,
                      size: 16,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _BrokerListHeader extends StatelessWidget {
  const _BrokerListHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.colors.brandFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.brandBorder),
      ),
      child: Row(
        children: [
          const Icon(
            AppIcons.verified_user_rounded,
            color: Color(0xFF2FA56E),
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$count verified broker${count == 1 ? '' : 's'} available',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: context.colors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrokerMetaPill extends StatelessWidget {
  const _BrokerMetaPill({
    required this.icon,
    required this.label,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? context.colors.brandFill
            : context.colors.fillSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12,
            color: highlighted
                ? const Color(0xFF2FA56E)
                : context.colors.textSecondary,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: highlighted
                  ? context.colors.brandEmphasis
                  : context.colors.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrokerLoadingCard extends StatelessWidget {
  const _BrokerLoadingCard({this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.colors.brandFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.colors.brandBorder),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message ?? AppLocalizations.of(context)!.clientFindingBrokers,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.colors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrokerEmptyCard extends StatelessWidget {
  const _BrokerEmptyCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.fillSubtle,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.colors.line),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: context.colors.fillSubtle,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: context.colors.textSecondary, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(AppLocalizations.of(context)!.clientSearchRetry),
          ),
        ],
      ),
    );
  }
}

class _HaltingInfoCard extends StatelessWidget {
  const _HaltingInfoCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF2D58A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            AppIcons.timer_outlined,
            size: 20,
            color: Color(0xFFB88900),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF6F5200),
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveryEstimateCard extends StatelessWidget {
  const _DeliveryEstimateCard({
    required this.estimatedDeliveryDate,
    required this.estimatedDeliveryDays,
    required this.expectedDeliveryHours,
    required this.isExpress,
  });

  final DateTime? estimatedDeliveryDate;
  final int? estimatedDeliveryDays;
  final double? expectedDeliveryHours;
  final bool isExpress;

  @override
  Widget build(BuildContext context) {
    final date = estimatedDeliveryDate;
    final days = estimatedDeliveryDays;
    final hours = expectedDeliveryHours;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.fillSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            AppIcons.calendar_month_rounded,
            color: context.colors.infoEmphasis,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (date != null)
                  Text(
                    'Estimated delivery by ${_formatDateOnly(date)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.colors.textSecondary,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                if (hours != null) ...[
                  if (date != null) const SizedBox(height: 3),
                  Text(
                    'SLA window: ~${_formatHours(hours)}${isExpress ? ' (Express)' : ''}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.colors.textSecondary,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ],
                if (days != null && days > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    '$days day${days == 1 ? '' : 's'} estimated from pickup.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.colors.textTertiary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpressBookingSummaryCard extends StatelessWidget {
  const _ExpressBookingSummaryCard({
    required this.surcharge,
    required this.expectedDeliveryHours,
    required this.insuranceIncluded,
  });

  final double surcharge;
  final double? expectedDeliveryHours;
  final bool insuranceIncluded;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFEA580C),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              AppIcons.bolt_rounded,
              color: Colors.white,
              size: 21,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Express Delivery selected',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (surcharge > 0)
                      '+${_formatRupees(surcharge)} Express surcharge',
                    if (expectedDeliveryHours != null)
                      'expected in ~${_formatHours(expectedDeliveryHours!)}',
                    if (insuranceIncluded) 'transit insurance included',
                  ].join(' · '),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFC2410C),
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpressDeliveryOptionCard extends StatelessWidget {
  const _ExpressDeliveryOptionCard({
    required this.selected,
    required this.loading,
    required this.surcharge,
    required this.expectedDeliveryHours,
    required this.insuranceIncluded,
    required this.onChanged,
  });

  final bool selected;
  final bool loading;
  final double surcharge;
  final double? expectedDeliveryHours;
  final bool insuranceIncluded;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final showQuote =
        selected &&
        !loading &&
        (surcharge > 0 || expectedDeliveryHours != null);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFFFF7ED) : context.colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? const Color(0xFFFFC89A) : context.colors.line,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFFEA580C)
                  : context.colors.fillSubtle,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              AppIcons.bolt_rounded,
              color: selected ? Colors.white : context.colors.textTertiary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Express Delivery',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Faster deadline for intra-city bookings.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(height: 6),
                  if (loading)
                    Text(
                      'Calculating surcharge...',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFEA580C),
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  else if (showQuote)
                    Text(
                      [
                        if (surcharge > 0)
                          '+${_formatRupees(surcharge)} surcharge',
                        if (expectedDeliveryHours != null)
                          'expected in ~${_formatHours(expectedDeliveryHours!)}',
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFEA580C),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (insuranceIncluded) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Includes transit insurance',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.colors.textTertiary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          Switch.adaptive(
            value: selected,
            onChanged: loading ? null : onChanged,
          ),
        ],
      ),
    );
  }
}

/// One truck in the vertical truck list. The selected truck grows into a
/// tall card with its art enlarged in the middle; the others are compact
/// rows. Everything animates between the two so picking a truck reads as
/// the truck "coming forward".
class _TruckChoiceTile extends StatelessWidget {
  const _TruckChoiceTile({
    required this.vehicle,
    required this.selected,
    required this.onTap,
  });

  final VehicleOption vehicle;
  final bool selected;
  final VoidCallback onTap;

  static const double rowHeight = 72;
  static const double heroHeight = 184;
  static const Duration _duration = Duration(milliseconds: 280);
  static const Curve _curve = Curves.easeOutCubic;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = localizedVehicleOptionLabel(l10n, vehicle);
    final price = vehicle.price.trim().startsWith('₹')
        ? vehicle.price.trim()
        : '';
    final capacity = vehicle.capacity.trim();
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: _duration,
        curve: _curve,
        height: selected ? heroHeight : rowHeight,
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [context.colors.brandFill, context.colors.surface],
                )
              : null,
          color: selected ? null : context.colors.surface,
          borderRadius: BorderRadius.circular(AppSpace.cardRadius),
          border: Border.all(
            color: selected ? AppColors.brand : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppSpace.cardRadius),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                const heroArtWidth = 176.0;
                const heroArtHeight = 108.0;
                return Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    AnimatedPositioned(
                      duration: _duration,
                      curve: _curve,
                      left: selected ? (width - heroArtWidth) / 2 : 4,
                      top: selected ? 10 : 10,
                      width: selected ? heroArtWidth : 80,
                      height: selected ? heroArtHeight : 52,
                      child: TruckArt(
                        category: vehicle.id.isNotEmpty
                            ? vehicle.id
                            : vehicle.label,
                      ),
                    ),
                    AnimatedPositioned(
                      duration: _duration,
                      curve: _curve,
                      left: selected ? 16 : 96,
                      right: price.isEmpty ? 16 : 96,
                      bottom: selected ? 14 : 14,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedDefaultTextStyle(
                            duration: _duration,
                            curve: _curve,
                            style: selected
                                ? AppType.screenTitle(
                                    context,
                                  ).copyWith(fontWeight: FontWeight.w700)
                                : AppType.title(context),
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (capacity.isNotEmpty)
                            Text(
                              capacity,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.body(context),
                            ),
                        ],
                      ),
                    ),
                    if (price.isNotEmpty)
                      AnimatedPositioned(
                        duration: _duration,
                        curve: _curve,
                        right: 16,
                        bottom: selected ? 22 : 24,
                        child: Text(price, style: AppType.price(context)),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
