import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_settlements_screen.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_driver_broker/features/driver/data/driver_dashboard_models.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/widgets/driver_currency.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class DriverEarningsScreen extends ConsumerStatefulWidget {
  const DriverEarningsScreen({super.key});

  @override
  ConsumerState<DriverEarningsScreen> createState() =>
      _DriverEarningsScreenState();
}

class _DriverEarningsScreenState extends ConsumerState<DriverEarningsScreen> {
  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(driverDashboardProvider);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: dashboardAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => RefreshIndicator(
          onRefresh: () async {
            final _ = await ref.refresh(driverDashboardProvider.future);
          },
          color: AppColors.brand,
          backgroundColor: Colors.white,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            // Bottom clearance for the floating DriverBottomBar.
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.55,
                child: Center(
                  child: Text(
                    userFacingError(error),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.dangerText),
                  ),
                ),
              ),
            ],
          ),
        ),
        data: (dashboard) {
          final history = dashboard.history;
          var total = history.fold<double>(
            0,
            (sum, item) => sum + item.netEarnings,
          );
          // Web parity: Total Earned sums delivered/completed trips. Fall back
          // to the trip feed when settlements haven't posted yet.
          if (total <= 0) {
            total = dashboard.tripFeed
                .where((trip) {
                  final status = trip.status.trim().toLowerCase();
                  return status == 'delivered' || status == 'completed';
                })
                .fold<double>(0, (sum, trip) => sum + trip.amount);
          }
          final deliveredCount = history.isNotEmpty
              ? history.length
              : dashboard.tripFeed
                    .where((trip) {
                      final status = trip.status.trim().toLowerCase();
                      return status == 'delivered' || status == 'completed';
                    })
                    .length;
          final average = deliveredCount == 0 ? 0.0 : total / deliveredCount;
          final now = DateTime.now();
          final lastMonthDate = DateTime(now.year, now.month - 1, 1);
          // Web parity: month cards come from /api/analytics/broker; fall back
          // to bucketing settlements client-side when the keys are absent.
          var thisMonth =
              dashboard.thisMonth ?? _sumForMonth(history, now);
          var lastMonth =
              dashboard.lastMonth ?? _sumForMonth(history, lastMonthDate);
          // Driver tokens often get empty broker analytics — if the cards are
          // still zero but delivered trips exist, bucket the trip feed instead
          // so real earnings aren't hidden.
          if (thisMonth <= 0) {
            final feedSum = _sumTripFeedForMonth(dashboard.tripFeed, now);
            if (feedSum > 0) thisMonth = feedSum;
          }
          if (lastMonth <= 0) {
            final feedSum = _sumTripFeedForMonth(
              dashboard.tripFeed,
              lastMonthDate,
            );
            if (feedSum > 0) lastMonth = feedSum;
          }

          return RefreshIndicator(
            onRefresh: () async {
              final _ = await ref.refresh(driverDashboardProvider.future);
            },
            color: AppColors.brand,
            backgroundColor: Colors.white,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            // Bottom clearance for the floating DriverBottomBar.
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                _HeroBalanceCard(total: total, deliveredCount: deliveredCount),
                const SizedBox(height: 16),
                _EarningsStatsGrid(
                  thisMonth: thisMonth,
                  lastMonth: lastMonth,
                  deliveredCount: deliveredCount,
                ),
                const SizedBox(height: 14),
                _AveragePerDeliveryText(average: average),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => context.push('/driver/all-earnings'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.brandDark,
                    textStyle: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  child: Text(AppLocalizations.of(context)!.driverEarningsViewAll),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HeroBalanceCard extends StatelessWidget {
  const _HeroBalanceCard({required this.total, required this.deliveredCount});

  final double total;
  final int deliveredCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasBalance = total > 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.divider),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.driverEarningsCurrentBalance,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  formatDriverCurrencyCompact(total),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w900,
                    fontSize: 28,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: AppColors.brandTint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Icon(
                        AppIcons.account_balance_wallet_outlined,
                        size: 16,
                        color: AppColors.brandDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (hasBalance)
                      Text(
                        l10n.driverEarningsReadyPayout,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.brandDark,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  deliveredCount == 0
                      ? l10n.driverEarningsNoDeliveries
                      : l10n.driverEarningsCompletedCount(deliveredCount),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(width: 1, height: 74, color: AppColors.divider),
          const SizedBox(width: 10),
          SizedBox(
            width: 96,
            height: 96,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: AppColors.brandFill,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.brand.withValues(alpha: 0.12),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 0,
                  child: Image.asset(
                    'assets/earnings/wallets.png',
                    width: 96,
                    height: 96,
                    fit: BoxFit.contain,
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

class _EarningsStatsGrid extends StatelessWidget {
  const _EarningsStatsGrid({
    required this.thisMonth,
    required this.lastMonth,
    required this.deliveredCount,
  });

  final double thisMonth;
  final double lastMonth;
  final int deliveredCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: _EarningsStatTile(
            icon: AppIcons.currency_rupee_rounded,
            label: l10n.driverEarningsThisMonth,
            value: formatDriverCurrencyCompact(thisMonth),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _EarningsStatTile(
            icon: AppIcons.account_balance_wallet_outlined,
            label: l10n.driverEarningsLastMonth,
            value: formatDriverCurrencyCompact(lastMonth),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _EarningsStatTile(
            icon: AppIcons.trending_up_rounded,
            label: l10n.driverEarningsTrips,
            value: _formatTripCount(deliveredCount),
          ),
        ),
      ],
    );
  }
}

class _EarningsStatTile extends StatelessWidget {
  const _EarningsStatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.divider),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.brand, size: 20),
            const Spacer(),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AveragePerDeliveryText extends StatelessWidget {
  const _AveragePerDeliveryText({required this.average});

  final double average;

  @override
  Widget build(BuildContext context) {
    return Text(
      AppLocalizations.of(context)!.driverEarningsAvgPerDelivery(formatDriverCurrencyCompact(average)),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

double _sumForMonth(List<BrokerSettlement> history, DateTime month) {
  return history.fold<double>(0, (sum, item) {
    final settledAt = DateTime.tryParse(item.settledAt ?? '');
    if (settledAt == null ||
        settledAt.year != month.year ||
        settledAt.month != month.month) {
      return sum;
    }
    return sum + item.netEarnings;
  });
}

double _sumTripFeedForMonth(
  List<DriverTripSummary> trips,
  DateTime month,
) {
  return trips.fold<double>(0, (sum, trip) {
    final status = trip.status.trim().toLowerCase();
    if (status != 'delivered' && status != 'completed') return sum;
    final when = trip.activityTime;
    if (when == null || when.year != month.year || when.month != month.month) {
      return sum;
    }
    return sum + trip.amount;
  });
}

String _formatTripCount(int count) {
  if (count > 999) {
    return '999+';
  }
  return count.toString();
}
