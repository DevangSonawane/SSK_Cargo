import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';

import 'package:gadidost_core/features/auth/data/auth_models.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/providers/locale_provider.dart';
import 'package:gadidost_core/providers/theme_provider.dart';
import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_core/features/booking/controllers/client_bookings_controller.dart';

class ClientProfileScreen extends ConsumerStatefulWidget {
  const ClientProfileScreen({super.key});

  @override
  ConsumerState<ClientProfileScreen> createState() =>
      _ClientProfileScreenState();
}

class _ClientProfileScreenState extends ConsumerState<ClientProfileScreen> {
  bool _postpaid = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshProfile();
      _loadBillingType();
    });
  }

  Future<void> _loadBillingType() async {
    final token = ref.read(authSessionProvider).valueOrNull?.tokens.accessToken;
    if (token == null || token.isEmpty) return;
    try {
      final response = await ref
          .read(apiClientProvider)
          .getBillsAccount(accessToken: token);
      final data = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      if (mounted) {
        setState(() => _postpaid = data['billing_type'] == 'postpaid');
      }
    } catch (_) {
      // Prepaid is the safe UX fallback; booking creation remains server-gated.
    }
  }

  Future<void> _refreshProfile() async {
    try {
      await ref.read(authSessionProvider.notifier).refreshProfile();
      ref.invalidate(
        clientBookingsProvider((status: null, page: 1, limit: 100)),
      );
    } catch (_) {
      // Cached session data is enough for this screen to remain useful.
    }
  }

  Future<void> _signOut() async {
    await ref.read(authSessionProvider.notifier).logout();
    if (mounted) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final session = ref.watch(authSessionProvider).valueOrNull;
    final user = session?.user;
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: colors.canvas,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.brand,
          onRefresh: _refreshProfile,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              AppSpace.page,
              AppSpace.page,
              120,
            ),
            children: [
              _ProfileHeroCard(
                user: user,
                onEdit: () => context.push('/manage-account'),
              ),
              const SizedBox(height: 16),
              _ProfileSection(
                children: [
                  _ProfileMenuTile(
                    icon: AppIcons.verified_user_outlined,
                    title: 'Account verification',
                    onTap: () => context.push('/client/verification'),
                  ),
                  _ProfileMenuTile(
                    icon: AppIcons.location_on_outlined,
                    title: l10n.savedAddresses,
                    onTap: () => context.push('/client/saved-addresses'),
                  ),
                  _ProfileMenuTile(
                    icon: AppIcons.receipt_long_outlined,
                    title: 'My Bills',
                    subtitle: _postpaid ? 'Postpaid account statements' : null,
                    onTap: () => context.push('/client/bills'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _ProfileSection(
                children: [
                  _ProfileMenuTile(
                    icon: AppIcons.calendar_month_outlined,
                    title: l10n.monthlyVehicleHiring,
                    subtitle: l10n.monthlyVehicleHiringSubtitle,
                    onTap: () => context.push('/client/monthly-hiring'),
                  ),
                  _ProfileMenuTile(
                    icon: AppIcons.notifications_active_outlined,
                    title: l10n.notifications,
                    onTap: () => context.push('/client/notifications'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _ProfileSection(
                children: [_AppearanceTile(), _LanguageTile()],
              ),
              const SizedBox(height: 16),
              _ProfileSection(
                children: [
                  _ProfileMenuTile(
                    icon: AppIcons.headset_mic_outlined,
                    title: l10n.helpSupport,
                    onTap: () => context.push('/client/help-support'),
                  ),
                  _ProfileMenuTile(
                    icon: AppIcons.key_rounded,
                    title: l10n.changePasswordTitleCase,
                    onTap: () => context.push('/change-password'),
                  ),
                  _ProfileMenuTile(
                    icon: AppIcons.description_outlined,
                    title: l10n.termsPrivacy,
                    onTap: () => context.push('/client/legal'),
                  ),
                  _ProfileMenuTile(
                    icon: AppIcons.logout_rounded,
                    title: l10n.signOut,
                    onTap: _signOut,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  l10n.sskVersion,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colors.textTertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Porter-style account header: initials avatar, name, contact line and a
/// "View" link to the full profile. No stats — those live in Activity.
class _ProfileHeroCard extends StatelessWidget {
  const _ProfileHeroCard({required this.user, required this.onEdit});

  final SskUser? user;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final name = user?.displayName ?? l10n.client;
    final phone = _fallback(user?.phone, '');
    final email = _fallback(user?.email, '');
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        child: Ink(
          decoration: _surfaceDecoration(context.colors),
          padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF34B97A), Color(0xFF1E8A57)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.brand.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  initials.isEmpty ? '?' : initials,
                  style: AppType.screenTitle(
                    context,
                  ).copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.screenTitle(context),
                    ),
                    if (phone.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body(context).copyWith(fontSize: 14),
                      ),
                    ],
                    if (email.isNotEmpty)
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body(context).copyWith(fontSize: 14),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'View',
                style: AppType.title(context).copyWith(color: AppColors.brand),
              ),
              const Icon(
                AppIcons.chevron_right_rounded,
                size: 20,
                color: AppColors.brand,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: _surfaceDecoration(context.colors),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i != children.length - 1)
                  Divider(height: 1, indent: 68, color: context.colors.line),
              ],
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
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpace.cardRadius),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            _ProfileIconTile(icon: icon),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppType.title(context)),
                  if (subtitle != null)
                    Text(subtitle!, style: AppType.body(context)),
                ],
              ),
            ),
            Icon(
              AppIcons.chevron_right_rounded,
              size: 20,
              color: context.colors.textPrimary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Porter's 40px grey rounded square behind an account-row icon.
class _ProfileIconTile extends StatelessWidget {
  const _ProfileIconTile({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: context.colors.fillSubtle,
        borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
      ),
      child: Icon(icon, size: 20, color: context.colors.textPrimary),
    );
  }
}

class _AppearanceTile extends ConsumerWidget {
  const _AppearanceTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          _ProfileIconTile(
            icon: isDark
                ? AppIcons.dark_mode_rounded
                : AppIcons.light_mode_rounded,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(l10n.appearance, style: AppType.title(context))],
            ),
          ),
          _LiquidGlassAppearanceSwitch(
            value: isDark,
            onChanged: (value) {
              ref.read(themeModeProvider.notifier).state = value
                  ? ThemeMode.dark
                  : ThemeMode.light;
            },
          ),
        ],
      ),
    );
  }
}

class _LanguageTile extends ConsumerWidget {
  const _LanguageTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final locale = ref.watch(localeProvider);
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          const _ProfileIconTile(icon: AppIcons.language_rounded),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(l10n.language, style: AppType.title(context))],
            ),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: locale.languageCode,
              borderRadius: BorderRadius.circular(AppSpace.cardRadius),
              dropdownColor: colors.surface,
              icon: Icon(
                AppIcons.keyboard_arrow_down_rounded,
                color: colors.textSecondary,
                size: 20,
              ),
              style: AppType.body(
                context,
              ).copyWith(fontSize: 15, color: colors.textPrimary),
              items: [
                DropdownMenuItem(value: 'en', child: Text(l10n.english)),
                DropdownMenuItem(value: 'hi', child: Text(l10n.hindi)),
              ],
              onChanged: (value) {
                if (value == null) return;
                ref.read(localeProvider.notifier).setLanguageCode(value);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LiquidGlassAppearanceSwitch extends StatelessWidget {
  const _LiquidGlassAppearanceSwitch({
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: AppLocalizations.of(context)!.liquidGlassAppearance,
      toggled: value,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: 64,
          height: 36,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: value
                  ? const [Color(0xFF111827), Color(0xFF2F4858)]
                  : const [Color(0xFFFFFFFF), Color(0xFFE9F8F0)],
            ),
            border: Border.all(
              color: value
                  ? Colors.white.withValues(alpha: 0.18)
                  : colors.line.withValues(alpha: 0.9),
            ),
            boxShadow: [
              BoxShadow(
                color: (value ? Colors.black : const Color(0xFF2FA56E))
                    .withValues(alpha: value ? 0.18 : 0.14),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Icon(
                  AppIcons.light_mode_rounded,
                  size: 14,
                  color: value
                      ? Colors.white.withValues(alpha: 0.38)
                      : const Color(0xFF2FA56E),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Icon(
                  AppIcons.dark_mode_rounded,
                  size: 14,
                  color: value
                      ? Colors.white.withValues(alpha: 0.9)
                      : colors.textTertiary.withValues(alpha: 0.42),
                ),
              ),
              AnimatedAlign(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: value ? const Color(0xFF172033) : Colors.white,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: value ? 0.22 : 0.9),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    value
                        ? AppIcons.dark_mode_rounded
                        : AppIcons.light_mode_rounded,
                    size: 15,
                    color: value ? Colors.white : const Color(0xFF2FA56E),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

BoxDecoration _surfaceDecoration(AppColorScheme colors) {
  // Porter cards: 12 radius, soft shadow, no border.
  return BoxDecoration(
    color: colors.surface,
    borderRadius: BorderRadius.circular(AppSpace.cardRadius),
    boxShadow: AppSpace.cardShadow,
  );
}

String _fallback(String? value, String fallback) {
  final text = value?.trim() ?? '';
  return text.isEmpty ? fallback : text;
}
