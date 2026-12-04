import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gadidost_core/widgets/empty_state_view.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/providers/app_providers.dart';
import 'package:gadidost_core/services/app_socket_service.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/booking/data/client_booking_models.dart';
import 'package:gadidost_core/features/booking/controllers/client_bookings_controller.dart';
import 'package:gadidost_client/screens/tracking_details_screen.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';
import 'package:gadidost_client/widgets/book_again.dart';
import 'package:gadidost_client/widgets/booking_order_card.dart';

class ClientDeliveryScreen extends ConsumerStatefulWidget {
  const ClientDeliveryScreen({super.key});

  @override
  ConsumerState<ClientDeliveryScreen> createState() =>
      _ClientDeliveryScreenState();
}

class _ClientDeliveryScreenState extends ConsumerState<ClientDeliveryScreen> {
  static const int _pageSize = 10;
  final int _page = 1;
  String? _liveRefreshToken;
  StreamSubscription<Map<String, dynamic>>? _driverRequestSubscription;
  StreamSubscription<Map<String, dynamic>>? _tripStatusSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreBottomNav());
  }

  void _restoreBottomNav() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent ?? true) {
      ref.read(bottomNavVisibleProvider.notifier).state = true;
    }
  }

  ClientBookingsQuery get _currentQuery {
    return (status: null, page: _page, limit: _pageSize);
  }

  Future<void> _refreshBookings() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      return;
    }

    final refreshed = ref.refresh(clientBookingsProvider(_currentQuery).future);
    await refreshed;
  }

  String _csvCell(Object? value) {
    return '"${(value ?? '').toString().replaceAll('"', '""')}"';
  }

  Future<void> _exportBookings(List<ClientBooking> bookings) async {
    final l10n = AppLocalizations.of(context)!;
    final rows = [
      [
        l10n.bookingId,
        l10n.date,
        l10n.pickup,
        l10n.dropOff,
        l10n.truckType,
        l10n.status,
      ],
      ...bookings.map(
        (booking) => [
          _bookingRef(booking, l10n),
          _bookingDate(booking),
          booking.pickupLocation,
          booking.dropoffLocation,
          booking.vehicleType,
          bookingStatusDisplay(
            AppLocalizations.of(context)!,
            bookingStatusDisplay(
              AppLocalizations.of(context)!,
              booking.displayStatusLabel,
            ),
          ),
        ],
      ),
    ];
    final csv = rows.map((row) => row.map(_csvCell).join(',')).join('\n');
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.bookingsCsvCopied),
        backgroundColor: const Color(0xFF2FA56E),
      ),
    );
  }

  Future<void> _openBooking(ClientBooking booking) async {
    ref.read(bottomNavVisibleProvider.notifier).state = false;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => TrackingDetailsScreen(
          shipment: trackingShipmentFromBooking(booking),
          booking: booking,
        ),
      ),
    );
    _restoreBottomNav();
  }

  Future<void> _ensureLiveRefresh() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final accessToken = session?.tokens.accessToken;
    if (accessToken == null ||
        accessToken.isEmpty ||
        _liveRefreshToken == accessToken) {
      return;
    }

    _liveRefreshToken = accessToken;
    final socketService = ref.read(appSocketServiceProvider);
    await socketService.ensureConnected(accessToken: accessToken);

    _driverRequestSubscription?.cancel();
    _driverRequestSubscription = socketService.driverRequestStream.listen((_) {
      if (mounted) {
        ref.invalidate(clientBookingsProvider(_currentQuery));
      }
    });

    _tripStatusSubscription?.cancel();
    _tripStatusSubscription = socketService.tripStatusStream.listen((_) {
      if (mounted) {
        ref.invalidate(clientBookingsProvider(_currentQuery));
      }
    });
  }

  @override
  void dispose() {
    _driverRequestSubscription?.cancel();
    _tripStatusSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreBottomNav());
    final l10n = AppLocalizations.of(context)!;
    final session = ref.watch(authSessionProvider).valueOrNull;
    final query = _currentQuery;
    final bookingsAsync = session == null
        ? null
        : ref.watch(clientBookingsProvider(query));

    if (session != null) {
      _ensureLiveRefresh();
    }

    return SafeArea(
      child: RefreshIndicator(
        color: const Color(0xFF2FA56E),
        onRefresh: _refreshBookings,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            12,
            16,
            12,
            ClientBottomBar.barHeight +
                MediaQuery.paddingOf(context).bottom +
                20,
          ),
          children: [
            _BookingsHeader(
              onExport: bookingsAsync?.valueOrNull?.bookings.isEmpty == false
                  ? () {
                      _exportBookings(bookingsAsync!.valueOrNull!.bookings);
                    }
                  : null,
              onNewBooking: () => context.go('/client/home'),
            ),
            const SizedBox(height: 16),
            if (session == null)
              _EmptyState(
                icon: AppIcons.lock_outline_rounded,
                title: l10n.signInToViewBookings,
                subtitle: l10n.signInToViewBookingsSubtitle,
              )
            else if (bookingsAsync == null)
              const SizedBox.shrink()
            else
              bookingsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: SkeletonCardList(showLeading: false),
                ),
                error: (error, _) => _EmptyState(
                  icon: AppIcons.error_outline_rounded,
                  title: l10n.couldNotLoadBookings,
                  subtitle: userFacingError(error),
                  actionLabel: l10n.tryAgain,
                  onAction: _refreshBookings,
                ),
                data: (page) {
                  final bookings = page.bookings;

                  if (bookings.isEmpty) {
                    return _EmptyState(
                      icon: AppIcons.local_shipping_rounded,
                      iconTint: const Color(0xFFEAF8EF),
                      iconBorder: const Color(0xFFD7EBDD),
                      iconColor: const Color(0xFF2FA56E),
                      title: l10n.nothingMovingYet,
                      subtitle: l10n.nothingMovingYetSubtitle,
                    );
                  }

                  final ongoing = bookings
                      .where((b) => !isFinishedBooking(b.status))
                      .toList(growable: false);
                  final past = bookings
                      .where((b) => isFinishedBooking(b.status))
                      .toList(growable: false);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (ongoing.isNotEmpty)
                        _BookingsSection(
                          title: 'Ongoing',
                          bookings: ongoing,
                          onOpenBooking: _openBooking,
                        ),
                      if (ongoing.isNotEmpty && past.isNotEmpty)
                        const SizedBox(height: 12),
                      if (past.isNotEmpty)
                        _BookingsSection(
                          title: 'Past',
                          bookings: past,
                          onOpenBooking: _openBooking,
                          onBookAgain: (booking) =>
                              bookAgain(context, ref, booking),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _BookingsHeader extends StatelessWidget {
  const _BookingsHeader({required this.onExport, required this.onNewBooking});

  final VoidCallback? onExport;
  final VoidCallback onNewBooking;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(l10n.myBookings, style: AppType.screenTitle(context)),
          ),
          IconButton(
            onPressed: onExport,
            tooltip: l10n.export,
            icon: const Icon(AppIcons.download_rounded, size: 22),
            color: context.colors.textSecondary,
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: onNewBooking,
            icon: const Icon(AppIcons.add_rounded, size: 18),
            label: Text(l10n.newBooking),
            style: TextButton.styleFrom(
              foregroundColor: context.colors.brandEmphasis,
              textStyle: AppType.title(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _BookingsSection extends StatelessWidget {
  const _BookingsSection({
    required this.title,
    required this.bookings,
    required this.onOpenBooking,
    this.onBookAgain,
  });

  final String title;
  final List<ClientBooking> bookings;
  final ValueChanged<ClientBooking> onOpenBooking;
  final ValueChanged<ClientBooking>? onBookAgain;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
          child: Text(title, style: AppType.title(context)),
        ),
        for (final booking in bookings) ...[
          BookingOrderCard(
            booking: booking,
            onTap: () => onOpenBooking(booking),
            onBookAgain: onBookAgain != null && canBookAgain(booking)
                ? () => onBookAgain!(booking)
                : null,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

String _bookingRef(ClientBooking booking, AppLocalizations l10n) {
  if (booking.bookingNumber.isNotEmpty) return booking.bookingNumber;
  if (booking.bookingRef.isNotEmpty) return booking.bookingRef;
  return booking.id.isEmpty ? l10n.clientDeliveryBookingFallback : booking.id;
}

String _bookingDate(ClientBooking booking) {
  final value = booking.requestedAt;
  if (value == null) return '-';
  return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.iconTint,
    this.iconBorder,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? iconTint;
  final Color? iconBorder;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return EmptyStateView(
      icon: icon,
      title: title,
      message: subtitle,
      actionLabel: actionLabel,
      onAction: onAction,
      iconColor: iconColor,
    );
  }
}

class ClientBookingCard extends StatelessWidget {
  const ClientBookingCard({super.key, required this.booking, this.onTap});

  final ClientBooking booking;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final statusColor = _statusColor(
      booking.status,
      info: context.colors.infoEmphasis,
    );

    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: context.colors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3D9),
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(7),
                child: Image.asset(
                  'packages/gadidost_core/assets/package.png',
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking.displayTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      booking.displaySubtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.colors.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (booking.isExpress) ...[
                const _ExpressBadge(),
                const SizedBox(width: 6),
              ],
              _StatusBadge(
                label: bookingStatusDisplay(
                  AppLocalizations.of(context)!,
                  bookingStatusDisplay(
                    AppLocalizations.of(context)!,
                    booking.displayStatusLabel,
                  ),
                ),
                color: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 14,
                child: Column(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: const Color(0xFF2FA56E).withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2FA56E),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 2,
                      height: 28,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F4E8),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F4E8),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2FA56E),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.fromLabel,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.colors.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      booking.pickupLocation.isEmpty
                          ? l10n.pickupLocationNotProvided
                          : booking.pickupLocation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: context.colors.textSecondary,
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.shippingToLabel,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.colors.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      booking.dropoffLocation.isEmpty
                          ? l10n.dropOffLocationNotProvided
                          : booking.dropoffLocation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: context.colors.textSecondary,
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (booking.packageName.isNotEmpty ||
              booking.weight.isNotEmpty ||
              booking.vehicleType.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: context.colors.canvas,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    AppIcons.inventory_2_rounded,
                    color: context.colors.textSecondary,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [
                        if (booking.packageName.isNotEmpty) booking.packageName,
                        if (booking.weight.isNotEmpty) booking.weight,
                        if (booking.vehicleType.isNotEmpty) booking.vehicleType,
                      ].join(' • '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.colors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (booking.amountText.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        booking.amountText,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF1F88C9),
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if ((booking.pickupOtp ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            PickupOtpBanner(
              pickupOtp: booking.pickupOtp,
              pickupOtpVerified: booking.pickupOtpVerified,
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (booking.id.isNotEmpty)
                Text(
                  booking.id,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.colors.textTertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    if (onTap == null) {
      return card;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: card,
    );
  }
}

class _ExpressBadge extends StatelessWidget {
  const _ExpressBadge();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(AppIcons.bolt_rounded, size: 13, color: Color(0xFFEA580C)),
          const SizedBox(width: 3),
          Text(
            l10n.express,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: const Color(0xFFC2410C),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 10,
        ),
      ),
    );
  }
}

Color _statusColor(String status, {Color info = const Color(0xFF1F88C9)}) {
  switch (status.toLowerCase()) {
    case 'completed':
    case 'delivered':
      return const Color(0xFF2FA56E);
    case 'cancelled':
      return const Color(0xFFE23A4B);
    case 'confirmed':
    case 'assigned':
    case 'in_transit':
    case 'en_route_pickup':
    case 'picked_up':
      return info;
    case 'pending':
      return const Color(0xFFF59E0B);
    default:
      return const Color(0xFF667085);
  }
}
