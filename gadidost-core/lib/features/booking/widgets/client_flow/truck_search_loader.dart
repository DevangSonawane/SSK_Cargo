part of '../client_flow_widgets.dart';

class _FindTruckOfferCard extends StatefulWidget {
  const _FindTruckOfferCard({
    super.key,
    required this.request,
    required this.busy,
    this.errorText,
    this.onAccept,
    this.onReject,
    this.onCounter,
    this.truckCategory = '',
  });

  final String truckCategory;
  final ClientBookingOffer request;
  final bool busy;
  final String? errorText;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final Future<bool> Function(ClientBookingOffer request, double amount)?
  onCounter;

  @override
  State<_FindTruckOfferCard> createState() => _FindTruckOfferCardState();
}

class _FindTruckOfferCardState extends State<_FindTruckOfferCard> {
  bool _historyOpen = false;
  // Inline negotiate flow — mirrors web DriverOfferCard's
  // `negotiate` { min, max, stage: 'set' | 'sent' } state.
  bool _negotiating = false;
  bool _sent = false;
  bool _sending = false;
  double _min = 0;
  double _max = 0;
  double _offerAmount = 0;
  double _sentAmount = 0;
  // Web parity (DriverOfferCard): once OUR counter is sent, this card waits
  // for the driver — no Confirm/Counter/Decline buttons — until the DRIVER
  // actually moves. Release happens only on a driver-side signal (they
  // accept, it's our turn to confirm, their history entry lands last, or
  // the amount moves off our sent value). Our own counter echoing back
  // must NOT release it.
  bool _waitingOnDriver = false;
  double _myCounterAmount = 0;

  @override
  void didUpdateWidget(covariant _FindTruckOfferCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_waitingOnDriver && !_sent) return;
    final row = widget.request;
    var driverActed =
        row.normalizedStatus == 'accepted' || row.isClientTurnToConfirm;
    if (!driverActed && row.offerHistory.isNotEmpty) {
      final lastBy = row.offerHistory.last.by;
      driverActed = lastBy.isNotEmpty && lastBy != 'client';
    }
    if (!driverActed &&
        row.isCountered &&
        _myCounterAmount > 0 &&
        row.amountValue > 0) {
      driverActed = (row.amountValue - _myCounterAmount).abs() > 0.5;
    }
    if (driverActed) {
      setState(() {
        _waitingOnDriver = false;
        _negotiating = false;
        _sent = false;
      });
    }
  }

  void _openNegotiate() {
    final double base = widget.request.amountValue > 0
        ? widget.request.amountValue
        : 1000;
    final min = (base * 0.78).round().toDouble();
    setState(() {
      _min = min;
      _max = base < min + 1 ? min + 1 : base;
      _offerAmount = base.clamp(_min, _max).toDouble();
      _negotiating = true;
      _sent = false;
    });
  }

  void _closeNegotiate() {
    setState(() {
      _negotiating = false;
      _sent = false;
    });
  }

  Future<void> _submitNegotiate() async {
    final onCounter = widget.onCounter;
    if (onCounter == null || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await onCounter(widget.request, _offerAmount);
      if (!mounted) return;
      if (sent) {
        setState(() {
          _sentAmount = _offerAmount;
          _myCounterAmount = _offerAmount;
          _waitingOnDriver = true;
          _sent = true;
        });
      }
      // On failure the parent already showed the error — stay on the slider
      // so the user retries right here instead of going back and reopening.
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _rupees(double value) {
    return '₹${value.toStringAsFixed(value % 1 == 0 ? 0 : 2)}';
  }

  Future<void> _callDriver(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: digits);
    try {
      await launchUrl(uri);
    } catch (_) {
      // Dialer unavailable — the number is still visible on the card.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final request = widget.request;
    final driverName = request.brokerName.isNotEmpty
        ? request.brokerName
        : l10n.truckSearchDriverFallback;
    // No real name yet: the model falls back to 'Lorry Owner', this widget to
    // the localized fallback — either means "speak generically".
    final isFallbackName =
        driverName == 'Lorry Owner' ||
        driverName == l10n.truckSearchDriverFallback;
    final amount = request.amountText.isNotEmpty ? request.amountText : '—';

    final String statusLabel;
    final Color pillBg;
    final Color pillFg;
    if (request.isClientTurnToConfirm) {
      statusLabel = l10n.truckSearchConfirmTurn;
      pillBg = const Color(0xFFE8F5EE);
      pillFg = const Color(0xFF167247);
    } else if (request.isWaitingForCounterpartyConfirmation) {
      statusLabel = l10n.truckSearchWaitingConfirm;
      pillBg = const Color(0xFFF0F2F5);
      pillFg = const Color(0xFF667085);
    } else if (request.isCountered) {
      statusLabel = l10n.truckSearchNewFare;
      pillBg = const Color(0xFFFFF4E0);
      pillFg = const Color(0xFFB54708);
    } else if (request.normalizedStatus == 'accepted') {
      statusLabel = l10n.truckSearchConfirmed;
      pillBg = const Color(0xFFE8F5EE);
      pillFg = const Color(0xFF167247);
    } else {
      statusLabel = request.driverTimedOut
          ? l10n.truckSearchNoResponse
          : l10n.truckSearchWaitingResponse;
      pillBg = const Color(0xFFF0F2F5);
      pillFg = const Color(0xFF667085);
    }

    final isConfirmTurn = request.isClientTurnToConfirm;
    final isWaiting = request.isWaitingForCounterpartyConfirmation;
    // Web parity (DriverOfferCard.jsx): a broker- or admin-assigned row can
    // land in this fan-out list too — the backend 409s a client-counter on
    // it, so hide Change Fare whenever the server marks it noNegotiation.
    final canCounter =
        !request.noNegotiation &&
        (request.normalizedStatus == 'pending' || request.isCountered);
    // Actionable cards get a brand outline so attention lands where action
    // is needed; idle ones stay plain.
    final actionable = isConfirmTurn || request.isCountered;
    final initial = driverName.trim().isNotEmpty
        ? driverName.trim()[0].toUpperCase()
        : 'D';
    final ownerLabel = isFallbackName ? 'the lorry owner' : driverName;
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
    );

    Widget info(String text, {IconData icon = LucideIcons.clock}) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.card),
        decoration: BoxDecoration(
          color: context.colors.fillSubtle,
          borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: context.colors.textSecondary),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: AppType.body(context))),
          ],
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.card),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        border: Border.all(
          color: actionable ? AppColors.brand : context.colors.line,
          width: actionable ? 1.2 : 1,
        ),
        boxShadow: AppSpace.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Owner row: avatar, name / truck number / phone, status tag.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: context.colors.brandFill,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: AppType.title(
                    context,
                  ).copyWith(color: AppColors.brand),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      driverName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.title(context),
                    ),
                    if (request.truckReg.isNotEmpty)
                      Text(
                        request.truckReg,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body(context),
                      ),
                    if (request.driverPhone.isNotEmpty)
                      InkWell(
                        onTap: () => _callDriver(request.driverPhone),
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.phone,
                                size: 12,
                                color: AppColors.brand,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  request.driverPhone,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.label(
                                    context,
                                  ).copyWith(color: AppColors.brand),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  statusLabel,
                  style: AppType.caption(context).copyWith(color: pillFg),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Truck art and the current fare, hidden while editing.
          if (!_negotiating)
            Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              decoration: BoxDecoration(
                color: context.colors.fillSubtle,
                borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
              ),
              child: Row(
                children: [
                  if (widget.truckCategory.isNotEmpty) ...[
                    TruckArt(
                      category: widget.truckCategory,
                      width: 64,
                      height: 40,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      isConfirmTurn
                          ? 'Final price'
                          : request.isCountered
                          ? 'New fare from owner'
                          : 'Owner\'s price',
                      style: AppType.body(context),
                    ),
                  ),
                  Text(amount, style: AppType.display(context)),
                ],
              ),
            ),
          if (_negotiating && _sent) ...[
            info(
              'Your offer of ${_rupees(_sentAmount)} was sent. This card updates on its own once $ownerLabel responds.',
              icon: LucideIcons.send,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _closeNegotiate,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
                shape: buttonShape,
              ),
              child: Text(l10n.truckSearchBack),
            ),
          ] else if (_negotiating) ...[
            FareEditor(
              value: _offerAmount,
              min: _min,
              max: _max,
              enabled: !_sending,
              label: 'Your offer',
              onChanged: (value) => setState(() => _offerAmount = value),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _sending ? null : _closeNegotiate,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
                      shape: buttonShape,
                    ),
                    child: Text(l10n.negotiationCancel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _sending || widget.busy
                        ? null
                        : _submitNegotiate,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brand,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
                      shape: buttonShape,
                    ),
                    child: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text('Send ${_rupees(_offerAmount)}'),
                  ),
                ),
              ],
            ),
          ] else if (isWaiting) ...[
            const SizedBox(height: 8),
            info('You accepted. Waiting for $ownerLabel to confirm.'),
          ] else if (!isConfirmTurn &&
              !request.isCountered &&
              request.normalizedStatus != 'pending') ...[
            const SizedBox(height: 8),
            info(
              'This offer is no longer active.',
              icon: LucideIcons.circle_slash,
            ),
          ] else if (_waitingOnDriver) ...[
            // Web parity: after OUR counter lands, the card waits for the
            // driver — no Confirm/Counter/Decline until they move.
            const SizedBox(height: 8),
            info(
              'Your fare of ${_rupees(_myCounterAmount > 0 ? _myCounterAmount : _sentAmount)} was sent. Waiting for $ownerLabel to respond.',
            ),
          ] else ...[
            const SizedBox(height: 12),
            if (canCounter)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.busy || widget.onReject == null
                          ? null
                          : widget.onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.dangerEmphasis,
                        side: BorderSide(color: context.colors.line),
                        minimumSize: const Size.fromHeight(
                          AppSpace.buttonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        shape: buttonShape,
                      ),
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.busy ? null : _openNegotiate,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.brand,
                        side: const BorderSide(color: AppColors.brand),
                        minimumSize: const Size.fromHeight(
                          AppSpace.buttonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        shape: buttonShape,
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Change Fare', maxLines: 1),
                      ),
                    ),
                  ),
                ],
              ),
            if (canCounter) const SizedBox(height: 8),
            Row(
              children: [
                if (!canCounter) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.busy || widget.onReject == null
                          ? null
                          : widget.onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.dangerEmphasis,
                        side: BorderSide(color: context.colors.line),
                        minimumSize: const Size.fromHeight(
                          AppSpace.buttonHeight,
                        ),
                        shape: buttonShape,
                      ),
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  flex: canCounter ? 1 : 2,
                  child: FilledButton(
                    onPressed: widget.busy || widget.onAccept == null
                        ? null
                        : () {
                            HapticFeedback.mediumImpact();
                            widget.onAccept!();
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brand,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
                      shape: buttonShape,
                    ),
                    child: widget.busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            request.isCountered && !isConfirmTurn
                                ? 'Accept $amount'
                                : 'Confirm $amount',
                          ),
                  ),
                ),
              ],
            ),
            if (request.noNegotiation) ...[
              const SizedBox(height: 8),
              Text(
                request.isAdminAssigned
                    ? l10n.findTruckFixedPriceAdminAssigned
                    : l10n.findTruckFixedPriceBrokerAgreed,
                textAlign: TextAlign.center,
                style: AppType.caption(
                  context,
                ).copyWith(color: context.colors.textSecondary),
              ),
            ],
          ],
          if (widget.errorText != null && widget.errorText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              widget.errorText!,
              textAlign: TextAlign.center,
              style: AppType.label(
                context,
              ).copyWith(color: context.colors.dangerEmphasis),
            ),
          ],
          if (request.offerHistory.length > 1) ...[
            const SizedBox(height: 4),
            InkWell(
              onTap: () => setState(() => _historyOpen = !_historyOpen),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Price history (${request.offerHistory.length})',
                      style: AppType.label(
                        context,
                      ).copyWith(color: context.colors.textSecondary),
                    ),
                    AnimatedRotation(
                      turns: _historyOpen ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        LucideIcons.chevron_down,
                        size: 14,
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_historyOpen)
              ...request.offerHistory.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.displayByWith(l10n),
                          style: AppType.body(context),
                        ),
                      ),
                      Text(
                        '₹${entry.amount.toStringAsFixed(entry.amount % 1 == 0 ? 0 : 2)}',
                        style: AppType.label(context),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Every live driver offer as its own negotiable card, stacked in a list
/// (best offer first) so the client can compare prices at a glance.
class _FindTruckOffersPager extends StatelessWidget {
  const _FindTruckOffersPager({
    required this.requests,
    required this.actingId,
    this.onAccept,
    this.onReject,
    this.onCounter,
    this.errorFor,
    this.truckCategory = '',
  });

  final String truckCategory;
  final List<ClientBookingOffer> requests;
  final String? actingId;
  final ValueChanged<ClientBookingOffer>? onAccept;
  final ValueChanged<ClientBookingOffer>? onReject;
  final Future<bool> Function(ClientBookingOffer request, double amount)?
  onCounter;
  final String? Function(String id)? errorFor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < requests.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.gap),
          _FindTruckOfferCard(
            key: ValueKey(requests[i].id),
            request: requests[i],
            busy: actingId == requests[i].id,
            errorText: errorFor?.call(requests[i].id),
            onAccept: onAccept == null ? null : () => onAccept!(requests[i]),
            onReject: onReject == null ? null : () => onReject!(requests[i]),
            onCounter: onCounter,
            truckCategory: truckCategory,
          ),
        ],
      ],
    );
  }
}

/// Bottom sheet for the live driver offers: a searching card until owners
/// respond, then the offer list. The cross button leaves the search.
class _FindTruckOffersSheet extends StatelessWidget {
  const _FindTruckOffersSheet({
    required this.requests,
    required this.totalCount,
    required this.actingId,
    this.onAccept,
    this.onReject,
    this.onCounter,
    this.errorFor,
    this.onClose,
    this.onKeepSearching,
    this.searchingAgain = false,
    this.offersError = false,
    this.onRetryOffers,
    this.truckCategory = '',
  });

  final String truckCategory;
  final List<ClientBookingOffer> requests;
  final int totalCount;
  final String? actingId;
  final ValueChanged<ClientBookingOffer>? onAccept;
  final ValueChanged<ClientBookingOffer>? onReject;
  final Future<bool> Function(ClientBookingOffer request, double amount)?
  onCounter;
  final String? Function(String id)? errorFor;
  // Cross button AND Go Back both leave the search for Choose Trucks.
  final VoidCallback? onClose;
  // Re-notifies drivers without leaving the dialog.
  final VoidCallback? onKeepSearching;
  final bool searchingAgain;
  final bool offersError;
  final VoidCallback? onRetryOffers;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final live =
        requests
            .where((request) => request.normalizedStatus != 'declined')
            .toList()
          ..sort((a, b) => b.negotiationRank.compareTo(a.negotiationRank));
    final media = MediaQuery.of(context);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
    );

    final Widget body;
    if (live.isNotEmpty) {
      body = _FindTruckOffersPager(
        requests: live,
        actingId: actingId,
        onAccept: onAccept,
        onReject: onReject,
        onCounter: onCounter,
        errorFor: errorFor,
        truckCategory: truckCategory,
      );
    } else if (totalCount == 0) {
      // Search just started — no rows yet. Offers slide in here the moment
      // drivers respond.
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.colors.fillSubtle,
              borderRadius: BorderRadius.circular(AppSpace.cardRadius),
            ),
            child: Column(
              children: [
                _TruckOnRoadAnimation(category: truckCategory),
                const SizedBox(height: 14),
                Text(
                  l10n.truckSearchFindingNearby,
                  textAlign: TextAlign.center,
                  style: AppType.title(context),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.truckSearchNotifyingDrivers,
                  textAlign: TextAlign.center,
                  style: AppType.body(context),
                ),
                if (offersError) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: onRetryOffers,
                    child: Text(l10n.truckSearchRetry),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.gap),
          OutlinedButton(
            onPressed: onClose ?? () => Navigator.of(context).maybePop(),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.colors.dangerEmphasis,
              side: BorderSide(color: context.colors.line),
              minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
              shape: buttonShape,
            ),
            child: Text(l10n.truckSearchCancel),
          ),
        ],
      );
    } else {
      // Every driver declined: stay in the same sheet with a way out —
      // keep waiting on a rebroadcast, or go back to Choose Trucks.
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.colors.fillSubtle,
              borderRadius: BorderRadius.circular(AppSpace.cardRadius),
            ),
            child: Column(
              children: [
                if (truckCategory.isNotEmpty)
                  Opacity(
                    opacity: 0.5,
                    child: TruckArt(
                      category: truckCategory,
                      width: 120,
                      height: 72,
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  l10n.truckSearchNoDriverAccepted,
                  textAlign: TextAlign.center,
                  style: AppType.title(context),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.truckSearchAllDeclinedHint,
                  textAlign: TextAlign.center,
                  style: AppType.body(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.gap),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onClose,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
                    shape: buttonShape,
                  ),
                  child: Text(l10n.truckSearchGoBack),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: searchingAgain ? null : onKeepSearching,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
                    shape: buttonShape,
                  ),
                  child: Text(
                    searchingAgain
                        ? l10n.truckSearchSearching
                        : l10n.truckSearchKeepSearching,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.88),
      child: Material(
        color: context.colors.canvas,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpace.sheetRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.line,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          live.isEmpty
                              ? l10n.truckSearchFindingDrivers
                              : l10n.truckSearchDriverOffers(live.length),
                          style: AppType.screenTitle(context),
                        ),
                        if (live.isNotEmpty)
                          Text(
                            'Accept a price or offer your own',
                            style: AppType.body(context),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.truckSearchCloseTooltip,
                    onPressed:
                        onClose ?? () => Navigator.of(context).maybePop(),
                    icon: Icon(
                      LucideIcons.x,
                      size: 20,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  AppSpace.page,
                  4,
                  AppSpace.page,
                  // Sits right above the Android system buttons — the
                  // padding equals the device's own nav inset.
                  AppSpace.page + media.padding.bottom,
                ),
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Looping "truck driving down the road" scene shown while lorry owners are
/// being notified. The truck stays put and gently bounces; lane markings,
/// trees, buildings and clouds scroll past at different speeds (parallax)
/// so it reads as driving. Static when the OS asks for reduced motion.
class _TruckOnRoadAnimation extends StatefulWidget {
  const _TruckOnRoadAnimation({required this.category});

  final String category;

  @override
  State<_TruckOnRoadAnimation> createState() => _TruckOnRoadAnimationState();
}

class _TruckOnRoadAnimationState extends State<_TruckOnRoadAnimation>
    with SingleTickerProviderStateMixin {
  static const double _height = 150;
  static const double _truckWidth = 132;
  static const double _truckHeight = 80;

  final ValueNotifier<double> _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker((elapsed) {
    _time.value = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion && _ticker.isActive) {
      _ticker.stop();
    } else if (!reduceMotion && !_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category.isNotEmpty ? widget.category : 'tata_ace';
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpace.cardRadius - 4),
      child: SizedBox(
        height: _height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final truckLeft = (constraints.maxWidth - _truckWidth) / 2;
            return Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _RoadScenePainter(
                    time: _time,
                    sky: context.colors.brandFill,
                    scenery: AppColors.brand,
                    truckLeft: truckLeft,
                  ),
                ),
                ValueListenableBuilder<double>(
                  valueListenable: _time,
                  builder: (context, t, child) {
                    // Small suspension bounce plus a slow forward/back drift.
                    final bob = sin(t * 2 * pi * 2.6) * 1.4;
                    final drift = sin(t * 2 * pi * 0.25) * 6;
                    return Positioned(
                      left: truckLeft + drift,
                      bottom: 10 + bob,
                      width: _truckWidth,
                      height: _truckHeight,
                      child: child!,
                    );
                  },
                  child: TruckArt(
                    category: category,
                    width: _truckWidth,
                    height: _truckHeight,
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

class _RoadScenePainter extends CustomPainter {
  _RoadScenePainter({
    required this.time,
    required this.sky,
    required this.scenery,
    required this.truckLeft,
  }) : super(repaint: time);

  final ValueListenable<double> time;
  final Color sky;
  final Color scenery;
  final double truckLeft;

  static const double _roadHeight = 40;

  /// Offset of a repeating pattern of [period] px moving left at [speed] px/s.
  static double _scroll(double t, double speed, double period) =>
      -((t * speed) % period);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final w = size.width;
    final h = size.height;
    final roadTop = h - _roadHeight;

    // Sky.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, roadTop), [
          sky,
          Color.lerp(sky, Colors.white, 0.6)!,
        ]),
    );

    // Clouds — slowest layer.
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.9);
    const cloudPeriod = 260.0;
    for (
      var x = _scroll(t, 10, cloudPeriod);
      x < w + cloudPeriod;
      x += cloudPeriod
    ) {
      for (final c in const [(40.0, 22.0, 1.0), (170.0, 38.0, 0.75)]) {
        final cx = x + c.$1;
        final cy = c.$2;
        final s = c.$3;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(cx, cy),
            width: 46 * s,
            height: 14 * s,
          ),
          cloudPaint,
        );
        canvas.drawCircle(Offset(cx - 6 * s, cy - 5 * s), 9 * s, cloudPaint);
        canvas.drawCircle(Offset(cx + 8 * s, cy - 4 * s), 7 * s, cloudPaint);
      }
    }

    // Buildings — far layer.
    final buildingPaint = Paint()..color = scenery.withValues(alpha: 0.16);
    final windowPaint = Paint()..color = Colors.white.withValues(alpha: 0.55);
    const buildingPeriod = 230.0;
    const buildings = [
      (0.0, 30.0, 46.0),
      (36.0, 24.0, 64.0),
      (66.0, 34.0, 38.0),
      (118.0, 26.0, 72.0),
      (150.0, 38.0, 50.0),
      (196.0, 22.0, 40.0),
    ];
    for (
      var x = _scroll(t, 22, buildingPeriod);
      x < w + buildingPeriod;
      x += buildingPeriod
    ) {
      for (final b in buildings) {
        final rect = Rect.fromLTWH(
          x + b.$1,
          roadTop - 8 - b.$3,
          b.$2,
          b.$3 + 8,
        );
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            rect,
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
          ),
          buildingPaint,
        );
        for (var wy = rect.top + 7; wy < roadTop - 16; wy += 11) {
          for (var wx = rect.left + 5; wx < rect.right - 7; wx += 9) {
            canvas.drawRect(Rect.fromLTWH(wx, wy, 4, 5), windowPaint);
          }
        }
      }
    }

    // Verge (grass strip) between the skyline and the road.
    canvas.drawRect(
      Rect.fromLTWH(0, roadTop - 8, w, 8),
      Paint()..color = scenery.withValues(alpha: 0.28),
    );

    // Trees — near layer.
    final trunkPaint = Paint()..color = const Color(0xFF8B6B4A);
    final leafPaint = Paint()..color = scenery.withValues(alpha: 0.7);
    const treePeriod = 150.0;
    for (
      var x = _scroll(t, 70, treePeriod);
      x < w + treePeriod;
      x += treePeriod
    ) {
      for (final tree in const [(20.0, 1.0), (92.0, 0.8)]) {
        final tx = x + tree.$1;
        final s = tree.$2;
        canvas.drawRect(
          Rect.fromLTWH(tx - 1.5, roadTop - 8 - 12 * s, 3, 12 * s),
          trunkPaint,
        );
        canvas.drawCircle(Offset(tx, roadTop - 8 - 18 * s), 9 * s, leafPaint);
      }
    }

    // Road with a lighter kerb and moving lane dashes.
    canvas.drawRect(
      Rect.fromLTWH(0, roadTop, w, _roadHeight),
      Paint()..color = const Color(0xFF4B5563),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, roadTop, w, 3),
      Paint()..color = const Color(0xFF9CA3AF),
    );
    final dashPaint = Paint()..color = Colors.white.withValues(alpha: 0.9);
    const dashPeriod = 42.0;
    final laneY = roadTop + _roadHeight / 2 + 4;
    for (
      var x = _scroll(t, 160, dashPeriod);
      x < w + dashPeriod;
      x += dashPeriod
    ) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, laneY, 22, 3),
          const Radius.circular(2),
        ),
        dashPaint,
      );
    }

    // Exhaust puffs drifting back from behind the truck.
    final exhaustX = truckLeft + 10;
    final exhaustY = h - 30;
    for (var i = 0; i < 3; i++) {
      final p = (t * 1.3 + i / 3) % 1;
      canvas.drawCircle(
        Offset(exhaustX - p * 42, exhaustY - p * 14),
        2.5 + p * 6,
        Paint()
          ..color = const Color(0xFF9CA3AF).withValues(alpha: (1 - p) * 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_RoadScenePainter oldDelegate) =>
      oldDelegate.sky != sky ||
      oldDelegate.scenery != scenery ||
      oldDelegate.truckLeft != truckLeft ||
      oldDelegate.time != time;
}
