import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';

/// Porter-style fare editor: a big rupee amount with − / + steps and a row
/// of suggested amounts. Replaces the old sliders; the caller still owns the
/// min / max bounds, so the negotiation rules stay the same.
class FareEditor extends StatelessWidget {
  const FareEditor({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.enabled = true,
    this.label,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final bool enabled;
  final String? label;

  double get _step {
    if (max <= 1000) return 10;
    if (max <= 10000) return 50;
    return 100;
  }

  double _clamp(double v) => v.clamp(min, max).toDouble();

  String _rupees(double v) {
    final rounded = v.round();
    final digits = rounded.abs().toString();
    // Indian grouping: last three digits, then pairs.
    final buffer = StringBuffer();
    if (digits.length <= 3) {
      buffer.write(digits);
    } else {
      final head = digits.substring(0, digits.length - 3);
      final tail = digits.substring(digits.length - 3);
      for (var i = 0; i < head.length; i++) {
        if (i > 0 && (head.length - i) % 2 == 0) buffer.write(',');
        buffer.write(head[i]);
      }
      buffer.write(',$tail');
    }
    return '₹$buffer';
  }

  List<double> get _suggestions {
    final step = _step;
    final out = <double>[];
    for (final factor in const [0.85, 0.9, 0.95]) {
      final raw = (max * factor / step).round() * step;
      final v = _clamp(raw);
      if (v < max && !out.contains(v)) out.add(v);
    }
    return out;
  }

  void _set(double v) {
    final next = _clamp(v);
    if (next == value) return;
    HapticFeedback.selectionClick();
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final current = _clamp(value);
    final canDown = enabled && current > min;
    final canUp = enabled && current < max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null) ...[
          Text(
            label!,
            textAlign: TextAlign.center,
            style: AppType.body(context),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            _FareStepButton(
              icon: LucideIcons.minus,
              onTap: canDown ? () => _set(current - _step) : null,
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _rupees(current),
                  textAlign: TextAlign.center,
                  style: AppType.display(context).copyWith(fontSize: 32),
                ),
              ),
            ),
            _FareStepButton(
              icon: LucideIcons.plus,
              onTap: canUp ? () => _set(current + _step) : null,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Between ${_rupees(min)} and ${_rupees(max)}',
          textAlign: TextAlign.center,
          style: AppType.caption(
            context,
          ).copyWith(color: context.colors.textTertiary),
        ),
        if (_suggestions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _suggestions)
                _FareChip(
                  label: _rupees(s),
                  selected: s == current,
                  onTap: enabled ? () => _set(s) : null,
                ),
              _FareChip(
                label: _rupees(max),
                selected: current == max,
                onTap: enabled ? () => _set(max) : null,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _FareStepButton extends StatelessWidget {
  const _FareStepButton({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final active = onTap != null;
    return Material(
      color: active ? context.colors.brandFill : context.colors.fillSubtle,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            icon,
            size: 20,
            color: active ? AppColors.brand : context.colors.textTertiary,
          ),
        ),
      ),
    );
  }
}

class _FareChip extends StatelessWidget {
  const _FareChip({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? context.colors.brandFill : context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
        side: BorderSide(
          color: selected ? AppColors.brand : context.colors.line,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: AppType.label(
              context,
            ).copyWith(color: selected ? AppColors.brand : null),
          ),
        ),
      ),
    );
  }
}
