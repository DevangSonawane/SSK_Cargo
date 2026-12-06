import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/widgets/app_page_header.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/widgets/driver_currency.dart';
import 'package:gadidost_core/widgets/route_stop_dot.dart';
import 'package:gadidost_core/widgets/truck_art.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_settlements_screen.dart';
import 'package:gadidost_core/features/booking/data/client_booking_models.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/features/booking/widgets/tracking_route_map_view.dart';
import 'package:gadidost_core/features/shared/presentation/widgets/express_badge.dart';
import 'package:gadidost_core/features/shared/presentation/widgets/halting_timer_card.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class DriverDeliveryHistoryDetailsScreen extends ConsumerStatefulWidget {
  const DriverDeliveryHistoryDetailsScreen({
    super.key,
    required this.bookingId,
    this.initialSettlement,
  });

  final String bookingId;
  final BrokerSettlement? initialSettlement;

  @override
  ConsumerState<DriverDeliveryHistoryDetailsScreen> createState() =>
      _DriverDeliveryHistoryDetailsScreenState();
}

class _DriverDeliveryHistoryDetailsScreenState
    extends ConsumerState<DriverDeliveryHistoryDetailsScreen> {
  ClientBooking? _booking;
  TrackingDemoShipment? _shipment;
  bool _loading = true;
  bool _downloading = false;
  bool _emailing = false;
  bool _notifying = false;
  String? _error;
  List<_ReassignmentHistoryEntry> _reassignmentHistory = const [];

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  String get _bookingId => widget.bookingId.isNotEmpty
      ? widget.bookingId
      : (widget.initialSettlement?.bookingId ?? '');

  String get _displayBookingRef {
    final booking = _booking;
    if (booking != null) {
      if (booking.bookingNumber.isNotEmpty) return booking.bookingNumber;
      if (booking.bookingRef.isNotEmpty) return booking.bookingRef;
      return _shortId(booking.id);
    }

    final settlement = widget.initialSettlement;
    if (settlement != null) {
      if (settlement.bookingNumber.isNotEmpty) return settlement.bookingNumber;
      if (settlement.bookingId.isNotEmpty) return settlement.bookingId;
    }

    return _shortId(_bookingId);
  }

  String get _statusLabel {
    final booking = _booking;
    if (booking != null) {
      return bookingStatusDisplay(
        AppLocalizations.of(context)!,
        booking.displayStatusLabel,
      );
    }
    return widget.initialSettlement?.status.isNotEmpty == true
        ? _titleCase(widget.initialSettlement!.status)
        : AppLocalizations.of(context)!.statusCompleted;
  }

  Future<void> _loadDetails() async {
    final bookingId = _bookingId;
    final session = ref.read(authSessionProvider).valueOrNull;

    if (bookingId.isEmpty) {
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context)!.historyDetailsMissingBookingId;
        _shipment = widget.initialSettlement == null
            ? null
            : _shipmentFromSettlement(widget.initialSettlement!);
      });
      return;
    }

    if (session == null) {
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context)!.historyDetailsSignInToView;
        _shipment = widget.initialSettlement == null
            ? null
            : _shipmentFromSettlement(widget.initialSettlement!);
      });
      return;
    }

    try {
      final client = ref.read(apiClientProvider);
      final bookingResponse = await client.getBookingById(
        accessToken: session.tokens.accessToken,
        id: bookingId,
      );
      final bookingData = bookingResponse['data'];
      final bookingJson = bookingData is Map<String, dynamic>
          ? bookingData['booking']
          : null;
      if (bookingJson is Map<String, dynamic>) {
        final booking = ClientBooking.fromJson(bookingJson);
        var shipment = trackingShipmentFromBooking(booking);

        try {
          final trackResponse = await client.getBookingTrack(
            accessToken: session.tokens.accessToken,
            id: bookingId,
          );
          final trackData = trackResponse['data'];
          if (trackData is Map<String, dynamic>) {
            shipment = shipment.copyWith(
              liveLat: _readDouble(trackData, const [
                'driverLat',
                'driver_lat',
              ]),
              liveLng: _readDouble(trackData, const [
                'driverLng',
                'driver_lng',
              ]),
            );
          }
        } catch (_) {
          // Keep the booking details even if the live-track lookup fails.
        }

        var reassignmentHistory = const <_ReassignmentHistoryEntry>[];
        try {
          final historyResponse = await client.getBookingReassignmentHistory(
            accessToken: session.tokens.accessToken,
            bookingId: bookingId,
          );
          final historyData = historyResponse['data'];
          final rawHistory = historyData is Map<String, dynamic>
              ? historyData['history']
              : historyResponse['history'];
          if (rawHistory is Iterable) {
            reassignmentHistory = rawHistory
                .whereType<Map>()
                .map(
                  (item) => _ReassignmentHistoryEntry.fromJson(
                    item.cast<String, dynamic>(),
                  ),
                )
                .toList();
          }
        } catch (_) {
          reassignmentHistory = const <_ReassignmentHistoryEntry>[];
        }

        if (mounted) {
          setState(() {
            _booking = booking;
            _shipment = shipment;
            _reassignmentHistory = reassignmentHistory;
            _loading = false;
          });
        }
        return;
      }
    } catch (error) {
      if (widget.initialSettlement == null) {
        if (mounted) {
          setState(() {
            _error = userFacingError(error);
            _loading = false;
          });
        }
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      if (widget.initialSettlement != null) {
        _shipment = _shipmentFromSettlement(widget.initialSettlement!);
      } else {
        _error = AppLocalizations.of(context)!.historyDetailsLoadFailed;
      }
      _loading = false;
    });
  }

  TrackingDemoShipment _shipmentFromSettlement(BrokerSettlement settlement) {
    final route = _splitRoute(settlement.route);
    return TrackingDemoShipment(
      packageName: settlement.bookingNumber.isNotEmpty
          ? settlement.bookingNumber
          : 'Completed trip',
      trackingId: settlement.bookingNumber.isNotEmpty
          ? settlement.bookingNumber
          : (settlement.bookingId.isNotEmpty
                ? settlement.bookingId
                : _shortId(settlement.id)),
      fromLocation: route.from,
      toLocation: route.to,
      status: _titleCase(
        settlement.status.isEmpty ? 'completed' : settlement.status,
      ),
      customerName: '',
      weight: '—',
      timeline: const [],
      amount: settlement.netEarnings > 0
          ? settlement.netEarnings
          : settlement.amount,
      paymentStatus: formatPaymentStatus(settlement.status),
      bookingId: settlement.bookingId.isNotEmpty ? settlement.bookingId : null,
      bookingStatus: settlement.status,
    );
  }

  Future<void> _downloadInvoice() async {
    final bookingId = _bookingId;
    if (bookingId.isEmpty || _downloading) return;

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      _showSnack(AppLocalizations.of(context)!.historyDetailsSignInToDownload);
      return;
    }

    setState(() => _downloading = true);
    try {
      final response = await ref
          .read(apiClientProvider)
          .getBookingInvoice(
            accessToken: session.tokens.accessToken,
            id: bookingId,
          );
      final bytes = response.data ?? const <int>[];
      if (!mounted) return;
      _showSnack(
        bytes.isEmpty
            ? AppLocalizations.of(context)!.historyDetailsInvoiceDownloaded
            : AppLocalizations.of(
                context,
              )!.historyDetailsInvoiceDownloadedBytes(bytes.length),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      _showSnack(userFacingError(error));
    } catch (error) {
      if (!mounted) return;
      _showSnack(userFacingError(error));
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  Future<void> _emailInvoice() async {
    final bookingId = _bookingId;
    if (bookingId.isEmpty || _emailing) return;

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      _showSnack(AppLocalizations.of(context)!.historyDetailsSignInToEmail);
      return;
    }

    try {
      final l10n = AppLocalizations.of(context)!;
      final draft = await showDialog<_EmailInvoiceDraft>(
        context: context,
        builder: (dialogContext) {
          return _EmailInvoiceDialog(
            initialTo: session.user.email ?? '',
            defaultSubject: l10n.historyDetailsEmailSubject(_displayBookingRef),
            defaultMessage: l10n.historyDetailsEmailBody(_displayBookingRef),
          );
        },
      );

      if (draft == null) return;

      setState(() => _emailing = true);
      await ref
          .read(apiClientProvider)
          .emailBookingInvoice(
            accessToken: session.tokens.accessToken,
            id: bookingId,
            to: draft.to,
            subject: draft.subject,
            message: draft.message,
          );
      if (!mounted) return;
      _showSnack(AppLocalizations.of(context)!.historyDetailsInvoiceEmailed);
    } on ApiException catch (error) {
      if (!mounted) return;
      _showSnack(userFacingError(error));
    } catch (error) {
      if (!mounted) return;
      _showSnack(userFacingError(error));
    } finally {
      if (mounted) {
        setState(() => _emailing = false);
      }
    }
  }

  Future<void> _notifyClient() async {
    final bookingId = _bookingId;
    if (bookingId.isEmpty || _notifying) return;

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      _showSnack(AppLocalizations.of(context)!.historyDetailsSignInToNotify);
      return;
    }

    setState(() => _notifying = true);
    try {
      await ref
          .read(apiClientProvider)
          .notifyBookingInvoice(
            accessToken: session.tokens.accessToken,
            id: bookingId,
          );
      if (!mounted) return;
      _showSnack(AppLocalizations.of(context)!.historyDetailsClientNotified);
    } on ApiException catch (error) {
      if (!mounted) return;
      _showSnack(userFacingError(error));
    } catch (error) {
      if (!mounted) return;
      _showSnack(userFacingError(error));
    } finally {
      if (mounted) {
        setState(() => _notifying = false);
      }
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final shipment = _shipment;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null && shipment == null
            ? Padding(
                padding: const EdgeInsets.all(14),
                child: _ErrorState(message: _error!, onRetry: _loadDetails),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final pagePadding = constraints.maxWidth >= 900 ? 24.0 : 16.0;
                  final maxWidth = constraints.maxWidth >= 1024
                      ? 960.0
                      : double.infinity;

                  return RefreshIndicator(
                    onRefresh: _loadDetails,
                    color: AppColors.brand,
                    backgroundColor: Colors.white,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: maxWidth),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              pagePadding,
                              4,
                              pagePadding,
                              24,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _HeaderBar(
                                  bookingRef: _displayBookingRef,
                                  status: _statusLabel,
                                  isExpress: shipment?.isExpress == true,
                                  onBack: () => context.pop(),
                                ),
                                const SizedBox(height: 16),
                                _RouteSummaryCard(
                                  pickup:
                                      shipment?.fromLocation ??
                                      'Pickup unavailable',
                                  drop:
                                      shipment?.toLocation ??
                                      'Drop unavailable',
                                  truckCategory: _booking?.vehicleType ?? '',
                                ),
                                const SizedBox(height: 16),
                                _ActionRow(
                                  onDownload: _downloading
                                      ? null
                                      : _downloadInvoice,
                                  onEmail: _emailing ? null : _emailInvoice,
                                  onNotify: _notifying ? null : _notifyClient,
                                  downloading: _downloading,
                                  emailing: _emailing,
                                  notifying: _notifying,
                                ),
                                const SizedBox(height: 16),
                                _MapPanel(shipment: shipment),
                                const SizedBox(height: 16),
                                _SectionCard(
                                  title: AppLocalizations.of(
                                    context,
                                  )!.historyDetailsTripDetails,
                                  accentColor: AppColors.brand,
                                  child: _TripDetailsGrid(
                                    bookingTime: _bookingTimeValue,
                                    expectedDelivery: _expectedDeliveryValue,
                                    deliveredOn: _deliveredOnValue,
                                    distanceTravelled: _distanceTravelledValue,
                                    sla: _slaSummary(shipment),
                                  ),
                                ),
                                if (shipment?.haltingGraceHours != null &&
                                    (shipment?.tripStartedAt != null ||
                                        (shipment?.haltingCharge ?? 0) >
                                            0)) ...[
                                  const SizedBox(height: 16),
                                  HaltingTimerCard(
                                    status:
                                        shipment?.bookingStatus ?? _statusLabel,
                                    startedAt: shipment?.tripStartedAt,
                                    haltingGraceHours:
                                        shipment?.haltingGraceHours,
                                    haltingHours: shipment?.haltingHours ?? 0,
                                    haltingCharge: shipment?.haltingCharge ?? 0,
                                    showNotStarted: false,
                                    tickInterval: const Duration(seconds: 60),
                                  ),
                                ],
                                if (_reassignmentHistory.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  _ReassignmentHistoryPanel(
                                    history: _reassignmentHistory,
                                  ),
                                ],
                                const SizedBox(height: 16),
                                _SectionCard(
                                  title: AppLocalizations.of(
                                    context,
                                  )!.historyDetailsEarnings,
                                  accentColor: AppColors.brand,
                                  child: _EarningsPanel(
                                    earningsValue: _earningsValue,
                                    isPaid: _isPaidStatusText(_statusLabel),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  String get _bookingTimeValue {
    final booking = _booking?.raw ?? const <String, dynamic>{};
    final value = _readDateTime(booking, const [
      'createdAt',
      'created_at',
      'requestedAt',
      'requested_at',
      'startedAt',
      'started_at',
    ]);
    return value == null
        ? '—'
        : _formatFullDateTime(AppLocalizations.of(context)!, value);
  }

  String get _expectedDeliveryValue {
    final booking = _booking?.raw ?? const <String, dynamic>{};
    final etaText = _readFirstNonEmpty([
      _readString(booking, const ['eta_text', 'eta', 'eta_minutes']),
      _shipment?.status.isNotEmpty == true
          ? _activeStatusLabel(AppLocalizations.of(context)!, _shipment!.status)
          : '',
    ]);
    return etaText == '—' ? '—' : etaText;
  }

  String get _deliveredOnValue {
    final booking = _booking?.raw ?? const <String, dynamic>{};
    final value = _readDateTime(booking, const [
      'deliveredAt',
      'delivered_at',
      'completedAt',
      'completed_at',
    ]);
    return value == null
        ? '—'
        : _formatFullDateTime(AppLocalizations.of(context)!, value);
  }

  String get _distanceTravelledValue {
    final booking = _booking?.raw ?? const <String, dynamic>{};
    final distance = _readDouble(booking, const [
      'distance',
      'distance_km',
      'distanceKm',
      'route_distance',
    ]);
    return distance > 0
        ? '${distance.toStringAsFixed(distance % 1 == 0 ? 0 : 1)} km'
        : '—';
  }

  /// Inline SLA summary folded into Trip Details (no separate card).
  /// Returns null when there is nothing meaningful to show.
  ({String text, bool alert})? _slaSummary(TrackingDemoShipment? shipment) {
    if (shipment == null) return null;
    if (shipment.slaOverageCharge > 0) {
      final charge = shipment.slaOverageCharge;
      final hours = shipment.slaOverageHours;
      return (
        text:
            'Delayed — ₹${charge.toStringAsFixed(charge % 1 == 0 ? 0 : 2)} charge for ${hours.toStringAsFixed(hours % 1 == 0 ? 0 : 1)}h over expected time.',
        alert: true,
      );
    }
    final expected = shipment.expectedDeliveryHours;
    if (expected == null) return null;
    return (
      text:
          'On track — expected within ~${expected.toStringAsFixed(expected % 1 == 0 ? 0 : 1)}h${shipment.isExpress ? ' (Express)' : ''}.',
      alert: false,
    );
  }

  String get _earningsValue {
    final amount =
        _shipment?.amount ??
        widget.initialSettlement?.netEarnings ??
        widget.initialSettlement?.amount ??
        0;
    return formatDriverCurrency(amount);
  }
}

class _EmailInvoiceDraft {
  const _EmailInvoiceDraft({
    required this.to,
    required this.subject,
    required this.message,
  });

  final String to;
  final String subject;
  final String message;
}

class _EmailInvoiceDialog extends StatefulWidget {
  const _EmailInvoiceDialog({
    required this.initialTo,
    required this.defaultSubject,
    required this.defaultMessage,
  });

  final String initialTo;
  final String defaultSubject;
  final String defaultMessage;

  @override
  State<_EmailInvoiceDialog> createState() => _EmailInvoiceDialogState();
}

class _EmailInvoiceDialogState extends State<_EmailInvoiceDialog> {
  late final TextEditingController _toController;
  late final TextEditingController _subjectController;
  late final TextEditingController _messageController;

  @override
  void initState() {
    super.initState();
    _toController = TextEditingController(text: widget.initialTo);
    _subjectController = TextEditingController(text: widget.defaultSubject);
    _messageController = TextEditingController(text: widget.defaultMessage);
  }

  @override
  void dispose() {
    _toController.dispose();
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(
      _EmailInvoiceDraft(
        to: _toController.text.trim(),
        subject: _subjectController.text.trim(),
        message: _messageController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(AppLocalizations.of(context)!.historyDetailsEmailInvoice),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _toController,
              keyboardType: TextInputType.emailAddress,
              cursorColor: AppColors.brand,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.historyDetailsTo,
                hintText: AppLocalizations.of(context)!.historyDetailsEmailHint,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _subjectController,
              cursorColor: AppColors.brand,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.subject,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _messageController,
              minLines: 3,
              maxLines: 5,
              cursorColor: AppColors.brand,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.message,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context)!.historyDetailsCancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(AppLocalizations.of(context)!.historyDetailsSend),
        ),
      ],
    );
  }
}

/// Plain title row like the client trip page: back, "Trip details" with the
/// booking ref under it, status on the right.
class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.bookingRef,
    required this.status,
    required this.isExpress,
    required this.onBack,
  });

  final String bookingRef;
  final String status;
  final bool isExpress;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: AppPageHeader(
            title: AppLocalizations.of(context)!.historyDetailsTripDetails,
            subtitle: bookingRef,
            onBack: onBack,
          ),
        ),
        if (isExpress) ...[
          const ExpressBadge(compact: true),
          const SizedBox(width: 8),
        ],
        _StatusPill(status: status),
      ],
    );
  }
}

class _RouteSummaryCard extends StatelessWidget {
  const _RouteSummaryCard({
    required this.pickup,
    required this.drop,
    required this.truckCategory,
  });

  final String pickup;
  final String drop;
  final String truckCategory;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.card),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (truckCategory.trim().isNotEmpty) ...[
            Row(
              children: [
                TruckArt(category: truckCategory, width: 72, height: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    labelForTruckCategory(truckCategory, truckCategory),
                    style: AppType.title(context),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
          ],
          _PickupDropColumn(pickup: pickup, drop: drop),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration(BuildContext context) => BoxDecoration(
  color: context.colors.surface,
  borderRadius: BorderRadius.circular(AppSpace.cardRadius),
  boxShadow: AppSpace.cardShadow,
);

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.onDownload,
    required this.onEmail,
    required this.onNotify,
    required this.downloading,
    required this.emailing,
    required this.notifying,
  });

  final VoidCallback? onDownload;
  final VoidCallback? onEmail;
  final VoidCallback? onNotify;
  final bool downloading;
  final bool emailing;
  final bool notifying;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: _ActionButton(
            label: downloading
                ? l10n.historyDetailsSaving
                : l10n.historyDetailsInvoice,
            icon: AppIcons.receipt_long_rounded,
            tint: AppColors.brandFill,
            border: AppColors.brandBorder,
            iconColor: AppColors.brandDark,
            onPressed: onDownload,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionButton(
            label: emailing
                ? l10n.historyDetailsSending
                : l10n.historyDetailsEmail,
            icon: AppIcons.mail_rounded,
            tint: const Color(0xFFEFF6FF),
            border: const Color(0xFFD7E7F4),
            iconColor: AppColors.accentBlue,
            onPressed: onEmail,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionButton(
            label: notifying
                ? l10n.historyDetailsSending
                : l10n.historyDetailsNotify,
            icon: AppIcons.notifications_active_rounded,
            tint: AppColors.warningFill,
            border: AppColors.warningBorder,
            iconColor: AppColors.warningText,
            onPressed: onNotify,
          ),
        ),
      ],
    );
  }
}

class _ReassignmentHistoryEntry {
  const _ReassignmentHistoryEntry({
    required this.fromDriverName,
    required this.toDriverName,
    required this.reason,
    required this.reassignedByName,
    required this.createdAt,
  });

  factory _ReassignmentHistoryEntry.fromJson(Map<String, dynamic> json) {
    return _ReassignmentHistoryEntry(
      fromDriverName: _readString(json, const [
        'fromDriverName',
        'from_driver_name',
      ]),
      toDriverName: _readString(json, const ['toDriverName', 'to_driver_name']),
      reason: _readString(json, const ['reason']),
      reassignedByName: _readString(json, const [
        'reassignedByName',
        'reassigned_by_name',
      ]),
      createdAt: _readDateTime(json, const ['createdAt', 'created_at']),
    );
  }

  final String fromDriverName;
  final String toDriverName;
  final String reason;
  final String reassignedByName;
  final DateTime? createdAt;
}

class _ReassignmentHistoryPanel extends StatelessWidget {
  const _ReassignmentHistoryPanel({required this.history});

  final List<_ReassignmentHistoryEntry> history;

  @override
  Widget build(BuildContext context) {
    final sorted = [...history]
      ..sort((a, b) {
        final left = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final right = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return right.compareTo(left);
      });

    final l10n = AppLocalizations.of(context)!;
    return _SectionCard(
      title: l10n.historyDetailsDriverChanged(history.length),
      accentColor: AppColors.brand,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < sorted.length; index++) ...[
            if (index > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, color: AppColors.divider),
              ),
            Text(
              '${sorted[index].fromDriverName.isEmpty ? l10n.historyDetailsPreviousDriver : sorted[index].fromDriverName} -> ${sorted[index].toDriverName.isEmpty ? l10n.historyDetailsNewDriver : sorted[index].toDriverName}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (sorted[index].reason.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                sorted[index].reason,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              [
                if (sorted[index].reassignedByName.isNotEmpty)
                  'By ${sorted[index].reassignedByName}',
                if (sorted[index].createdAt != null)
                  _formatFullDateTime(l10n, sorted[index].createdAt!),
              ].join(' • '),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.tint,
    required this.border,
    required this.iconColor,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color tint;
  final Color border;
  final Color iconColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSpace.buttonHeight,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 16, color: iconColor),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        style: OutlinedButton.styleFrom(
          foregroundColor: context.colors.textPrimary,
          backgroundColor: context.colors.surface,
          side: BorderSide(color: context.colors.line),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          textStyle: AppType.label(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
          ),
        ),
      ),
    );
  }
}

class _MapPanel extends StatelessWidget {
  const _MapPanel({required this.shipment});

  final TrackingDemoShipment? shipment;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cardDecoration(context),
      child: SizedBox(
        height: 220,
        child: Stack(
          children: [
            Positioned.fill(
              child: shipment == null
                  ? const Center(child: CircularProgressIndicator())
                  : TrackingRouteMapView(shipment: shipment!),
            ),
            Positioned(
              left: 12,
              bottom: 12,
              child: FilledButton.tonalIcon(
                onPressed: shipment == null
                    ? null
                    : () async {
                        final pickup = shipment!.pickupLat;
                        final pickupLng = shipment!.pickupLng;
                        if (pickup == null || pickupLng == null) return;
                        final uri = Uri.parse(
                          'https://www.google.com/maps/search/?api=1&query=$pickup,$pickupLng',
                        );
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.textPrimary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(AppIcons.navigation_rounded, size: 14),
                label: Text(
                  AppLocalizations.of(context)!.historyDetailsOpenInMaps,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.accentColor,
  });

  final String title;
  final Widget child;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.card),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppType.title(context)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PickupDropColumn extends StatelessWidget {
  const _PickupDropColumn({required this.pickup, required this.drop});

  final String pickup;
  final String drop;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LocationBlock(label: l10n.pickup, value: pickup, pickup: true),
        Padding(
          padding: const EdgeInsets.only(left: 9, top: 4, bottom: 4),
          child: Container(width: 2, height: 14, color: context.colors.line),
        ),
        _LocationBlock(label: l10n.drop, value: drop, pickup: false),
      ],
    );
  }
}

class _LocationBlock extends StatelessWidget {
  const _LocationBlock({
    required this.label,
    required this.value,
    required this.pickup,
  });

  final String label;
  final String value;
  final bool pickup;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RouteStopDot(pickup: pickup),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppType.caption(context)),
              const SizedBox(height: 2),
              Text(
                value,
                style: AppType.body(
                  context,
                ).copyWith(color: context.colors.textPrimary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TripDetailsGrid extends StatelessWidget {
  const _TripDetailsGrid({
    required this.bookingTime,
    required this.expectedDelivery,
    required this.deliveredOn,
    required this.distanceTravelled,
    required this.sla,
  });

  final String bookingTime;
  final String expectedDelivery;
  final String deliveredOn;
  final String distanceTravelled;
  final ({String text, bool alert})? sla;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rows = [
      _TripRowData(
        icon: AppIcons.calendar_month_outlined,
        tint: AppColors.brandFill,
        border: AppColors.brandBorder,
        iconColor: AppColors.brandDark,
        label: l10n.historyDetailsBookingTime,
        value: bookingTime,
      ),
      _TripRowData(
        icon: AppIcons.access_time_rounded,
        tint: const Color(0xFFEFF6FF),
        border: const Color(0xFFD7E7F4),
        iconColor: AppColors.accentBlue,
        label: l10n.historyDetailsExpectedDelivery,
        value: expectedDelivery,
      ),
      _TripRowData(
        icon: AppIcons.local_shipping_outlined,
        tint: AppColors.brandFill,
        border: AppColors.brandBorder,
        iconColor: AppColors.brandDark,
        label: l10n.historyDetailsDeliveredOn,
        value: deliveredOn,
      ),
      _TripRowData(
        icon: AppIcons.route_outlined,
        tint: AppColors.warningFill,
        border: AppColors.warningBorder,
        iconColor: AppColors.warningText,
        label: l10n.historyDetailsDistanceTravelled,
        value: distanceTravelled,
      ),
    ];

    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 11),
              child: Divider(height: 1, thickness: 1, color: AppColors.line),
            ),
          _TripRow(data: rows[i]),
        ],
        if (sla != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(
              color: sla!.alert ? AppColors.warningFill : AppColors.brandFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: sla!.alert
                    ? AppColors.warningBorder
                    : AppColors.brandBorder,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  sla!.alert
                      ? AppIcons.warning_amber_rounded
                      : AppIcons.schedule_rounded,
                  size: 18,
                  color: sla!.alert
                      ? AppColors.warningText
                      : AppColors.brandDark,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    sla!.text,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: sla!.alert
                          ? AppColors.warningText
                          : AppColors.brandDark,
                      height: 1.45,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _TripRowData {
  const _TripRowData({
    required this.icon,
    required this.tint,
    required this.border,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color tint;
  final Color border;
  final Color iconColor;
  final String label;
  final String value;
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.data});

  final _TripRowData data;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(data.icon, size: 18, color: context.colors.textSecondary),
        const SizedBox(width: 12),
        Expanded(child: Text(data.label, style: AppType.body(context))),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            data.value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: AppType.label(
              context,
            ).copyWith(color: context.colors.textPrimary),
          ),
        ),
      ],
    );
  }
}

class _EarningsPanel extends StatelessWidget {
  const _EarningsPanel({required this.earningsValue, required this.isPaid});

  final String earningsValue;
  final bool isPaid;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Total Earnings',
                style: AppType.body(
                  context,
                ).copyWith(color: context.colors.textPrimary),
              ),
            ),
            Text(earningsValue, style: AppType.price(context)),
          ],
        ),
        if (isPaid) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.brandFill,
              borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
            ),
            child: Row(
              children: [
                const Icon(
                  AppIcons.verified_rounded,
                  color: AppColors.brand,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Paid to Driver',
                    style: AppType.label(
                      context,
                    ).copyWith(color: AppColors.brandDark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.trim().toLowerCase();
    final color = switch (normalized) {
      'completed' || 'delivered' || 'paid' || 'settled' => AppColors.brand,
      'cancelled' ||
      'canceled' ||
      'declined' ||
      'rejected' ||
      'expired' => AppColors.dangerText,
      'pending' => AppColors.warningText,
      _ => AppColors.textSecondary,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        status.toUpperCase(),
        style: AppType.caption(context).copyWith(color: color),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: AppSpace.cardShadow,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              AppIcons.error_outline_rounded,
              size: 36,
              color: AppColors.dangerIcon,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              child: Text(AppLocalizations.of(context)!.historyDetailsRetry),
            ),
          ],
        ),
      ),
    );
  }
}

({String from, String to}) _splitRoute(String route) {
  final normalized = route.trim();
  if (normalized.isEmpty) {
    return (from: 'Route unavailable', to: 'Route unavailable');
  }

  const separators = [' → ', ' -> ', ' to ', ' - '];
  for (final separator in separators) {
    final parts = normalized.split(separator);
    if (parts.length >= 2) {
      return (
        from: parts.first.trim(),
        to: parts.sublist(1).join(separator).trim(),
      );
    }
  }

  return (from: normalized, to: 'Route unavailable');
}

String _readString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key]?.toString().trim();
    if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
      return value;
    }
  }
  return '';
}

String _readFirstNonEmpty(List<String> values) {
  for (final value in values) {
    final normalized = value.trim();
    if (normalized.isNotEmpty && normalized.toLowerCase() != 'null') {
      return normalized;
    }
  }
  return '—';
}

String _activeStatusLabel(AppLocalizations l10n, String status) {
  final normalized = status.trim().toLowerCase();
  if (normalized.isEmpty) return l10n.statusInProgress;
  if (normalized == 'delivered') return l10n.statusDelivered;
  if (normalized == 'completed') return l10n.statusCompleted;
  if (normalized == 'cancelled' || normalized == 'canceled') {
    return l10n.statusCancelled;
  }
  if (normalized == 'pending') return l10n.statusPending;
  if (normalized == 'accepted' ||
      normalized == 'confirmed' ||
      normalized == 'en_route_pickup' ||
      normalized == 'en route' ||
      normalized == 'en_route' ||
      normalized == 'in_transit' ||
      normalized == 'in transit' ||
      normalized == 'picked_up' ||
      normalized == 'picked up' ||
      normalized == 'ongoing') {
    return l10n.statusInProgress;
  }
  return _titleCase(normalized);
}

bool _isPaidStatusText(String status) {
  final normalized = status.trim().toLowerCase();
  return normalized == 'paid' || normalized == 'settled';
}

double _readDouble(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed != null) return parsed;
  }
  return 0;
}

DateTime? _readDateTime(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final raw = json[key];
    if (raw == null) continue;
    if (raw is DateTime) return raw;
    final parsed = DateTime.tryParse(raw.toString());
    if (parsed != null) return parsed;
  }
  return null;
}

String _formatDate(AppLocalizations l10n, DateTime dateTime) {
  final local = dateTime.toLocal();
  final months = [
    l10n.monthJan,
    l10n.monthFeb,
    l10n.monthMar,
    l10n.monthApr,
    l10n.monthMay,
    l10n.monthJun,
    l10n.monthJul,
    l10n.monthAug,
    l10n.monthSep,
    l10n.monthOct,
    l10n.monthNov,
    l10n.monthDec,
  ];
  final month = months[local.month - 1];
  final day = local.day.toString().padLeft(2, '0');
  return '$day $month ${local.year}';
}

String _formatFullDateTime(AppLocalizations l10n, DateTime dateTime) {
  final local = dateTime.toLocal();
  final date = _formatDate(l10n, local);
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour >= 12 ? l10n.timePeriodPm : l10n.timePeriodAm;
  return '$date, ${hour.toString().padLeft(2, '0')}:$minute $period';
}

String _shortId(String id) {
  final normalized = id.replaceAll('-', '').trim();
  if (normalized.isEmpty) return '-';
  final tail = normalized.length <= 8
      ? normalized
      : normalized.substring(normalized.length - 8);
  return '#${tail.toUpperCase()}';
}

String _titleCase(String value) {
  final normalized = value.trim();
  if (normalized.isEmpty) return '—';
  return normalized
      .split(RegExp(r'[\s_-]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1).toLowerCase())
      .join(' ');
}
