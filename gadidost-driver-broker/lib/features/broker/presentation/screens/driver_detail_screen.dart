import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/booking/widgets/tracking_route_map_view.dart';
import 'package:gadidost_core/features/fleet/broker_flow_widgets.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class DriverDetailScreen extends ConsumerStatefulWidget {
  const DriverDetailScreen({super.key, required this.driver});

  final BrokerDriver driver;

  @override
  ConsumerState<DriverDetailScreen> createState() => _DriverDetailScreenState();
}

class _DriverDetailScreenState extends ConsumerState<DriverDetailScreen> {
  bool _isLiveView = true;
  bool _openingChat = false;
  bool _resettingSession = false;

  Future<void> _openDirectChat() async {    if (_openingChat) return;
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    setState(() => _openingChat = true);
    try {
      final response = await ref
          .read(apiClientProvider)
          .getDirectDriverChatThread(
            accessToken: session.tokens.accessToken,
            driverId: widget.driver.id,
          );
      final data = response['data'];
      final thread = data is Map<String, dynamic>
          ? (data['thread'] is Map
                ? (data['thread'] as Map).cast<String, dynamic>()
                : data)
          : response['thread'] is Map
          ? (response['thread'] as Map).cast<String, dynamic>()
          : const <String, dynamic>{};
      final threadId = thread['id']?.toString().trim().isNotEmpty == true
          ? thread['id'].toString().trim()
          : thread['threadId']?.toString().trim() ?? '';
      if (!mounted) return;
      if (threadId.isEmpty) throw StateError('Chat thread unavailable.');
      context.push('/broker/chats/direct/$threadId');
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  /// Ends the driver's active sessions so a driver stuck unable to log in
  /// (app killed without logout) can sign in again. Web parity:
  /// `broker/Drivers.jsx` `handleResetSession`.
  Future<void> _resetSession() async {
    if (_resettingSession) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset login session?'),
        content: Text(
          '${widget.driver.name} will be signed out everywhere and can log in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerIcon,
            ),
            child: const Text('Reset session'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    setState(() => _resettingSession = true);
    try {
      await ref
          .read(apiClientProvider)
          .forceLogoutDriver(
            accessToken: session.tokens.accessToken,
            id: widget.driver.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.driver.name}\u2019s session has been reset — they can log in again now.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } finally {
      if (mounted) setState(() => _resettingSession = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: _isLiveView
            ? _DriverLiveView(
                key: const ValueKey('live'),
                driver: widget.driver,
                onBack: () => context.go('/broker/tracking'),
              )
            : SafeArea(
                key: const ValueKey('detail'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    children: [
                      _DriverSummaryCard(
                        driver: widget.driver,
                        openingChat: _openingChat,
                        onChatTap: _openDirectChat,
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(28),
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: _BrokerTrackingMapBackdrop(),
                              ),
                              Positioned.fill(
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.white.withValues(alpha: 0.18),
                                        Colors.white.withValues(alpha: 0.46),
                                        Colors.white.withValues(alpha: 0.84),
                                      ],
                                      stops: [0.0, 0.42, 1.0],
                                    ),
                                  ),
                                ),
                              ),
                              SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  18,
                                  18,
                                  86,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _InfoBlock(
                                      title: l10n.driverDetailVehicle,
                                      value: widget.driver.assignedVehicle,
                                    ),
                                    const SizedBox(height: 12),
                                    _InfoBlock(
                                      title: AppLocalizations.of(context)!.driverDetailLocation,
                                      value: widget.driver.currentLocation,
                                    ),
                                    const SizedBox(height: 12),
                                    _InfoBlock(
                                      title: AppLocalizations.of(context)!.driverDetailLicense,
                                      value: widget.driver.licenseNo,
                                    ),
                                    const SizedBox(height: 12),
                                    _InfoBlock(
                                      title: AppLocalizations.of(context)!.driverDetailOnTripSince,
                                      value: widget.driver.onTripSince.isEmpty
                                          ? l10n.driverDetailNotOnTrip
                                          : widget.driver.onTripSince,
                                    ),
                                    const SizedBox(height: 12),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        onPressed: _resettingSession
                                            ? null
                                            : _resetSession,
                                        icon: _resettingSession
                                            ? const SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(
                                                AppIcons
                                                    .lock_outline_rounded,
                                                size: 18,
                                              ),
                                        label: Text(
                                          _resettingSession
                                              ? 'Resetting…'
                                              : 'Reset login session',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              AppColors.dangerIcon,
                                          side: const BorderSide(
                                            color: AppColors.dangerIcon,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 18,
                                right: 18,
                                bottom: 14,
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: FilledButton(
                                    onPressed: () =>
                                        setState(() => _isLiveView = true),
                                    style: FilledButton.styleFrom(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      backgroundColor: AppColors.accentBlue,
                                    ),
                                    child: Text(
                                      AppLocalizations.of(context)!.driverDetailLiveTracking,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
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

class _DriverLiveView extends ConsumerStatefulWidget {
  const _DriverLiveView({
    super.key,
    required this.driver,
    required this.onBack,
  });

  final BrokerDriver driver;
  final VoidCallback onBack;

  @override
  ConsumerState<_DriverLiveView> createState() => _DriverLiveViewState();
}

class _DriverLiveViewState extends ConsumerState<_DriverLiveView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _resettingSession = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Ends the driver's active sessions so a driver stuck unable to log in
  /// (app killed without logout) can sign in again. Web parity:
  /// `broker/Drivers.jsx` `handleResetSession`.
  Future<void> _resetSession() async {
    if (_resettingSession) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset login session?'),
        content: Text(
          '${widget.driver.name} will be signed out everywhere and can log in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerIcon,
            ),
            child: const Text('Reset session'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    setState(() => _resettingSession = true);
    try {
      await ref
          .read(apiClientProvider)
          .forceLogoutDriver(
            accessToken: session.tokens.accessToken,
            id: widget.driver.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.driver.name}\u2019s session has been reset — they can log in again now.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } finally {
      if (mounted) setState(() => _resettingSession = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                InkWell(
                  onTap: widget.onBack,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(AppIcons.arrow_back_rounded, size: 20),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.driverDetailLiveTracking2,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 42),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: DriverLocationOverviewCard(
                driver: widget.driver,
                title: l10n.driverDetailLiveDriverPosition,
                subtitle: widget.driver.currentLocation.isEmpty
                    ? l10n.driverDetailAwaitingLiveLocation
                    : widget.driver.currentLocation,
                height: null,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _resettingSession ? null : _resetSession,
                icon: _resettingSession
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(
                        AppIcons.lock_outline_rounded,
                        size: 18,
                      ),
                label: Text(
                  _resettingSession ? 'Resetting…' : 'Reset login session',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerIcon,
                  side: const BorderSide(color: AppColors.dangerIcon),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DriverSummaryCard extends StatelessWidget {
  const _DriverSummaryCard({
    required this.driver,
    required this.openingChat,
    required this.onChatTap,
  });

  final BrokerDriver driver;
  final bool openingChat;
  final VoidCallback onChatTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: driverAvatarColor(driver.status),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              _driverInitials(driver.name),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: driverAvatarTextColor(driver.status),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  driver.name,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  driver.assignedVehicle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                StatusPill(
                  label: driverStatusLabel(driver.status, l10n),
                  backgroundColor: driverStatusBackground(driver.status),
                  textColor: driverStatusColor(driver.status),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          IconButton.filledTonal(
            onPressed: openingChat ? null : onChatTap,
            icon: openingChat
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(AppIcons.chat_bubble_outline_rounded),
            tooltip: l10n.driverDetailChatWithDriver,
          ),
        ],
      ),
    );
  }
}

String _driverInitials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return '${parts.first.substring(0, 1)}${parts[1].substring(0, 1)}'
      .toUpperCase();
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrokerTrackingMapBackdrop extends StatelessWidget {
  _BrokerTrackingMapBackdrop();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return CustomPaint(
      painter: _BrokerMapPainter(),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.brandFill,
              AppColors.fillSubtle,
              AppColors.brandFill.withValues(alpha: 0.65),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrokerMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = AppColors.line.withValues(alpha: 0.55)
      ..strokeWidth = 1;

    const gridStep = 42.0;
    for (double x = 0; x <= size.width; x += gridStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += gridStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final routePaint = Paint()
      ..color = AppColors.accentBlue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;

    final route = Path()
      ..moveTo(size.width * 0.16, size.height * 0.76)
      ..quadraticBezierTo(
        size.width * 0.32,
        size.height * 0.58,
        size.width * 0.48,
        size.height * 0.62,
      )
      ..quadraticBezierTo(
        size.width * 0.66,
        size.height * 0.67,
        size.width * 0.83,
        size.height * 0.40,
      );
    canvas.drawPath(route, routePaint);

    final start = Paint()..color = AppColors.brand;
    final end = Paint()..color = AppColors.dangerIcon;
    canvas.drawCircle(Offset(size.width * 0.16, size.height * 0.76), 10, start);
    canvas.drawCircle(Offset(size.width * 0.83, size.height * 0.40), 10, end);

    final accentPaint = Paint()
      ..color = AppColors.accentBlue.withValues(alpha: 0.08);
    canvas.drawCircle(
      Offset(size.width * 0.72, size.height * 0.28),
      58,
      accentPaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.33, size.height * 0.22),
      42,
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}