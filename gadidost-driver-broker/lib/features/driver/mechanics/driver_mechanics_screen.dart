import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/widgets/app_page_header.dart';
import 'package:gadidost_driver_broker/features/driver/mechanics/mechanic_models.dart';
import 'package:gadidost_driver_broker/features/driver/mechanics/mechanic_search_panel.dart';

/// `/driver/mechanics` — find a repair workshop near the driver's live GPS
/// fix. Opened from the Profile menu, the Home quick action, the trip map
/// icon and the breakdown flow (`?category=roadside_assistance`).
class DriverMechanicsScreen extends StatelessWidget {
  const DriverMechanicsScreen({super.key, this.initialCategory});

  final String? initialCategory;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: AppPageHeader(
                title: 'Nearby Mechanics',
                subtitle: 'Repair workshops around your current location',
                onBack: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/driver/home');
                  }
                },
              ),
            ),
            Expanded(
              child: MechanicSearchPanel(
                initialCategory: initialCategory == null
                    ? MechanicCategory.truckRepair
                    : MechanicCategory.fromValue(initialCategory),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
