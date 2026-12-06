import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/app/app_variant.dart';
import 'package:gadidost_core/providers/app_providers.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';

/// The original asset-based access-control presentation, connected to the
/// current safe role-specific login routes.
class RoleLoginScreen extends ConsumerWidget {
  const RoleLoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final variant = ref.watch(appVariantProvider);
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: Stack(
        children: [
          const _BackgroundDecor(),
          SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Whole picture at its own shape (1529x1028), no cropping.
                final topInset = MediaQuery.paddingOf(context).top;
                final bannerHeight =
                    topInset + constraints.maxWidth.clamp(0.0, 460.0) / 1.487;
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: bannerHeight,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Column(
                                  children: [
                                    // Sky colours sampled from the image's
                                    // top row, so the status bar strip
                                    // continues the picture.
                                    Container(
                                      height: topInset,
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Color(0xFFE1F0FC),
                                            Color(0xFFC6E1FB),
                                            Color(0xFF7BB3E6),
                                            Color(0xFF4E9CDB),
                                            Color(0xFF3D87CB),
                                          ],
                                          stops: [0, 0.2, 0.5, 0.78, 1],
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Image.asset(
                                        'packages/gadidost_core/assets/Delivering Trust Across Miles.png',
                                        fit: BoxFit.cover,
                                        alignment: Alignment.topCenter,
                                      ),
                                    ),
                                  ],
                                ),
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    height: 132,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          context.colors.canvas.withValues(
                                            alpha: 0.14,
                                          ),
                                          context.colors.canvas,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpace.page,
                              0,
                              AppSpace.page,
                              24,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Welcome',
                                  style: AppType.display(
                                    context,
                                  ).copyWith(fontSize: 24, height: 1.3),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Choose how you want to continue',
                                  style: AppType.body(
                                    context,
                                  ).copyWith(fontSize: 14),
                                ),
                                const SizedBox(height: 20),
                                _RoleChoices(
                                  cards: [
                                    if (variant.allows(AppRole.client))
                                      _AccessChoiceCard(
                                        title: 'Client',
                                        description:
                                            'Book trucks and track shipments',
                                        imagePath:
                                            'packages/gadidost_core/assets/client/Smart Logistics Booking at Gadidost.png',
                                        onTap: () => _continueAs(
                                          context,
                                          ref,
                                          AppRole.client,
                                        ),
                                      ),
                                    if (variant.allows(AppRole.broker))
                                      _AccessChoiceCard(
                                        title: 'Broker',
                                        description:
                                            'Connect with transporters, grow your business',
                                        imagePath:
                                            'packages/gadidost_core/assets/selectionscreen/broker.png',
                                        onTap: () => _continueAs(
                                          context,
                                          ref,
                                          AppRole.broker,
                                        ),
                                      ),
                                    if (variant.allows(AppRole.driver))
                                      _AccessChoiceCard(
                                        title: 'Lorry Owner',
                                        description:
                                            'View assigned trips and delivery tasks',
                                        imagePath:
                                            'packages/gadidost_core/assets/driverloginscreen.png',
                                        onTap: () => _continueAs(
                                          context,
                                          ref,
                                          AppRole.driver,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _continueAs(BuildContext context, WidgetRef ref, AppRole role) {
    ref.read(selectedRoleProvider.notifier).state = role;
    context.go(switch (role) {
      AppRole.client => '/login',
      AppRole.broker => '/broker/login',
      AppRole.driver => '/driver/login',
      AppRole.admin => '/login',
    });
  }
}

/// Two choices sit side by side as tiles; one or three stack full width.
class _RoleChoices extends StatelessWidget {
  const _RoleChoices({required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    if (cards.length == 2) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          cards[i],
        ],
      ],
    );
  }
}

class _AccessChoiceCard extends StatelessWidget {
  const _AccessChoiceCard({
    required this.title,
    required this.description,
    required this.imagePath,
    required this.onTap,
  });

  final String title;
  final String description;
  final String imagePath;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(20));
    // White tile: photo inset at the top, then title, a short line and a
    // green "Continue" call to action.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: context.colors.surface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(14)),
                  child: AspectRatio(
                    aspectRatio: 1.15,
                    child: Image.asset(imagePath, fit: BoxFit.cover),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppType.title(
                            context,
                          ).copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.body(context).copyWith(height: 1.4),
                        ),
                        const SizedBox(height: 12),
                        // Keeps "Continue" level across tiles of one row.
                        const Spacer(),
                        Row(
                          children: [
                            Text(
                              'Continue',
                              style: AppType.label(
                                context,
                              ).copyWith(color: AppColors.brand, fontSize: 13),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              AppIcons.arrow_forward_rounded,
                              color: AppColors.brand,
                              size: 16,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BackgroundDecor extends StatelessWidget {
  const _BackgroundDecor();

  @override
  Widget build(BuildContext context) => Positioned(
    top: -90,
    right: -60,
    child: IgnorePointer(
      child: Container(
        width: 220,
        height: 220,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              AppColors.brand.withValues(alpha: 0.08),
              Colors.transparent,
            ],
          ),
        ),
      ),
    ),
  );
}
