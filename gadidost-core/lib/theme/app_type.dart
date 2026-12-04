import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// Client type scale and spacing, measured from the Porter app on a 366dp
/// wide phone (December 2026) and set in Inter, whose cap height and widths
/// are within ~3% of the font Porter uses.
///
/// Porter only uses three weights (400 / 600 / 700) and four sizes
/// (10 / 12 / 14 / 16, plus 20 for a profile name). Keep new client screens
/// on this scale instead of picking sizes ad hoc.
abstract final class AppType {
  static const String _family = 'Inter';

  /// 20 / bold — profile name, big numbers.
  static TextStyle display(BuildContext c) => _s(c, 20, FontWeight.w700, 1.4);

  /// 16 / semibold — screen titles ("Select Vehicle", "Review Booking").
  static TextStyle screenTitle(BuildContext c) =>
      _s(c, 16, FontWeight.w600, 1.5);

  /// 16 / bold — the selected price, totals.
  static TextStyle price(BuildContext c) => _s(c, 16, FontWeight.w700, 1.5);

  /// 14 / semibold — card titles, section headers, sheet titles, list rows.
  static TextStyle title(BuildContext c) => _s(c, 14, FontWeight.w600, 1.5);

  /// 14 / bold — primary buttons.
  static TextStyle button(BuildContext c) =>
      _s(c, 14, FontWeight.w700, 1.5, color: Colors.white);

  /// 12 / regular — addresses, subtitles, body.
  static TextStyle body(BuildContext c) =>
      _s(c, 12, FontWeight.w400, 1.33, color: c.colors.textSecondary);

  /// 12 / semibold — names, links, small buttons.
  static TextStyle label(BuildContext c) => _s(c, 12, FontWeight.w600, 1.33);

  /// 10 / semibold — bottom-nav labels, tags.
  static TextStyle caption(BuildContext c) => _s(c, 10, FontWeight.w600, 1.2);

  static TextStyle _s(
    BuildContext c,
    double size,
    FontWeight weight,
    double height, {
    Color? color,
  }) => TextStyle(
    fontFamily: _family,
    package: null,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: 0,
    color: color ?? c.colors.textPrimary,
  );
}

/// Spacing and shape values measured from the same screens.
abstract final class AppSpace {
  /// Screen side padding.
  static const double page = 16;

  /// Padding inside a card.
  static const double card = 12;

  /// Gap between stacked cards.
  static const double gap = 12;

  static const double cardRadius = 12;
  static const double buttonRadius = 8;
  static const double sheetRadius = 20;

  /// Primary button height.
  static const double buttonHeight = 48;

  /// Soft card shadow (Porter cards have no border).
  static List<BoxShadow> cardShadow = [
    BoxShadow(
      color: const Color(0xFF101828).withValues(alpha: 0.06),
      blurRadius: 8,
      offset: const Offset(0, 2),
    ),
  ];
}
