import 'package:flutter/material.dart';

import 'package:gadidost_core/features/booking/data/client_booking_models.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_core/widgets/truck_art.dart';

/// One booking in a list: truck, date and fare on top, the route in a tinted
/// box, then the status and an optional "Book again" action.
class BookingOrderCard extends StatelessWidget {
  const BookingOrderCard({
    super.key,
    required this.booking,
    this.onTap,
    this.onBookAgain,
  });

  final ClientBooking booking;
  final VoidCallback? onTap;
  final VoidCallback? onBookAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final truckLabel = bookingTruckLabel(booking, l10n);
    final amount = groupRupees(booking.amountText.trim());
    final date = formatBookingTime(booking.requestedAt);
    final statusColor = bookingStatusColor(
      booking.status,
      info: context.colors.infoEmphasis,
    );
    final statusLabel = bookingStatusDisplay(l10n, booking.displayStatusLabel);
    final extraStops = booking.stops.where((s) => s.isExtraStop).length;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        boxShadow: AppSpace.cardShadow,
      ),
      child: Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.card),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 56,
                      height: 40,
                      child: TruckArt(category: booking.vehicleType),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            truckLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.label(context),
                          ),
                          if (date.isNotEmpty)
                            Text(date, style: AppType.body(context)),
                        ],
                      ),
                    ),
                    if (amount.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        amount,
                        style: AppType.price(context).copyWith(fontSize: 14),
                      ),
                    ],
                    if (onTap != null)
                      Icon(
                        AppIcons.chevron_right_rounded,
                        size: 20,
                        color: context.colors.textPrimary,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.colors.fillSubtle,
                    borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
                  ),
                  child: BookingRouteSummary(
                    pickup: _orFallback(booking.pickupLocation, l10n.pickup),
                    drop: _orFallback(booking.dropoffLocation, l10n.drop),
                    extraStops: extraStops,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    BookingStatusChip(
                      label: statusLabel,
                      color: statusColor,
                      status: booking.status,
                    ),
                    if (booking.isExpress) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        AppIcons.bolt_rounded,
                        color: AppColors.brand,
                        size: 16,
                      ),
                    ],
                    const Spacer(),
                    if (onBookAgain != null)
                      SizedBox(
                        width: 150,
                        height: 44,
                        child: FilledButton(
                          onPressed: onBookAgain,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.brand,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpace.buttonRadius,
                              ),
                            ),
                            textStyle: AppType.label(context),
                          ),
                          child: const Text(
                            'Book again',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pickup ↑ / drop ↓ rows joined by a dotted line.
class BookingRouteSummary extends StatelessWidget {
  const BookingRouteSummary({
    super.key,
    required this.pickup,
    required this.drop,
    this.extraStops = 0,
  });

  final String pickup;
  final String drop;
  final int extraStops;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RoutePoint(
          icon: AppIcons.arrow_upward_rounded,
          color: const Color(0xFF22B573),
          text: pickup,
        ),
        Padding(
          padding: const EdgeInsets.only(left: 8.25),
          child: Row(
            children: [
              SizedBox(
                width: 1.5,
                height: extraStops > 0 ? 24 : 14,
                child: CustomPaint(painter: _DottedLinePainter(context)),
              ),
              if (extraStops > 0) ...[
                const SizedBox(width: 18),
                Text(
                  extraStops == 1 ? '+1 stop' : '+$extraStops stops',
                  style: AppType.caption(
                    context,
                  ).copyWith(color: context.colors.textTertiary),
                ),
              ],
            ],
          ),
        ),
        _RoutePoint(
          icon: AppIcons.arrow_downward_rounded,
          color: const Color(0xFFEF4058),
          text: drop,
        ),
      ],
    );
  }
}

class _RoutePoint extends StatelessWidget {
  const _RoutePoint({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 12, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.body(
              context,
            ).copyWith(color: context.colors.textPrimary),
          ),
        ),
      ],
    );
  }
}

class _DottedLinePainter extends CustomPainter {
  _DottedLinePainter(BuildContext context)
    : color = context.colors.textTertiary;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..strokeWidth = size.width
      ..strokeCap = StrokeCap.round;
    var y = 3.0;
    while (y < size.height - 2) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, y + 1.5),
        paint,
      );
      y += 4.5;
    }
  }

  @override
  bool shouldRepaint(covariant _DottedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

class BookingStatusChip extends StatelessWidget {
  const BookingStatusChip({
    super.key,
    required this.label,
    required this.color,
    required this.status,
  });

  final String label;
  final Color color;
  final String status;

  @override
  Widget build(BuildContext context) {
    final icon = switch (status.toLowerCase()) {
      'cancelled' => AppIcons.cancel_rounded,
      'completed' || 'delivered' => AppIcons.check_circle_rounded,
      _ => AppIcons.schedule_rounded,
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 8, 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label.toUpperCase(),
            style: AppType.caption(context).copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// "₹18500" -> "₹18,500" (Indian grouping); anything else is returned as is.
String groupRupees(String value) {
  final match = RegExp(r'^₹\s?(\d+)(\.\d+)?$').firstMatch(value);
  if (match == null) return value;
  final digits = match.group(1)!;
  final decimals = match.group(2) ?? '';
  if (digits.length <= 3) return '₹$digits$decimals';
  final head = digits.substring(0, digits.length - 3);
  final tail = digits.substring(digits.length - 3);
  final buffer = StringBuffer();
  for (var i = 0; i < head.length; i++) {
    if (i > 0 && (head.length - i) % 2 == 0) buffer.write(',');
    buffer.write(head[i]);
  }
  return '₹$buffer,$tail$decimals';
}

String _orFallback(String value, String fallback) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? fallback : trimmed;
}

/// "Today, 02:36 PM", "Yesterday, 09:10 AM" or "3 Dec 2026, 06:00 PM".
String formatBookingTime(DateTime? value, {DateTime? now}) {
  if (value == null) return '';
  final local = value.toLocal();
  final today = now ?? DateTime.now();
  final day = DateTime(local.year, local.month, local.day);
  final todayDay = DateTime(today.year, today.month, today.day);
  final diff = todayDay.difference(day).inDays;
  final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final time =
      '${hour12.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')} '
      '${local.hour >= 12 ? 'PM' : 'AM'}';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
  ];
  final dayLabel = switch (diff) {
    0 => 'Today',
    1 => 'Yesterday',
    _ =>
      '${local.day} ${months[local.month - 1]}'
          '${local.year == today.year ? '' : ' ${local.year}'}',
  };
  return '$dayLabel, $time';
}

/// Statuses after which a booking cannot change any more.
bool isFinishedBooking(String status) {
  switch (status.trim().toLowerCase()) {
    case 'completed':
    case 'delivered':
    case 'cancelled':
    case 'canceled':
    case 'rejected':
    case 'expired':
      return true;
    default:
      return false;
  }
}

Color bookingStatusColor(
  String status, {
  Color info = const Color(0xFF1F88C9),
}) {
  switch (status.toLowerCase()) {
    case 'completed':
    case 'delivered':
      return AppColors.brand;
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

/// Best available truck name for a booking, from the fields the API uses.
String bookingTruckLabel(ClientBooking booking, AppLocalizations l10n) {
  final raw = booking.raw;
  const nestedKeys = [
    'label',
    'name',
    'type',
    'truck_type',
    'truckType',
    'vehicle_type',
    'vehicleType',
    'category',
  ];
  final candidates = [
    booking.vehicleType,
    _readRawString(raw, const [
      'truckType',
      'truck_type',
      'vehicleType',
      'vehicle_type',
      'required_vehicle_type',
      'assigned_vehicle_type',
    ]),
    _readRawString(_asMap(raw['truck']), nestedKeys),
    _readRawString(_asMap(raw['vehicle']), nestedKeys),
    _readRawString(_asMap(raw['assigned_truck']), nestedKeys),
    _readRawString(_asMap(raw['assigned_vehicle']), nestedKeys),
    booking.material,
    booking.packageName,
    booking.displayTitle,
  ];
  for (final value in candidates) {
    final text = value.trim();
    final lower = text.toLowerCase();
    if (text.isNotEmpty &&
        lower != 'booking' &&
        lower != 'truck' &&
        !text.startsWith('{')) {
      // Raw categories ("tata_ace", "14ft") get the same name as on home.
      return labelForTruckCategory(text, text, l10n);
    }
  }
  return l10n.clientDeliveryTruckFallback;
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  return const <String, dynamic>{};
}

String _readRawString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null || value is Map || value is List) continue;
    final text = value.toString().trim();
    if (text.isNotEmpty && text.toLowerCase() != 'null') return text;
  }
  return '';
}
