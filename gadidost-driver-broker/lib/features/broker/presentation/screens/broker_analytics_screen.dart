import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_settlements_screen.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class BrokerAnalyticsScreen extends ConsumerWidget {
  const BrokerAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final analyticsAsync = ref.watch(_analyticsProvider);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(_analyticsProvider);
          await ref.read(_analyticsProvider.future);
        },
        child: analyticsAsync.when(
          loading: () => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _AnalyticsHeader(),
              SizedBox(height: 180),
              Center(child: CircularProgressIndicator()),
            ],
          ),
          error: (error, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _AnalyticsHeader(),
              const SizedBox(height: 24),
              _EmptyState(
                icon: AppIcons.bar_chart_rounded,
                title: l10n.brokerAnalyticsCouldNotLoadAnalytics,
                subtitle: userFacingError(error),
              ),
            ],
          ),
          data: (analytics) {
            final tripHistory = analytics.tripHistory;
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                _AnalyticsHeader(onBack: () => context.pop()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _MetricCard(
                              label: l10n.brokerAnalyticsThisMonth,
                              value:
                                  '₹${analytics.thisMonth.toStringAsFixed(0)}',
                              accent: AppColors.accentBlue,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _MetricCard(
                              label: l10n.brokerAnalyticsLastMonth,
                              value:
                                  '₹${analytics.lastMonth.toStringAsFixed(0)}',
                              accent: AppColors.brand,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.brokerAnalyticsTripHistory,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 20,
                                    color: AppColors.textPrimary,
                                  ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x0D10245B),
                                  blurRadius: 12,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  AppIcons.filter_list_rounded,
                                  color: AppColors.brand,
                                  size: 18,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  AppLocalizations.of(context)!.brokerAnalyticsFilter,
                                  style: TextStyle(
                                    color: AppColors.brand,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (tripHistory.isEmpty)
                        _EmptyState(
                          icon: AppIcons.timeline_rounded,
                          title: AppLocalizations.of(context)!.brokerAnalyticsNoTripHistoryYet,
                          subtitle:
                              AppLocalizations.of(context)!.brokerAnalyticsCompletedSettlementsWillAppearHereOnceTrips,
                        )
                      else
                        ...tripHistory.asMap().entries.expand(
                          (entry) => [
                            _SettlementMiniCard(settlement: entry.value),
                            if (entry.key != tripHistory.length - 1)
                              const SizedBox(height: 10),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AnalyticsHeader extends StatelessWidget {
  const _AnalyticsHeader({this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 18,
        20,
        26,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.brand, AppColors.brandBright],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
            icon: const Icon(
              AppIcons.arrow_back_rounded,
              color: Colors.white,
              size: 24,
            ),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.brokerAnalyticsAnalytics,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  l10n.brokerAnalyticsTrackYourEarningsAndTripHistory,
                  style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 13),
                ),
              ],
            ),
          ),
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: Color(0x26FFFFFF),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              AppIcons.calendar_month_outlined,
              color: Colors.white,
              size: 24,
            ),
          ),
        ],
      ),
    );
  }
}

final _analyticsProvider = FutureProvider.autoDispose<BrokerAnalytics>((
  ref,
) async {
  final session = ref.watch(authSessionProvider).valueOrNull;
  if (session == null) {
    throw StateError('No active session');
  }

  final response = await ref
      .read(apiClientProvider)
      .getBrokerAnalytics(accessToken: session.tokens.accessToken);
  return BrokerAnalytics.fromJson(response);
});

class BrokerAnalytics {
  const BrokerAnalytics({
    required this.thisMonth,
    required this.lastMonth,
    required this.tripHistory,
  });

  factory BrokerAnalytics.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final history =
        data['tripHistory'] ?? data['trip_history'] ?? const <dynamic>[];
    return BrokerAnalytics(
      thisMonth: _readDouble(data['thisMonth'] ?? data['this_month']),
      lastMonth: _readDouble(data['lastMonth'] ?? data['last_month']),
      tripHistory: history is List
          ? history
                .whereType<Map<String, dynamic>>()
                .map(BrokerSettlement.fromJson)
                .toList()
          : const <BrokerSettlement>[],
    );
  }

  final double thisMonth;
  final double lastMonth;
  final List<BrokerSettlement> tripHistory;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      height: 174,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.12)),
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  AppIcons.trending_up_rounded,
                  color: accent,
                  size: 27,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: accent,
                  fontSize: 24,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                l10n.brokerAnalyticsTotalEarnings,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            ],
          ),
          Positioned(
            top: 18,
            right: 0,
            child: Icon(
              AppIcons.chevron_right_rounded,
              color: accent,
              size: 28,
            ),
          ),
          Positioned(
            left: -16,
            right: -16,
            bottom: -14,
            child: SizedBox(
              height: 34,
              child: CustomPaint(painter: _WaveLinePainter(color: accent)),
            ),
          ),
        ],
      ),
    );
  }
}

class _WaveLinePainter extends CustomPainter {
  const _WaveLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..moveTo(0, size.height * 0.62);
    for (var x = 0.0; x <= size.width; x += 1) {
      final y =
          size.height * 0.62 +
          (size.height * 0.18) * math.sin(x / size.width * math.pi * 2 * 3);
      path.lineTo(x, y);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _WaveLinePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _SettlementMiniCard extends StatelessWidget {
  const _SettlementMiniCard({required this.settlement});

  final BrokerSettlement settlement;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
        boxShadow: [
          BoxShadow(
            color: AppColors.brand.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            settlement.bookingNumber,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            settlement.route,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.brokerAnalyticsNetEarnings(settlement.netEarnings.toStringAsFixed(0)),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.brand,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

double _readDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.textSecondary, size: 34),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}