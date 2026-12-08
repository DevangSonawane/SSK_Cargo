import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/services/current_gps_fix.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';
import 'package:gadidost_driver_broker/features/driver/mechanics/mechanic_models.dart';

/// Category chips + radius buttons + live-GPS results list for
/// `GET /api/mechanics/nearby`. Used by the standalone Nearby Mechanics
/// screen and the "Find Technician" sheet on the active trip.
class MechanicSearchPanel extends ConsumerStatefulWidget {
  const MechanicSearchPanel({
    super.key,
    this.initialCategory = MechanicCategory.truckRepair,
    this.initialRadiusKm = 25,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 32),
  });

  final MechanicCategory initialCategory;
  final int initialRadiusKm;
  final EdgeInsets padding;

  @override
  ConsumerState<MechanicSearchPanel> createState() =>
      _MechanicSearchPanelState();
}

class _MechanicSearchPanelState extends ConsumerState<MechanicSearchPanel> {
  late MechanicCategory _category = widget.initialCategory;
  late int _radiusKm = widget.initialRadiusKm;
  CurrentGpsFix? _fix;
  bool _loading = false;
  String? _error;
  NearbyMechanicsResult? _result;
  int _searchSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_search());
    });
  }

  Future<void> _search({bool refreshLocation = false}) async {
    final seq = ++_searchSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final session = ref.read(authSessionProvider).valueOrNull;
      if (session == null) {
        throw const CurrentGpsFixException('Please sign in again.');
      }
      final fix = (refreshLocation || _fix == null)
          ? await getCurrentGpsFix()
          : _fix!;
      final response = await ref
          .read(apiClientProvider)
          .getNearbyMechanics(
            accessToken: session.tokens.accessToken,
            latitude: fix.latitude,
            longitude: fix.longitude,
            radiusKm: _radiusKm,
            category: _category.value,
          );
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _fix = fix;
        _result = NearbyMechanicsResult.fromResponse(response);
        _loading = false;
      });
    } catch (error) {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _loading = false;
        _error = _messageFor(error);
      });
    }
  }

  String _messageFor(Object error) {
    if (error is CurrentGpsFixException) return error.message;
    if (error is ApiException) {
      if (error.statusCode == 503) {
        return 'Mechanic search is not available right now. Please try again later.';
      }
      if (error.statusCode == 429) {
        return 'Too many searches. Please wait a minute and try again.';
      }
    }
    return userFacingError(error);
  }

  void _selectCategory(MechanicCategory category) {
    if (category.value == _category.value) return;
    setState(() => _category = category);
    unawaited(_search());
  }

  void _selectRadius(int radius) {
    if (radius == _radiusKm) return;
    setState(() => _radiusKm = radius);
    unawaited(_search());
  }

  @override
  Widget build(BuildContext context) {
    final mechanics = _result?.mechanics ?? const <NearbyMechanic>[];
    return RefreshIndicator(
      color: AppColors.brand,
      onRefresh: () => _search(refreshLocation: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: widget.padding,
        children: [
          Text('Category', style: AppType.label(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in MechanicCategory.all)
                ChoiceChip(
                  label: Text(category.label),
                  selected: category.value == _category.value,
                  onSelected: _loading ? null : (_) => _selectCategory(category),
                  selectedColor: AppColors.brandTint,
                  labelStyle: TextStyle(
                    color: category.value == _category.value
                        ? AppColors.brandInk
                        : AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  side: BorderSide(
                    color: category.value == _category.value
                        ? AppColors.brand
                        : AppColors.line,
                  ),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Search radius', style: AppType.label(context)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < mechanicRadiusOptionsKm.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _RadiusButton(
                    label: '${mechanicRadiusOptionsKm[i]} km',
                    selected: mechanicRadiusOptionsKm[i] == _radiusKm,
                    onTap: _loading
                        ? null
                        : () => _selectRadius(mechanicRadiusOptionsKm[i]),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  _loading
                      ? 'Searching near you…'
                      : _result == null
                      ? ''
                      : '${mechanics.length} found within $_radiusKm km',
                  style: AppType.title(context),
                ),
              ),
              TextButton.icon(
                onPressed: _loading
                    ? null
                    : () => _search(refreshLocation: true),
                icon: const Icon(AppIcons.my_location_rounded, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.brand),
              ),
            )
          else if (_error != null)
            _MessageCard(
              icon: AppIcons.error_outline_rounded,
              title: 'Could not load mechanics',
              message: _error!,
              actionLabel: 'Try again',
              onAction: () => _search(refreshLocation: true),
            )
          else if (_result != null && mechanics.isEmpty)
            _MessageCard(
              icon: AppIcons.build_rounded,
              title: 'No mechanics found',
              message: _radiusKm < mechanicRadiusOptionsKm.last
                  ? 'Try a wider radius or another category.'
                  : 'Try another category.',
            )
          else
            for (final mechanic in mechanics) ...[
              _MechanicCard(mechanic: mechanic),
              const SizedBox(height: 10),
            ],
          if (!_loading && _result != null && mechanics.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _result!.disclaimer ??
                  'Results come from Google and are suggestions only — '
                      'GadiDost has not verified these businesses. Call ahead '
                      'to confirm they can help.',
              style: AppType.body(
                context,
              ).copyWith(fontSize: 11, color: AppColors.textTertiary),
            ),
            const SizedBox(height: 4),
            Text(
              _result!.attribution ?? 'Powered by Google',
              style: AppType.body(
                context,
              ).copyWith(fontSize: 11, color: AppColors.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

class _RadiusButton extends StatelessWidget {
  const _RadiusButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.brand : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.brand : AppColors.line,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _MechanicCard extends StatelessWidget {
  const _MechanicCard({required this.mechanic});

  final NearbyMechanic mechanic;

  Future<void> _launch(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open that app.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final rating = mechanic.rating;
    final distance = mechanic.distanceKm;
    final openNow = mechanic.openNow;
    final phone = mechanic.phone;
    final directions = mechanic.directionsUri;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.warningFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  AppIcons.build_rounded,
                  size: 18,
                  color: AppColors.warningText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mechanic.name,
                      style: AppType.title(
                        context,
                      ).copyWith(color: AppColors.textPrimary),
                    ),
                    if (mechanic.address.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        mechanic.address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body(
                          context,
                        ).copyWith(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (distance != null)
                _Meta(
                  icon: AppIcons.location_on_outlined,
                  text: '${distance.toStringAsFixed(1)} km away',
                ),
              if (rating != null)
                _Meta(
                  icon: AppIcons.star_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  text: mechanic.ratingCount != null
                      ? '${rating.toStringAsFixed(1)} (${mechanic.ratingCount})'
                      : rating.toStringAsFixed(1),
                ),
              if (openNow != null)
                Text(
                  openNow ? 'Open now' : 'Closed',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: openNow ? AppColors.successText : AppColors.dangerText,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: phone == null
                      ? null
                      : () => _launch(
                          context,
                          Uri(scheme: 'tel', path: phone.replaceAll(' ', '')),
                        ),
                  icon: const Icon(AppIcons.call_rounded, size: 16),
                  label: Text(phone == null ? 'No phone' : 'Call'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brand,
                    minimumSize: const Size.fromHeight(40),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: directions == null
                      ? null
                      : () => _launch(context, directions),
                  icon: const Icon(AppIcons.navigation_rounded, size: 16),
                  label: const Text('Directions'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.brand,
                    side: const BorderSide(color: AppColors.brand),
                    minimumSize: const Size.fromHeight(40),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text, this.iconColor});

  final IconData icon;
  final String text;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: iconColor ?? AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.textSecondary, size: 28),
          const SizedBox(height: 8),
          Text(title, style: AppType.title(context)),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppType.body(context).copyWith(fontSize: 12),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
