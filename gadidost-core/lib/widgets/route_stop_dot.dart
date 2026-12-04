import 'package:flutter/material.dart';

import 'package:gadidost_core/theme/app_icons.dart';

/// The one route marker used across the client app: a green circle with an
/// up arrow for pickup (loading), a red circle with a down arrow for drop
/// (unloading).
class RouteStopDot extends StatelessWidget {
  const RouteStopDot({super.key, required this.pickup, this.size = 20});

  static const Color pickupColor = Color(0xFF16A34A);
  static const Color dropColor = Color(0xFFEF4444);

  final bool pickup;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: pickup ? pickupColor : dropColor,
        shape: BoxShape.circle,
      ),
      child: Icon(
        pickup
            ? AppIcons.arrow_upward_rounded
            : AppIcons.arrow_downward_rounded,
        size: size * 0.65,
        color: Colors.white,
      ),
    );
  }
}
