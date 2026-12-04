part of '../client_flow_widgets.dart';

class _CheckoutChoiceCard extends StatelessWidget {
  const _CheckoutChoiceCard({
    required this.selectedMethod,
    required this.advanceAmount,
    required this.loadingAdvanceAmount,
    required this.allowToBeBilled,
    required this.onSelect,
  });

  final PaymentMethod selectedMethod;
  final double? advanceAmount;
  final bool loadingAdvanceAmount;
  final bool allowToBeBilled;
  final ValueChanged<PaymentMethod> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fullSelected =
        selectedMethod != PaymentMethod.advance &&
        selectedMethod != PaymentMethod.wallet &&
        selectedMethod != PaymentMethod.payLater &&
        selectedMethod != PaymentMethod.toBeBilled;
    final advanceSubtitle = advanceAmount == null
        ? l10n.fetchingAdvanceAmount
        : l10n.advanceAmountNowBalanceOnDelivery(_formatRupees(advanceAmount!));
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: context.colors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          _CheckoutChoiceTile(
            title: l10n.paymentPayNow,
            subtitle: l10n.paymentPayNowSubtitle,
            icon: AppIcons.lock_outline_rounded,
            selected: fullSelected,
            onTap: () => onSelect(PaymentMethod.googlePay),
          ),
          _CheckoutChoiceTile(
            title: l10n.advance,
            subtitle: advanceSubtitle,
            icon: loadingAdvanceAmount
                ? AppIcons.hourglass_top_rounded
                : AppIcons.payments_outlined,
            selected: selectedMethod == PaymentMethod.advance,
            enabled: advanceAmount != null && !loadingAdvanceAmount,
            onTap: () => onSelect(PaymentMethod.advance),
          ),
          _CheckoutChoiceTile(
            title: 'Pay from Wallet',
            subtitle: 'Use your available wallet balance',
            icon: AppIcons.account_balance_wallet_rounded,
            selected: selectedMethod == PaymentMethod.wallet,
            onTap: () => onSelect(PaymentMethod.wallet),
          ),
          _CheckoutChoiceTile(
            title: l10n.toPay,
            subtitle: l10n.toPaySubtitle,
            icon: AppIcons.local_shipping_outlined,
            selected: selectedMethod == PaymentMethod.payLater,
            onTap: () => onSelect(PaymentMethod.payLater),
          ),
          _CheckoutChoiceTile(
            title: l10n.toBeBilled,
            subtitle: allowToBeBilled
                ? l10n.toBeBilledSubtitle
                : l10n.toBeBilledUnavailableSubtitle,
            icon: AppIcons.receipt_long_outlined,
            selected: selectedMethod == PaymentMethod.toBeBilled,
            enabled: allowToBeBilled,
            onTap: () => onSelect(PaymentMethod.toBeBilled),
          ),
        ],
      ),
    );
  }
}

class _BookingCompleteOverlay extends StatelessWidget {
  const _BookingCompleteOverlay();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.20)),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.78, end: 1),
            duration: const Duration(milliseconds: 520),
            curve: Curves.elasticOut,
            builder: (context, scale, child) {
              return Transform.scale(scale: scale, child: child);
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutCubic,
              builder: (context, opacity, child) {
                return Opacity(opacity: opacity, child: child);
              },
              child: Container(
                width: 178,
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                decoration: BoxDecoration(
                  color: context.colors.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppSpace.cardRadius),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.20),
                      blurRadius: 30,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _SuccessBadge(size: 56),
                    const SizedBox(height: 14),
                    Text(
                      l10n.bookingConfirmed,
                      textAlign: TextAlign.center,
                      style: AppType.title(context),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.checkoutOpeningActivity,
                      textAlign: TextAlign.center,
                      style: AppType.body(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckoutChoiceTile extends StatelessWidget {
  const _CheckoutChoiceTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return ListTile(
      onTap: enabled ? onTap : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: Icon(
        icon,
        color: enabled
            ? selected
                  ? accent
                  : context.colors.textSecondary
            : context.colors.textTertiary,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: enabled
              ? context.colors.textPrimary
              : context.colors.textTertiary,
        ),
      ),
      subtitle: Text(subtitle),
      trailing: Icon(
        selected ? AppIcons.radio_button_checked : AppIcons.radio_button_off,
        color: enabled
            ? selected
                  ? accent
                  : context.colors.textTertiary
            : context.colors.textTertiary,
      ),
    );
  }
}

class _LocationLaunchCard extends StatelessWidget {
  const _LocationLaunchCard({
    required this.pickupValue,
    required this.dropValue,
    required this.onPickupTap,
    required this.onDropTap,
  });

  final String pickupValue;
  final String dropValue;
  final VoidCallback onPickupTap;
  final VoidCallback onDropTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: context.colors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onPickupTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: const Color(0xFF38B47A),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          AppIcons.arrow_upward_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                      Container(
                        width: 2,
                        height: 28,
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: context.colors.line,
                          borderRadius: BorderRadius.circular(99),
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
                          pickupValue,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: context.colors.textTertiary,
                                fontSize: 17,
                                fontWeight: FontWeight.w400,
                              ),
                        ),
                        const SizedBox(height: 12),
                        Container(height: 1, color: context.colors.line),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: onDropTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF05252),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      AppIcons.arrow_downward_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      dropValue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: context.colors.textTertiary,
                        fontSize: 17,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pickup / drop card at the top of the booking details step, with the
/// add-stop actions along its bottom edge.
class _WeightStepRouteSummary extends StatelessWidget {
  const _WeightStepRouteSummary({
    required this.pickupAddress,
    required this.dropAddress,
    required this.onEditTap,
    this.actions = const [],
  });

  final String pickupAddress;
  final String dropAddress;
  final VoidCallback onEditTap;
  final List<Widget> actions;

  String _headline(AppLocalizations l10n, String address) {
    final parts = address
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) {
      return l10n.weightStepAddLocation;
    }
    return parts.first;
  }

  String _subtitle(AppLocalizations l10n, String address) {
    final parts = address
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.length <= 1) {
      return address.isEmpty ? l10n.weightStepTapToAddDetails : address;
    }
    return parts.skip(1).join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Widget point(IconData icon, Color color, String address) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 13),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _headline(l10n, address),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.label(context),
              ),
              Text(
                _subtitle(l10n, address),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.body(context),
              ),
            ],
          ),
        ),
      ],
    );

    return _FlowCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      point(
                        AppIcons.arrow_upward_rounded,
                        const Color(0xFF22B573),
                        pickupAddress,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 9.25),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Column(
                            children: [
                              for (var i = 0; i < 3; i++)
                                Container(
                                  width: 1.5,
                                  height: 2.5,
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 1.5,
                                  ),
                                  color: context.colors.textTertiary,
                                ),
                            ],
                          ),
                        ),
                      ),
                      point(
                        AppIcons.arrow_downward_rounded,
                        const Color(0xFFEF4058),
                        dropAddress,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onEditTap,
                  tooltip: l10n.weightStepAddLocation,
                  icon: Icon(
                    AppIcons.edit_rounded,
                    size: 18,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            Divider(height: 1, color: context.colors.divider),
            IntrinsicHeight(
              child: Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0)
                      VerticalDivider(
                        width: 1,
                        indent: 12,
                        endIndent: 12,
                        color: context.colors.divider,
                      ),
                    Expanded(child: actions[i]),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeightStepActionChip extends StatelessWidget {
  const _WeightStepActionChip({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: TextButton.styleFrom(
        foregroundColor: context.colors.brandEmphasis,
        minimumSize: const Size.fromHeight(48),
        textStyle: AppType.label(context),
        shape: const RoundedRectangleBorder(),
      ),
    );
  }
}

class _HeaderScheduleIconButton extends StatelessWidget {
  const _HeaderScheduleIconButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF2FA56E)
                : context.colors.fillSubtle,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? const Color(0xFF2FA56E) : context.colors.line,
            ),
          ),
          child: Icon(
            icon,
            color: selected ? Colors.white : context.colors.textSecondary,
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _SchedulePickerSheet extends StatefulWidget {
  const _SchedulePickerSheet({
    required this.initialDateTime,
    required this.firstDateTime,
    required this.lastDateTime,
  });

  final DateTime initialDateTime;
  final DateTime firstDateTime;
  final DateTime lastDateTime;

  @override
  State<_SchedulePickerSheet> createState() => _SchedulePickerSheetState();
}

class _SchedulePickerSheetState extends State<_SchedulePickerSheet> {
  late DateTime _selectedDate;
  late int _hour;
  late int _minute;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateUtils.dateOnly(widget.initialDateTime);
    _hour = widget.initialDateTime.hour;
    _minute = _roundedMinute(widget.initialDateTime.minute);
    if (_minute == 60) {
      _minute = 0;
      _hour = (_hour + 1) % 24;
    }
  }

  DateTime get _selectedDateTime => DateTime(
    _selectedDate.year,
    _selectedDate.month,
    _selectedDate.day,
    _hour,
    _minute,
  );

  int get _displayHour {
    final hour = _hour % 12;
    return hour == 0 ? 12 : hour;
  }

  bool get _isPm => _hour >= 12;

  bool get _isValid => _selectedDateTime.isAfter(widget.firstDateTime);

  static int _roundedMinute(int minute) {
    final rounded = ((minute + 14) ~/ 15) * 15;
    return rounded;
  }

  void _changeHour(int delta) {
    setState(() {
      _hour = (_hour + delta) % 24;
      if (_hour < 0) _hour += 24;
    });
  }

  void _changeMinute(int delta) {
    setState(() {
      final next = _minute + delta;
      if (next >= 60) {
        _minute = 0;
        _hour = (_hour + 1) % 24;
      } else if (next < 0) {
        _minute = 45;
        _hour = (_hour - 1) % 24;
        if (_hour < 0) _hour += 24;
      } else {
        _minute = next;
      }
    });
  }

  void _setMeridiem(bool pm) {
    setState(() {
      if (pm && _hour < 12) {
        _hour += 12;
      } else if (!pm && _hour >= 12) {
        _hour -= 12;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final firstDate = DateUtils.dateOnly(widget.firstDateTime);
    final lastDate = DateUtils.dateOnly(widget.lastDateTime);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.colors.surfaceElevated,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 34,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.checkoutBookLater,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: context.colors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: context.colors.fillSubtle,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            AppIcons.close_rounded,
                            color: context.colors.textSecondary,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _formatSchedulePreview(
                    AppLocalizations.of(context)!,
                    _selectedDateTime,
                  ),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.colors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Theme(
                  data: Theme.of(context).copyWith(
                    colorScheme: Theme.of(context).colorScheme.copyWith(
                      primary: const Color(0xFF2FA56E),
                      onPrimary: Colors.white,
                      surface: context.colors.surfaceElevated,
                      onSurface: context.colors.textPrimary,
                    ),
                  ),
                  child: CalendarDatePicker(
                    initialDate: _selectedDate,
                    firstDate: firstDate,
                    lastDate: lastDate,
                    currentDate: DateTime.now(),
                    onDateChanged: (date) {
                      setState(() {
                        _selectedDate = DateUtils.dateOnly(date);
                      });
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.colors.brandFill,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: context.colors.brandBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _TimeStepper(
                          label: AppLocalizations.of(context)!.hour,
                          value: _displayHour.toString().padLeft(2, '0'),
                          onDecrease: () => _changeHour(-1),
                          onIncrease: () => _changeHour(1),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TimeStepper(
                          label: AppLocalizations.of(context)!.minute,
                          value: _minute.toString().padLeft(2, '0'),
                          onDecrease: () => _changeMinute(-15),
                          onIncrease: () => _changeMinute(15),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _MeridiemToggle(isPm: _isPm, onChanged: _setMeridiem),
                    ],
                  ),
                ),
                if (!_isValid) ...[
                  const SizedBox(height: 8),
                  Text(
                    AppLocalizations.of(context)!.chooseFuturePickupTime,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFE23A4B),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isValid
                        ? () => Navigator.of(context).pop(_selectedDateTime)
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2FA56E),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                    child: Text(AppLocalizations.of(context)!.setTime),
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

class _TimeStepper extends StatelessWidget {
  const _TimeStepper({
    required this.label,
    required this.value,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String label;
  final String value;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: context.colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _RoundIconButton(icon: AppIcons.remove_rounded, onTap: onDecrease),
            const SizedBox(width: 4),
            SizedBox(
              width: 30,
              child: Text(
                value,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: context.colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 4),
            _RoundIconButton(icon: AppIcons.add_rounded, onTap: onIncrease),
          ],
        ),
      ],
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: context.colors.surface,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 17, color: const Color(0xFF2FA56E)),
      ),
    );
  }
}

class _MeridiemToggle extends StatelessWidget {
  const _MeridiemToggle({required this.isPm, required this.onChanged});

  final bool isPm;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.colors.surfaceElevated,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Column(
        children: [
          _MeridiemButton(
            label: 'AM',
            selected: !isPm,
            onTap: () => onChanged(false),
          ),
          const SizedBox(height: 4),
          _MeridiemButton(
            label: 'PM',
            selected: isPm,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _MeridiemButton extends StatelessWidget {
  const _MeridiemButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2FA56E) : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: selected ? Colors.white : context.colors.textSecondary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

String _formatSchedulePreview(AppLocalizations l10n, DateTime value) {
  final months = <String>[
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
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final minute = value.minute.toString().padLeft(2, '0');
  final suffix = value.hour >= 12 ? l10n.timePeriodPm : l10n.timePeriodAm;
  return '${value.day} ${months[value.month - 1]}, $hour:$minute $suffix';
}

class _WeightChip extends StatelessWidget {
  const _WeightChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      labelStyle: AppType.label(context).copyWith(
        color: selected
            ? context.colors.brandEmphasis
            : context.colors.textPrimary,
      ),
      selectedColor: context.colors.brandFill,
      backgroundColor: context.colors.surface,
      side: BorderSide(color: selected ? AppColors.brand : context.colors.line),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
      ),
    );
  }
}

/// Animated round check used on the booking-done screens.
class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge({this.icon = AppIcons.check_rounded, this.size = 64});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        width: size + 16,
        height: size + 16,
        decoration: BoxDecoration(
          color: context.colors.brandFill,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: AppColors.brand,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: size * 0.56),
        ),
      ),
    );
  }
}

/// Booking number row with a copy button.
class _BookingNumberRow extends StatelessWidget {
  const _BookingNumberRow({required this.bookingReference});

  final String? bookingReference;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ref = bookingReference?.trim() ?? '';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Booking number', style: AppType.body(context)),
              const SizedBox(height: 2),
              Text(
                ref.isEmpty ? l10n.bookingNumberPending : '#$ref',
                style: AppType.title(context),
              ),
            ],
          ),
        ),
        if (ref.isNotEmpty)
          IconButton(
            tooltip: 'Copy',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: ref));
              HapticFeedback.selectionClick();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Booking number copied')),
              );
            },
            icon: Icon(
              LucideIcons.copy,
              size: 18,
              color: context.colors.textSecondary,
            ),
          ),
      ],
    );
  }
}

/// Shared body for the booking-done screens: badge, title, message, a
/// summary card, and Track / Home buttons pinned at the bottom.
class _BookingDoneLayout extends StatelessWidget {
  const _BookingDoneLayout({
    required this.badge,
    required this.title,
    required this.message,
    required this.card,
    required this.onTrack,
    required this.onHome,
  });

  final Widget badge;
  final String title;
  final String message;
  final Widget card;
  final VoidCallback onTrack;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        24,
        AppSpace.page,
        AppSpace.page,
      ),
      decoration: BoxDecoration(
        color: context.colors.canvas,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: badge),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppType.display(context),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppType.body(context),
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(AppSpace.cardRadius),
              boxShadow: AppSpace.cardShadow,
            ),
            child: card,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              onTrack();
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brand,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
              ),
              textStyle: AppType.button(context),
            ),
            child: Text(l10n.trackBooking),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onHome,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.brand,
              minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
              textStyle: AppType.title(context),
            ),
            child: Text(l10n.goToHome),
          ),
        ],
      ),
    );
  }
}

class _BookingSuccessCard extends StatelessWidget {
  const _BookingSuccessCard({
    required this.bookingReference,
    required this.onTrack,
    required this.onHome,
    this.title,
    this.message,
    this.truckCategory = '',
    this.truckLabel = '',
    this.from = '',
    this.to = '',
  });

  final String? bookingReference;
  final VoidCallback onTrack;
  final VoidCallback onHome;
  final String? title;
  final String? message;
  final String truckCategory;
  final String truckLabel;
  final String from;
  final String to;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _BookingDoneLayout(
      badge: const _SuccessBadge(),
      title: title ?? l10n.bookingConfirmed,
      message: message ?? l10n.bookingPlacedSuccessfully,
      onTrack: onTrack,
      onHome: onHome,
      card: Padding(
        padding: const EdgeInsets.all(AppSpace.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (truckCategory.isNotEmpty) ...[
              Row(
                children: [
                  TruckArt(category: truckCategory, width: 72, height: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      truckLabel.isNotEmpty ? truckLabel : truckCategory,
                      style: AppType.title(context),
                    ),
                  ),
                ],
              ),
              Divider(height: 24, color: context.colors.line),
            ],
            _BookingNumberRow(bookingReference: bookingReference),
            if (from.isNotEmpty || to.isNotEmpty) ...[
              Divider(height: 24, color: context.colors.line),
              _ScheduledRouteCard(from: from, to: to),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScheduledBookingDoneCard extends StatelessWidget {
  const _ScheduledBookingDoneCard({
    required this.bookingReference,
    required this.scheduledDate,
    required this.from,
    required this.to,
    required this.onTrack,
    required this.onHome,
    this.truckCategory = '',
  });

  final String? bookingReference;
  final DateTime? scheduledDate;
  final String from;
  final String to;
  final VoidCallback onTrack;
  final VoidCallback onHome;
  final String truckCategory;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheduled = scheduledDate;
    final dateLabel = scheduled == null
        ? l10n.chooseFuturePickupTime
        : _scheduledDateLabel(scheduled);
    final timeLabel = scheduled == null ? '' : _scheduledTimeLabel(scheduled);

    return _BookingDoneLayout(
      badge: const _SuccessBadge(icon: AppIcons.event_available_rounded),
      title: l10n.bookingScheduled,
      message: l10n.bookingScheduledNotifyMessage,
      onTrack: onTrack,
      onHome: onHome,
      card: Padding(
        padding: const EdgeInsets.all(AppSpace.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (truckCategory.isNotEmpty) ...[
                  TruckArt(category: truckCategory, width: 64, height: 40),
                  const SizedBox(width: 12),
                ] else ...[
                  Icon(
                    AppIcons.schedule_rounded,
                    size: 20,
                    color: context.colors.textSecondary,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pickup on', style: AppType.body(context)),
                      const SizedBox(height: 2),
                      Text(
                        timeLabel.isEmpty
                            ? dateLabel
                            : '$dateLabel · $timeLabel',
                        style: AppType.title(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Divider(height: 24, color: context.colors.line),
            _ScheduledRouteCard(from: from, to: to),
            Divider(height: 24, color: context.colors.line),
            _BookingNumberRow(bookingReference: bookingReference),
          ],
        ),
      ),
    );
  }
}

class _ScheduledRouteCard extends StatelessWidget {
  const _ScheduledRouteCard({required this.from, required this.to});

  final String from;
  final String to;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ReviewStopRow(
          color: const Color(0xFF16A34A),
          icon: AppIcons.arrow_upward_rounded,
          text: from.isEmpty ? 'Pickup' : from,
        ),
        Padding(
          padding: const EdgeInsets.only(left: 9),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(width: 2, height: 14, color: context.colors.line),
          ),
        ),
        _ReviewStopRow(
          color: const Color(0xFFEF4444),
          icon: AppIcons.arrow_downward_rounded,
          text: to.isEmpty ? 'Drop' : to,
        ),
      ],
    );
  }
}

String _scheduledDateLabel(DateTime value) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${value.day.toString().padLeft(2, '0')} ${months[value.month - 1]} ${value.year}';
}

String _scheduledTimeLabel(DateTime value) {
  final hour12 = value.hour == 0
      ? 12
      : value.hour > 12
      ? value.hour - 12
      : value.hour;
  final minute = value.minute.toString().padLeft(2, '0');
  final period = value.hour >= 12 ? 'PM' : 'AM';
  return '$hour12:$minute $period';
}

class _BookingWaitingCard extends StatelessWidget {
  const _BookingWaitingCard({
    required this.bookingReference,
    required this.driverRequest,
    required this.requestCount,
    required this.declinedCount,
    required this.searchRadiusKm,
    this.showActions = true,
    required this.onTrack,
    required this.onHome,
  });

  final String? bookingReference;
  final ClientBookingOffer? driverRequest;
  final int requestCount;
  final int declinedCount;
  final double searchRadiusKm;
  final bool showActions;
  final VoidCallback onTrack;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final request = driverRequest;
    final actionable = request?.isActionableByClient == true;
    final waitingForDriverConfirmation =
        request?.isWaitingForCounterpartyConfirmation == true;
    final activeCount = (requestCount - declinedCount).clamp(0, requestCount);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FBF9),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: context.colors.brandBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: context.colors.brandFill,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2FA56E).withValues(alpha: 0.16),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: const [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: CircularProgressIndicator(
                    strokeWidth: 4,
                    color: Color(0xFF2FA56E),
                  ),
                ),
                Icon(
                  AppIcons.local_shipping_rounded,
                  color: Color(0xFF2FA56E),
                  size: 34,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            actionable
                ? l10n.driverOfferReceived
                : waitingForDriverConfirmation
                ? l10n.confirmingWithDriver
                : l10n.findingNearbyTrucks,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: context.colors.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            actionable
                ? l10n.driverOfferReceivedSubtitle
                : waitingForDriverConfirmation
                ? l10n.confirmingWithDriverSubtitle
                : requestCount > 0
                ? l10n.driversNotifiedRadius(searchRadiusKm.round())
                : l10n.bookingLiveNotifyingDrivers(searchRadiusKm.round()),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: context.colors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Text(
            bookingReference == null || bookingReference!.isEmpty
                ? l10n.bookingNumberPending
                : l10n.bookingNumberValue(bookingReference!),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: context.colors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (request != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: context.colors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request.brokerName.isNotEmpty
                        ? request.brokerName
                        : l10n.driverResponse,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    waitingForDriverConfirmation
                        ? l10n.waitingForDriverAcceptance
                        : request.isCountered
                        ? l10n.fareChangeAmount(request.amountText)
                        : request.driverTimedOut
                        ? l10n.driverResponseTimedOut
                        : l10n.latestAmount(request.amountText),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.colors.brandBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  AppIcons.radar_rounded,
                  color: Color(0xFF2FA56E),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    requestCount == 0
                        ? l10n.searchingLive
                        : l10n.activeRequestsNearby(activeCount),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.colors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (declinedCount > 0)
                  Text(
                    l10n.declinedCount(declinedCount),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.colors.textTertiary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          if (showActions) ...[
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: onTrack,
                    child: Text(l10n.openTracking),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: onHome,
                    child: Text(l10n.goToHome),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

double _parsePrice(String value) {
  final digits = value.replaceAll(RegExp(r'[^0-9.]'), '');
  return double.tryParse(digits) ?? 0;
}

double _priceValue(String value) {
  if (_parsePrice(value) <= 0) {
    return 0;
  }
  return _parsePrice(value);
}

String _priceInputText(String value) {
  final parsed = _parsePrice(value);
  if (parsed <= 0) {
    return '';
  }
  return parsed.toStringAsFixed(parsed % 1 == 0 ? 0 : 2);
}

double _readDistanceValue(Object? data, Map<String, dynamic> fallback) {
  final value = _readDoubleValue(data, fallback, const ['distance']);
  return value ?? 0;
}

double? _readDoubleValue(
  Object? data,
  Map<String, dynamic> fallback,
  List<String> keys,
) {
  final candidates = <Object?>[];
  if (data is Map<String, dynamic>) {
    for (final key in keys) {
      candidates.add(data[key]);
    }
  }
  for (final key in keys) {
    candidates.add(fallback[key]);
  }

  for (final candidate in candidates) {
    if (candidate == null) continue;
    final parsed = double.tryParse(candidate.toString());
    if (parsed != null) return parsed;
  }
  return null;
}

double _readMoneyValue(Object? data, Map<String, dynamic> fallback) {
  return _readDoubleValue(data, fallback, const [
        'estimated_amount',
        'estimatedAmount',
        'amount',
        'total',
        'total_amount',
        'totalAmount',
        'fare',
        'price',
        'value',
        'quoted_price',
        'quotedPrice',
      ]) ??
      0;
}

int? _readIntValue(
  Object? data,
  Map<String, dynamic> fallback,
  List<String> keys,
) {
  final candidates = <Object?>[];
  if (data is Map<String, dynamic>) {
    for (final key in keys) {
      candidates.add(data[key]);
    }
  }
  for (final key in keys) {
    candidates.add(fallback[key]);
  }

  for (final candidate in candidates) {
    if (candidate == null) continue;
    final parsed = int.tryParse(candidate.toString());
    if (parsed != null) return parsed;
  }
  return null;
}

DateTime? _readDateTimeValue(
  Object? data,
  Map<String, dynamic> fallback,
  List<String> keys,
) {
  final candidates = <Object?>[];
  if (data is Map<String, dynamic>) {
    for (final key in keys) {
      candidates.add(data[key]);
    }
  }
  for (final key in keys) {
    candidates.add(fallback[key]);
  }

  for (final candidate in candidates) {
    if (candidate is DateTime) return candidate;
    final parsed = DateTime.tryParse(candidate?.toString().trim() ?? '');
    if (parsed != null) return parsed;
  }
  return null;
}

String _displayPriceLabel(AppLocalizations l10n, String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? l10n.loading : trimmed;
}

double? _readBookingCoordinate(Map<String, dynamic> raw, List<String> keys) {
  for (final key in keys) {
    final value = raw[key];
    if (value == null) continue;
    final parsed = double.tryParse(value.toString());
    if (parsed != null) return parsed;
  }
  return null;
}

String _extractBookingNumber(Map<String, dynamic> json) {
  final data = json['data'];
  if (data is Map<String, dynamic>) {
    final booking = data['booking'];
    if (booking is Map<String, dynamic>) {
      for (final key in [
        'booking_number',
        'bookingNumber',
        'booking_no',
        'bookingNo',
        'booking_ref',
        'booking_reference',
        'reference',
        'tracking_number',
      ]) {
        final value = booking[key]?.toString().trim();
        if (value != null && value.isNotEmpty) return value;
      }
    }
    for (final key in [
      'booking_number',
      'bookingNumber',
      'booking_no',
      'bookingNo',
      'booking_ref',
      'booking_reference',
      'reference',
      'id',
      'tracking_number',
    ]) {
      final value = data[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
  }
  for (final key in [
    'booking_number',
    'bookingNumber',
    'booking_no',
    'bookingNo',
    'booking_ref',
    'booking_reference',
    'reference',
    'id',
    'tracking_number',
  ]) {
    final value = json[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return '';
}

String _extractBookingId(Map<String, dynamic> json) {
  final data = json['data'];
  if (data is Map<String, dynamic>) {
    for (final key in const ['booking_id', 'bookingId', 'id', 'uuid']) {
      final value = data[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    final booking = data['booking'];
    if (booking is Map<String, dynamic>) {
      for (final key in const ['booking_id', 'bookingId', 'id', 'uuid']) {
        final value = booking[key]?.toString().trim();
        if (value != null && value.isNotEmpty) return value;
      }
    }
  }
  for (final key in const ['booking_id', 'bookingId', 'id', 'uuid']) {
    final value = json[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return '';
}

ClientBookingOffer? _extractDriverRequest(Map<String, dynamic> json) {
  final data = json['data'];
  final root = data is Map<String, dynamic> ? data : json;

  final candidates = <Object?>[
    root['request'],
    root['driverRequest'],
    root['driver_request'],
    root['item'],
    root,
  ];

  for (final candidate in candidates) {
    if (candidate is Map<String, dynamic>) {
      if (candidate.containsKey('id') || candidate.containsKey('status')) {
        return ClientBookingOffer.fromJson(candidate);
      }
    } else if (candidate is Map) {
      final map = candidate.cast<String, dynamic>();
      if (map.containsKey('id') || map.containsKey('status')) {
        return ClientBookingOffer.fromJson(map);
      }
    }
  }

  return null;
}

Map<String, dynamic>? _payloadAsMapLoose(Object? payload) {
  if (payload is Map<String, dynamic>) {
    return payload;
  }
  if (payload is Map) {
    return payload.cast<String, dynamic>();
  }
  return null;
}

List<ClientBookingOffer> _driverRequestsFromResponse(
  Map<String, dynamic> response,
) {
  final data = _payloadAsMapLoose(response['data']);
  final roots = <Object?>[
    data?['requests'],
    data?['driverRequests'],
    data?['driver_requests'],
    data?['items'],
    data?['results'],
    data,
    response['requests'],
    response['driverRequests'],
    response['driver_requests'],
    response,
  ];

  for (final root in roots) {
    if (root is List) {
      return root
          .whereType<Object>()
          .map(_payloadAsMapLoose)
          .whereType<Map<String, dynamic>>()
          .where((item) => item.containsKey('id') || item.containsKey('status'))
          .map(ClientBookingOffer.fromJson)
          .toList();
    }
  }

  final single = _extractDriverRequest(response);
  return single == null ? const [] : [single];
}

class _BookingSummaryCard extends StatelessWidget {
  const _BookingSummaryCard({
    required this.pickupTitle,
    this.distanceText,
    this.amountText,
    this.dropValue,
  });

  final String pickupTitle;
  final String? distanceText;
  final String? amountText;
  final String? dropValue;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.colors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 2),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF2FA56E),
                    shape: BoxShape.circle,
                  ),
                ),
                Container(
                  width: 2,
                  height: 36,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: context.colors.line,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Container(
                  width: 2,
                  height: 16,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: context.colors.line,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE23A4B),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: context.colors.fillSubtle,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pickupTitle,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: context.colors.textPrimary,
                            ),
                      ),
                      if (distanceText != null && distanceText!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          distanceText!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: context.colors.textSecondary,
                                fontSize: 11,
                              ),
                        ),
                      ],
                      if (amountText != null && amountText!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          amountText!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: context.colors.infoEmphasis,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: context.colors.fillSubtle,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          dropValue ?? l10n.checkoutWhereIsYourDrop,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: context.colors.textPrimary,
                                fontSize: 13,
                              ),
                        ),
                      ),
                    ],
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

/// 36px rounded square holding a card's leading icon (details step cards).
class _DetailsIcon extends StatelessWidget {
  const _DetailsIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: context.colors.brandFill,
        borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
      ),
      child: Icon(icon, size: 20, color: AppColors.brand),
    );
  }
}

/// Small outlined action ("Add GSTIN", "Edit") on the right of a card.
class _OutlineSmallButton extends StatelessWidget {
  const _OutlineSmallButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brand,
          side: const BorderSide(color: AppColors.brand),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
          ),
          textStyle: AppType.label(context),
        ),
        child: Text(label),
      ),
    );
  }
}

/// Section heading above a group of cards on the details step.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(text, style: AppType.title(context)),
    );
  }
}

/// Bottom sheet frame used by the goods and GST sheets: grabber, title with
/// close, scrollable body and a full-width primary button above the keyboard.
class _DetailsSheet extends StatelessWidget {
  const _DetailsSheet({
    required this.title,
    required this.buttonLabel,
    required this.onConfirm,
    required this.child,
  });

  final String title;
  final String buttonLabel;
  final VoidCallback onConfirm;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Material(
        color: context.colors.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpace.sheetRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.88),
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
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(title, style: AppType.screenTitle(context)),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: Icon(
                        AppIcons.close_rounded,
                        size: 24,
                        color: context.colors.textPrimary,
                      ),
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).closeButtonLabel,
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.page,
                    4,
                    AppSpace.page,
                    16,
                  ),
                  child: child,
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.page,
                  8,
                  AppSpace.page,
                  12 +
                      (media.viewInsets.bottom > 0
                          ? 0
                          : media.viewPadding.bottom),
                ),
                child: SizedBox(
                  height: AppSpace.buttonHeight,
                  child: FilledButton(
                    onPressed: onConfirm,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brand,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppSpace.buttonRadius,
                        ),
                      ),
                      textStyle: AppType.button(context),
                    ),
                    child: Text(buttonLabel),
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

/// Radio-style option row ("I pay" / "Receiver pays").
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? context.colors.brandFill : context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        side: BorderSide(
          color: selected ? AppColors.brand : context.colors.line,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.card),
          child: Row(
            children: [
              Icon(
                selected
                    ? AppIcons.radio_button_checked_rounded
                    : AppIcons.radio_button_unchecked_rounded,
                size: 20,
                color: selected ? AppColors.brand : context.colors.textTertiary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppType.title(context)),
                    Text(subtitle, style: AppType.body(context)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentOptionData {
  const _PaymentOptionData({
    required this.method,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.enabled,
  });

  final PaymentMethod method;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool enabled;
}

/// One row in the "Choose payment method" sheet.
class _PaymentOptionRow extends StatelessWidget {
  const _PaymentOptionRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _PaymentOptionData option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: option.enabled ? 1 : 0.45,
      child: InkWell(
        onTap: option.enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.page,
            vertical: 12,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: context.colors.fillSubtle,
                  borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
                ),
                child: Icon(option.icon, size: 20, color: AppColors.brand),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(option.title, style: AppType.title(context)),
                    Text(option.subtitle, style: AppType.body(context)),
                  ],
                ),
              ),
              Icon(
                selected
                    ? AppIcons.radio_button_checked_rounded
                    : AppIcons.radio_button_unchecked_rounded,
                size: 22,
                color: selected ? AppColors.brand : context.colors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Top card of the review step: truck art + name, a link that folds out
/// the route, and the trip distance in a box on the right.
class _ReviewTruckCard extends StatelessWidget {
  const _ReviewTruckCard({
    required this.truckLabel,
    required this.truckArtKey,
    required this.distanceKm,
    required this.pickup,
    required this.drop,
    required this.showRoute,
    required this.onToggleRoute,
  });

  final String truckLabel;
  final String truckArtKey;
  final double distanceKm;
  final String pickup;
  final String drop;
  final bool showRoute;
  final VoidCallback onToggleRoute;

  @override
  Widget build(BuildContext context) {
    final km = distanceKm > 0
        ? distanceKm.toStringAsFixed(distanceKm % 1 == 0 ? 0 : 1)
        : null;
    return _FlowCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpace.card),
            child: Row(
              children: [
                SizedBox(
                  width: 80,
                  height: 56,
                  child: TruckArt(category: truckArtKey),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        truckLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.screenTitle(
                          context,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      InkWell(
                        onTap: onToggleRoute,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              showRoute
                                  ? 'Hide address details'
                                  : 'View address details',
                              style: AppType.label(
                                context,
                              ).copyWith(color: AppColors.brand),
                            ),
                            Icon(
                              showRoute
                                  ? AppIcons.keyboard_arrow_up_rounded
                                  : AppIcons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.brand,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (km != null)
                  Container(
                    width: 64,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: context.colors.fillSubtle,
                      borderRadius: BorderRadius.circular(
                        AppSpace.buttonRadius,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(km, style: AppType.display(context)),
                        Text('km', style: AppType.body(context)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: showRoute
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      children: [
                        _ReviewStopRow(
                          color: const Color(0xFF16A34A),
                          icon: AppIcons.arrow_upward_rounded,
                          text: pickup,
                        ),
                        const SizedBox(height: 10),
                        _ReviewStopRow(
                          color: const Color(0xFFEF4444),
                          icon: AppIcons.arrow_downward_rounded,
                          text: drop,
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: context.colors.brandFill,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(AppSpace.cardRadius),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  AppIcons.handshake_rounded,
                  size: 16,
                  color: AppColors.brand,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Price agreed with the lorry owner',
                    style: AppType.body(
                      context,
                    ).copyWith(color: context.colors.textPrimary),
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

class _ReviewStopRow extends StatelessWidget {
  const _ReviewStopRow({
    required this.color,
    required this.icon,
    required this.text,
    this.maxLines = 2,
  });

  final Color color;
  final IconData icon;
  final String text;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 13, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: AppType.body(
              context,
            ).copyWith(color: context.colors.textPrimary),
          ),
        ),
      ],
    );
  }
}

/// Label / value row inside a review card ("Goods  Steel · 12 ton").
class _ReviewInfoRow extends StatelessWidget {
  const _ReviewInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.card,
        vertical: 12,
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: context.colors.textSecondary),
          const SizedBox(width: 12),
          Text(label, style: AppType.body(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.label(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// Top of review booking: the truck picked on the previous step, with a
/// way back to change it.
class _SelectedTruckCard extends StatelessWidget {
  const _SelectedTruckCard({
    required this.category,
    required this.title,
    required this.subtitle,
    required this.onChange,
  });

  final String category;
  final String title;
  final String subtitle;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return _FlowCard(
      child: Row(
        children: [
          SizedBox(width: 80, height: 56, child: TruckArt(category: category)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.screenTitle(
                    context,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body(context),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _OutlineSmallButton(label: 'Change', onPressed: onChange),
        ],
      ),
    );
  }
}
