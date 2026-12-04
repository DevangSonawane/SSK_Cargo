import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';

import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';

class GpsProfileScreen extends ConsumerWidget {
  const GpsProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final session = ref.watch(authSessionProvider).valueOrNull;
    final userName = session?.user.displayName ?? 'Gadidost';
    final userEmail = session?.user.email ?? 'sskcargoservices@gmail.com';
    final initial = userName.trim().isNotEmpty
        ? userName.trim()[0].toUpperCase()
        : 'G';

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FD),
      body: Stack(
        children: [
          const _Backdrop(),
          MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ProfileBanner(width: width),
                  Transform.translate(
                    offset: const Offset(0, -10),
                    child: _ProfileContentCard(
                      initial: initial,
                      userName: userName,
                      userEmail: userEmail,
                      onLogout: () async {
                        await ref.read(authSessionProvider.notifier).logout();
                        if (!context.mounted) return;
                        context.go('/login');
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const _GpsBottomNavBar(),
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFDFEFF), Color(0xFFF4F7FC)],
        ),
      ),
    );
  }
}

class _ProfileBanner extends StatelessWidget {
  const _ProfileBanner({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      width: double.infinity,
      height: width < 390 ? 188 : 206,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(0),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/gps_tracking_screen_fotos/sidebar_image.png',
              fit: BoxFit.cover,
              alignment: const Alignment(0.8, 0.38),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    const Color(0xFF081633).withValues(alpha: 0.88),
                    const Color(0xFF081633).withValues(alpha: 0.30),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 12,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.gpsNavProfile,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: width < 390 ? 22 : 24,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: width * 0.6,
                    child: Text(
                      l10n.gpsProfileSubtitle,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontSize: width < 390 ? 12.5 : 13.5,
                        height: 1.45,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileContentCard extends StatelessWidget {
  const _ProfileContentCard({
    required this.initial,
    required this.userName,
    required this.userEmail,
    required this.onLogout,
  });

  final String initial;
  final String userName;
  final String userEmail;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF101828).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          _ProfileSummaryRow(
            initial: initial,
            userName: userName,
            userEmail: userEmail,
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EDF5)),
          _ProfileMenuTile(
            icon: AppIcons.person_outline_rounded,
            title: l10n.gpsAccountDetails,
            subtitle: l10n.gpsAccountDetailsSubtitle,
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EDF5)),
          _ProfileMenuTile(
            icon: AppIcons.notifications_none_rounded,
            title: l10n.gpsNotifications,
            subtitle: l10n.gpsNotificationsSubtitle,
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EDF5)),
          _ProfileMenuTile(
            icon: AppIcons.settings_outlined,
            title: l10n.gpsSettings,
            subtitle: l10n.gpsSettingsSubtitle,
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EDF5)),
          _ProfileMenuTile(
            icon: AppIcons.palette_outlined,
            title: l10n.gpsAppearance,
            subtitle: l10n.gpsAppearanceSubtitle,
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EDF5)),
          _ProfileMenuTile(
            icon: AppIcons.lock_outline_rounded,
            title: l10n.gpsChangePassword,
            subtitle: l10n.gpsChangePasswordSubtitle,
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EDF5)),
          _ProfileMenuTile(
            icon: AppIcons.help_outline_rounded,
            title: l10n.gpsHelpSupport,
            subtitle: l10n.gpsHelpSupportSubtitle,
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EDF5)),
          _ProfileMenuTile(
            icon: AppIcons.info_outline_rounded,
            title: l10n.gpsAbout,
            subtitle: l10n.gpsAboutSubtitle,
          ),
          const SizedBox(height: 4),
          _ProfileMenuTile(
            icon: AppIcons.logout_rounded,
            title: l10n.gpsLogout,
            subtitle: l10n.gpsLogoutSubtitle,
            danger: true,
            onTap: onLogout,
          ),
        ],
      ),
    );
  }
}

class _ProfileSummaryRow extends StatelessWidget {
  const _ProfileSummaryRow({
    required this.initial,
    required this.userName,
    required this.userEmail,
  });

  final String initial;
  final String userName;
  final String userEmail;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: const BoxDecoration(
                color: Color(0xFFEAF1FF),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                initial,
                style: const TextStyle(
                  color: Color(0xFF245BD8),
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF101828).withValues(alpha: 0.08),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  AppIcons.edit_rounded,
                  size: 12,
                  color: Color(0xFF245BD8),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                userName,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF111C36),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                userEmail,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 12.5,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileMenuTile extends StatelessWidget {
  const _ProfileMenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.danger = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final titleColor = danger
        ? const Color(0xFFFF4A4A)
        : const Color(0xFF111C36);
    final iconColor = danger
        ? const Color(0xFFFF4A4A)
        : const Color(0xFF2D6EF2);
    final iconBg = danger ? const Color(0xFFFFEEEE) : const Color(0xFFEAF1FF);

    return InkWell(
      onTap: onTap ?? () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 21),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 11,
                      color: const Color(0xFF70819A),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              AppIcons.chevron_right_rounded,
              color: Color(0xFF8A96AB),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _GpsBottomNavBar extends StatelessWidget {
  const _GpsBottomNavBar();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              height: 58,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF101828).withValues(alpha: 0.07),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _GpsNavItem(
                      icon: AppIcons.home_rounded,
                      label: l10n.gpsNavDashboard,
                      onTap: () => context.go('/gps/dashboard'),
                    ),
                  ),
                  Expanded(
                    child: _GpsNavItem(
                      icon: AppIcons.local_shipping_rounded,
                      label: l10n.gpsNavVehicles,
                      onTap: () => context.go('/gps/vehicles'),
                    ),
                  ),
                  const Expanded(child: SizedBox(width: 58)),
                  Expanded(
                    child: _GpsNavItem(
                      icon: AppIcons.insert_chart_rounded,
                      label: l10n.gpsNavReports,
                      onTap: () => context.go('/gps/reports'),
                    ),
                  ),
                  Expanded(
                    child: _GpsNavItem(
                      icon: AppIcons.person_rounded,
                      label: l10n.gpsNavProfile,
                      selected: true,
                      onTap: () => context.go('/gps/profile'),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: -20,
              child: Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2E68F5), Color(0xFF234CC8)],
                  ),
                ),
                child: const Icon(
                  AppIcons.map_outlined,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GpsNavItem extends StatelessWidget {
  const _GpsNavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? const Color(0xFF2D6EF2) : const Color(0xFF8692A8);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
