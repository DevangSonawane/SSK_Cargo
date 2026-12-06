import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/fleet/broker_flow_widgets.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class BrokerSettlementsScreen extends ConsumerStatefulWidget {
  const BrokerSettlementsScreen({super.key});

  @override
  ConsumerState<BrokerSettlementsScreen> createState() =>
      _BrokerSettlementsScreenState();
}

class _BrokerSettlementsScreenState
    extends ConsumerState<BrokerSettlementsScreen> {
  static const _query = (page: 1, limit: 50);

  Future<void> _refresh() async {
    ref.invalidate(_settlementsProvider(_query));
    try {
      await ref.read(_settlementsProvider(_query).future);
    } catch (_) {
      // Error UI is driven by the provider state.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settlementsAsync = ref.watch(_settlementsProvider(_query));

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.brand,
          onRefresh: _refresh,
          child: settlementsAsync.when(
            loading: () => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
              children: [
                _TopRow(count: null),
                SizedBox(height: 18),
                _SettlementsSkeleton(),
              ],
            ),
            error: (error, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
              children: [
                _TopRow(count: null),
                const SizedBox(height: 24),
                _EmptyState(
                  icon: AppIcons.payments_outlined,
                  title: l10n.brokerSettlementsCouldNotLoadSettlements,
                  subtitle: userFacingError(error),
                ),
              ],
            ),
            data: (settlements) {
              if (settlements.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                  children: [
                    _TopRow(count: 0),
                    SizedBox(height: 24),
                    _EmptyState(
                      icon: AppIcons.payments_rounded,
                      title: l10n.brokerSettlementsNoSettlementsYet,
                      subtitle: l10n
                          .brokerSettlementsPaidAndPendingSettlementRecordsWillAppear,
                    ),
                  ],
                );
              }

              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                itemCount: settlements.length + 1,
                separatorBuilder: (context, index) =>
                    SizedBox(height: index == 0 ? 18 : 12),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _TopRow(count: settlements.length);
                  }
                  final settlement = settlements[index - 1];
                  return _SettlementCard(
                    settlement: settlement,
                    onTap: () => _showSettlementDetails(context, settlement),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _showSettlementDetails(
    BuildContext context,
    BrokerSettlement settlement,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext)!;
        final media = MediaQuery.of(sheetContext);
        return Padding(
          padding: EdgeInsets.only(
            left: 14,
            right: 14,
            bottom: media.viewInsets.bottom + media.viewPadding.bottom + 14,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line),
                  boxShadow: AppShadows.float,
                ),
                padding: EdgeInsets.fromLTRB(20, 14, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AppColors.line,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            settlement.bookingNumber,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 19,
                              letterSpacing: -0.2,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        _StatusPill(status: settlement.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _SettlementRouteRail(route: settlement.route),
                    if (settlement.truck.isNotEmpty ||
                        settlement.driver.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        [
                          settlement.truck,
                          settlement.driver,
                        ].where((part) => part.isNotEmpty).join(' • '),
                        style: const TextStyle(
                          color: AppColors.textTertiary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    SizedBox(height: 16),
                    _detailLine(
                      l10n.brokerSettlementsGrossAmount,
                      '₹${settlement.amount.toStringAsFixed(0)}',
                    ),
                    _detailLine(
                      l10n.brokerSettlementsPlatformFee,
                      '₹${settlement.platformFee.toStringAsFixed(2)}',
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.brandFill,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.brandBorder),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              AppLocalizations.of(
                                context,
                              )!.brokerSettlementsNetEarnings,
                              style: TextStyle(
                                color: AppColors.brandDark,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          Text(
                            '₹${settlement.netEarnings.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: AppColors.brandDark,
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF2FA56E), Color(0xFF1E7A4C)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x402FA56E),
                              blurRadius: 16,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: FilledButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            padding: EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          child: Text(
                            AppLocalizations.of(
                              context,
                            )!.brokerSettlementsClose,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TopRow extends StatelessWidget {
  const _TopRow({required this.count});

  final int? count;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        BrokerBackButton(onTap: () => Navigator.of(context).maybePop()),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            l10n.brokerSettlementsSettlements,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
        if (count != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.brandFill,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.brandBorder),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                color: AppColors.brandDark,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

class _SettlementCard extends StatelessWidget {
  const _SettlementCard({required this.settlement, required this.onTap});

  final BrokerSettlement settlement;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final meta = [
      settlement.truck,
      settlement.driver,
    ].where((part) => part.isNotEmpty).join(' • ');
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.brandFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.brandBorder),
                  ),
                  child: const Icon(
                    AppIcons.receipt_long_rounded,
                    color: AppColors.brandDark,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        settlement.bookingNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        settlement.route.isEmpty
                            ? l10n.brokerSettlementsRoutePending
                            : settlement.route,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _StatusPill(status: settlement.status),
              ],
            ),
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 9),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            Padding(
              padding: EdgeInsets.symmetric(vertical: 11),
              child: Divider(height: 1, thickness: 1, color: AppColors.line),
            ),
            Row(
              children: [
                Expanded(
                  child: _MoneyMini(
                    label: AppLocalizations.of(context)!.brokerSettlementsGross,
                    value: '₹${settlement.amount.toStringAsFixed(0)}',
                  ),
                ),
                Expanded(
                  child: _MoneyMini(
                    label: AppLocalizations.of(context)!.brokerSettlementsFee,
                    value: '₹${settlement.platformFee.toStringAsFixed(0)}',
                  ),
                ),
                Expanded(
                  child: _MoneyMini(
                    label: AppLocalizations.of(context)!.brokerSettlementsNet,
                    value: '₹${settlement.netEarnings.toStringAsFixed(0)}',
                    highlight: true,
                  ),
                ),
                const Icon(
                  AppIcons.chevron_right_rounded,
                  size: 19,
                  color: AppColors.textTertiary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MoneyMini extends StatelessWidget {
  const _MoneyMini({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textTertiary,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: highlight ? AppColors.brandDark : AppColors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }
}

final _settlementsProvider = FutureProvider.autoDispose
    .family<List<BrokerSettlement>, ({int page, int limit})>((
      ref,
      query,
    ) async {
      final session = ref.watch(authSessionProvider).valueOrNull;
      if (session == null) {
        throw StateError('No active session');
      }

      final response = await ref
          .read(apiClientProvider)
          .getBrokerSettlements(
            accessToken: session.tokens.accessToken,
            page: query.page,
            limit: query.limit,
          );
      final data = response['data'];
      final items = data is Map<String, dynamic>
          ? (data['settlements'] ?? data['items'] ?? data['results'])
          : response['settlements'] ?? response['items'] ?? response['results'];
      final list = items is List ? items : const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(BrokerSettlement.fromJson)
          .toList();
    });

class BrokerSettlement {
  const BrokerSettlement({
    required this.id,
    required this.bookingId,
    required this.bookingNumber,
    required this.route,
    required this.truck,
    required this.driver,
    required this.amount,
    required this.platformFee,
    required this.netEarnings,
    required this.status,
    required this.settledAt,
  });

  factory BrokerSettlement.fromJson(Map<String, dynamic> json) {
    return BrokerSettlement(
      id: json['id']?.toString() ?? '',
      bookingId:
          json['bookingId']?.toString() ?? json['booking_id']?.toString() ?? '',
      bookingNumber:
          json['bookingNumber']?.toString() ??
          json['booking_number']?.toString() ??
          'Booking',
      route: json['route']?.toString() ?? '',
      truck: json['truck']?.toString() ?? '',
      driver: json['driver']?.toString() ?? '',
      amount: _readDouble(json['amount']),
      platformFee: _readDouble(json['platformFee']),
      netEarnings: _readDouble(json['netEarnings'] ?? json['net']),
      status: json['status']?.toString() ?? 'pending',
      settledAt: json['settledAt']?.toString(),
    );
  }

  final String id;
  final String bookingId;
  final String bookingNumber;
  final String route;
  final String truck;
  final String driver;
  final double amount;
  final double platformFee;
  final double netEarnings;
  final String status;
  final String? settledAt;
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final normalized = status.trim().toLowerCase();
    final fg = switch (normalized) {
      'paid' || 'settled' => AppColors.brandDark,
      'pending' => AppColors.warningText,
      _ => AppColors.textSecondary,
    };
    final bg = switch (normalized) {
      'paid' || 'settled' => AppColors.brandFill,
      'pending' => AppColors.warningFill,
      _ => AppColors.fillSubtle,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.isEmpty ? l10n.pending : status,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// Splits a backend route string ("Mumbai → Pune", "Mumbai - Pune",
/// "Mumbai to Pune") into pickup / drop. Falls back to the whole string
/// as pickup when no separator is found.
({String pickup, String drop}) _splitSettlementRoute(
  AppLocalizations l10n,
  String route,
) {
  const separators = ['→', '->', '—', '–', ' to ', ' To ', ' TO '];
  for (final separator in separators) {
    final index = route.indexOf(separator);
    if (index > 0) {
      final pickup = route.substring(0, index).trim();
      final drop = route.substring(index + separator.length).trim();
      if (pickup.isNotEmpty && drop.isNotEmpty) {
        return (pickup: pickup, drop: drop);
      }
    }
  }
  // Hyphen last: it also appears inside city names, so only split when
  // both sides look non-empty.
  final dash = route.indexOf(' - ');
  if (dash > 0) {
    final pickup = route.substring(0, dash).trim();
    final drop = route.substring(dash + 3).trim();
    if (pickup.isNotEmpty && drop.isNotEmpty) {
      return (pickup: pickup, drop: drop);
    }
  }
  final trimmed = route.trim();
  return (
    pickup: trimmed.isEmpty ? l10n.pickupPending : trimmed,
    drop: trimmed.isEmpty ? l10n.dropPending : '',
  );
}

class _SettlementRouteRail extends StatelessWidget {
  const _SettlementRouteRail({required this.route});

  final String route;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final split = _splitSettlementRoute(l10n, route);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          _railStop(
            context,
            marker: const Icon(
              AppIcons.radio_button_checked_rounded,
              color: AppColors.brand,
              size: 20,
            ),
            label: l10n.brokerSettlementsPICKUP,
            value: split.pickup,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 2,
                height: 22,
                margin: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
          _railStop(
            context,
            marker: const Icon(
              AppIcons.location_on_rounded,
              color: AppColors.dangerIcon,
              size: 20,
            ),
            label: l10n.brokerSettlementsDROP,
            value: split.drop.isEmpty ? l10n.dropPending : split.drop,
          ),
        ],
      ),
    );
  }

  Widget _railStop(
    BuildContext context, {
    required Widget marker,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          height: 22,
          child: Align(alignment: Alignment.center, child: marker),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Widget _detailLine(String label, String value) {
  return Padding(
    padding: EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(color: AppColors.textSecondary)),
        ),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

double _readDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

class _SettlementsSkeleton extends StatelessWidget {
  _SettlementsSkeleton();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: List.generate(
        4,
        (_) => Container(
          height: 148,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: AppSpace.cardShadow,
          ),
        ),
      ),
    );
  }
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
      padding: const EdgeInsets.fromLTRB(24, 36, 24, 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: AppSpace.cardShadow,
      ),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFFEAF8EF), Color(0xFFDFF0E5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.brand, size: 34),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 17,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
