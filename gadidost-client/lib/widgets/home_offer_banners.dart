import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/widgets/truck_art.dart';

/// Swipeable, auto-advancing marketing banners on client home: Part truck
/// and Book later. Each banner is as wide as the page content and keeps its
/// own small looping animation on the right.
class HomeOfferBanners extends StatefulWidget {
  const HomeOfferBanners({
    super.key,
    required this.onPartTruck,
    required this.onBookLater,
  });

  final VoidCallback onPartTruck;
  final VoidCallback onBookLater;

  static const double height = 200;

  @override
  State<HomeOfferBanners> createState() => _HomeOfferBannersState();
}

class _HomeOfferBannersState extends State<HomeOfferBanners>
    with SingleTickerProviderStateMixin {
  static const _gap = 12.0;
  static const _slideDuration = Duration(milliseconds: 4500);
  static const _count = 2;

  final _pageController = PageController();
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: _slideDuration,
  )..addStatusListener(_onProgressStatus);

  int _page = 0;
  bool _dragging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _progress.stop();
    } else if (!_progress.isAnimating && !_dragging) {
      _progress.forward();
    }
  }

  void _onProgressStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(
      (_page + 1) % _count,
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int page) {
    setState(() => _page = page);
    _progress.reset();
    if (!_dragging && !MediaQuery.disableAnimationsOf(context)) {
      _progress.forward();
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _dragging = true;
      _progress.stop();
    } else if (n is ScrollEndNotification && _dragging) {
      _dragging = false;
      if (!MediaQuery.disableAnimationsOf(context)) _progress.forward();
    }
    return false;
  }

  @override
  void dispose() {
    _progress.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = [
      _OfferBanner(
        key: const ValueKey('part'),
        style: _BannerStyle.partTruck,
        tag: 'Part truck',
        title: 'Pay only for the space you use',
        subtitle: 'Share a truck going your way.',
        cta: 'Book part truck',
        active: _page == 0,
        onTap: widget.onPartTruck,
        art: const _PartTruckArt(),
      ),
      _OfferBanner(
        key: const ValueKey('later'),
        style: _BannerStyle.bookLater,
        tag: 'Book later',
        title: 'Schedule now, ship on your time',
        subtitle: "Pick a date and time. We'll be there.",
        cta: 'Schedule pickup',
        active: _page == 1,
        onTap: widget.onBookLater,
        art: const _BookLaterArt(),
      ),
    ];

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Bleed by half a gap each side so every page is exactly the
            // content width and neighbours sit `_gap` apart while swiping.
            final width = constraints.maxWidth + _gap;
            return SizedBox(
              // Extra room below so the coloured shadow isn't clipped.
              height: HomeOfferBanners.height + 16,
              child: OverflowBox(
                minWidth: width,
                maxWidth: width,
                alignment: Alignment.topCenter,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: _onPageChanged,
                    clipBehavior: Clip.hardEdge,
                    children: [
                      for (final banner in banners)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            _gap / 2,
                            0,
                            _gap / 2,
                            16,
                          ),
                          child: banner,
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        _Dots(count: _count, page: _page, progress: _progress),
      ],
    );
  }
}

class _BannerStyle {
  const _BannerStyle({
    required this.start,
    required this.end,
    required this.ink,
  });

  final Color start;
  final Color end;

  /// Text colour on the white button.
  final Color ink;

  static const partTruck = _BannerStyle(
    start: Color(0xFF1E8F57),
    end: Color(0xFF136F3E),
    ink: Color(0xFF136F3E),
  );

  static const bookLater = _BannerStyle(
    start: Color(0xFF2D5BD8),
    end: Color(0xFF172E73),
    ink: Color(0xFF1E40AF),
  );
}

class _OfferBanner extends StatefulWidget {
  const _OfferBanner({
    super.key,
    required this.style,
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.cta,
    required this.active,
    required this.onTap,
    required this.art,
  });

  final _BannerStyle style;
  final String tag;
  final String title;
  final String subtitle;
  final String cta;
  final bool active;
  final VoidCallback onTap;
  final Widget art;

  @override
  State<_OfferBanner> createState() => _OfferBannerState();
}

class _OfferBannerState extends State<_OfferBanner>
    with SingleTickerProviderStateMixin {
  /// Staggered rise-in of the text when this banner comes into view.
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _enter.forward();
  }

  @override
  void didUpdateWidget(covariant _OfferBanner old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _enter.forward(from: 0);
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  Widget _rise(int index, Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final start = index * 0.1;
    final curve = CurvedAnimation(
      parent: _enter,
      curve: Interval(start, start + 0.7, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: curve,
      child: child,
      builder: (context, child) => Opacity(
        opacity: curve.value,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - curve.value)),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    const radius = BorderRadius.all(Radius.circular(20));

    return Semantics(
      button: true,
      label: '${widget.title}. ${widget.cta}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [style.start, style.end],
          ),
          boxShadow: [
            BoxShadow(
              color: style.end.withValues(alpha: 0.35),
              blurRadius: 18,
              offset: const Offset(0, 8),
              spreadRadius: -6,
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              widget.onTap();
            },
            splashColor: Colors.white.withValues(alpha: 0.12),
            highlightColor: Colors.white.withValues(alpha: 0.05),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final artWidth = math.min(128.0, constraints.maxWidth * 0.38);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 18, 4, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _rise(0, _Tag(widget.tag)),
                            const SizedBox(height: 10),
                            _rise(
                              1,
                              Text(
                                widget.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  height: 1.2,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            _rise(
                              2,
                              Text(
                                widget.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.82),
                                  fontSize: 12.5,
                                  height: 1.35,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const Spacer(),
                            _rise(3, _Cta(label: widget.cta, ink: style.ink)),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: artWidth, child: widget.art),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.38)),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.92),
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _Cta extends StatelessWidget {
  const _Cta({required this.label, required this.ink});

  final String label;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.arrow_forward_rounded, size: 15, color: ink),
        ],
      ),
    );
  }
}

/// Pager dots; the current one fills up as the slide timer runs.
class _Dots extends StatelessWidget {
  const _Dots({
    required this.count,
    required this.page,
    required this.progress,
  });

  final int count;
  final int page;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: i == page ? 24 : 6,
            height: 6,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: i == page
                  ? AppColors.brandBorder
                  : const Color(0xFFCBD5E1),
            ),
            child: i == page
                ? AnimatedBuilder(
                    animation: progress,
                    builder: (context, _) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: progress.value,
                      child: const ColoredBox(color: AppColors.brand),
                    ),
                  )
                : null,
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Illustrations
// ---------------------------------------------------------------------------

/// A looping clock for an illustration; stands still when the platform asks
/// for reduced motion.
mixin _LoopingArt<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  Duration get loop;

  late final AnimationController clock = AnimationController(
    vsync: this,
    duration: loop,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      clock.value = 0.5;
      clock.stop();
    } else if (!clock.isAnimating) {
      clock.repeat();
    }
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }
}

/// Two soft rings behind the art, centred past the banner's right edge.
class _Halo extends StatelessWidget {
  const _Halo();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: -50,
      top: 0,
      bottom: 0,
      child: Center(
        child: Container(
          width: 190,
          height: 190,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.10),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
        ),
      ),
    );
  }
}

/// Part truck: the road scrolls under a bobbing truck and three parcels
/// drop in, one after another.
class _PartTruckArt extends StatefulWidget {
  const _PartTruckArt();

  @override
  State<_PartTruckArt> createState() => _PartTruckArtState();
}

class _PartTruckArtState extends State<_PartTruckArt>
    with SingleTickerProviderStateMixin, _LoopingArt {
  @override
  Duration get loop => const Duration(seconds: 3);

  static const _boxColors = [
    Color(0xFFFCD34D),
    Color(0xFF93C5FD),
    Color(0xFFF9A8D4),
  ];

  /// Parcel drop: falls in, small bounce, rests, then fades into the truck.
  static (double dy, double opacity) _drop(double t) {
    if (t < 0.30) {
      final p = Curves.easeInQuad.transform(t / 0.30);
      return (-40 * (1 - p), (t / 0.15).clamp(0.0, 1.0));
    }
    if (t < 0.38) {
      final p = (t - 0.30) / 0.08;
      return (-3 * math.sin(p * math.pi), 1);
    }
    if (t < 0.75) return (0, 1);
    final p = ((t - 0.75) / 0.15).clamp(0.0, 1.0);
    return (8 * p, 1 - p);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: clock,
        builder: (context, _) {
          final t = clock.value;
          // ~2.7 bobs per loop, matching the 1.1s bob in the design.
          final bob = -1 * (1 - math.cos(t * 2 * math.pi * 2.73));
          return Stack(
            clipBehavior: Clip.none,
            children: [
              const _Halo(),
              Positioned.fill(
                child: CustomPaint(painter: _RoadPainter(phase: t * 6)),
              ),
              for (var i = 0; i < 3; i++)
                Builder(
                  builder: (context) {
                    final (dy, opacity) = _drop((t - i * 0.117) % 1.0);
                    return Positioned(
                      right: 26.0 + (2 - i) * 22,
                      top: 78 + dy,
                      child: Opacity(
                        opacity: opacity,
                        child: Container(
                          width: 18,
                          height: 16,
                          decoration: BoxDecoration(
                            color: _boxColors[i],
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              Positioned(
                right: 6,
                bottom: 38 - bob,
                width: 116,
                child: const TruckArt(category: 'part'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RoadPainter extends CustomPainter {
  const _RoadPainter({required this.phase});

  /// Whole numbers = one dash period scrolled.
  final double phase;

  static const _dash = 12.0;
  static const _period = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 2;
    final y = size.height - 40;
    var x = -(phase % 1.0) * _period;
    while (x < size.width) {
      canvas.drawLine(
        Offset(math.max(0, x), y),
        Offset(math.min(size.width, x + _dash), y),
        paint,
      );
      x += _period;
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.phase != phase;
}

/// Book later: clock hands turn and a truck rolls in to its spot.
class _BookLaterArt extends StatefulWidget {
  const _BookLaterArt();

  @override
  State<_BookLaterArt> createState() => _BookLaterArtState();
}

class _BookLaterArtState extends State<_BookLaterArt>
    with SingleTickerProviderStateMixin, _LoopingArt {
  /// 18s loop: minute hand turns every 2s, truck arrives every 4.5s.
  @override
  Duration get loop => const Duration(seconds: 18);

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: clock,
        builder: (context, _) {
          final t = clock.value;
          final seconds = t * 18;
          final arrive = (seconds % 4.5) / 4.5;
          double dx;
          double opacity;
          if (arrive < 0.45) {
            final p = Curves.easeOutCubic.transform(arrive / 0.45);
            dx = -70 * (1 - p);
            opacity = (arrive / 0.12).clamp(0.0, 1.0);
          } else if (arrive < 0.85) {
            dx = 0;
            opacity = 1;
          } else {
            dx = 0;
            opacity = 1 - (arrive - 0.85) / 0.15;
          }
          if (MediaQuery.disableAnimationsOf(context)) {
            dx = 0;
            opacity = 1;
          }

          return Stack(
            clipBehavior: Clip.none,
            children: [
              const _Halo(),
              Positioned(
                right: 30,
                top: 24,
                child: Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: CustomPaint(
                    painter: _ClockPainter(
                      minute: (seconds % 2) / 2,
                      hour: (seconds % 12) / 12,
                    ),
                  ),
                ),
              ),
              // The truck enters from inside the art column only, so it
              // never drives across the text; the halo is not clipped.
              Positioned.fill(
                child: ClipRect(
                  child: Stack(
                    children: [
                      Positioned(
                        right: 8,
                        bottom: 38,
                        width: 112,
                        child: Opacity(
                          opacity: opacity,
                          child: Transform.translate(
                            offset: Offset(dx, 0),
                            child: const TruckArt(category: '14ft'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ClockPainter extends CustomPainter {
  const _ClockPainter({required this.minute, required this.hour});

  /// Turns, 0–1.
  final double minute;
  final double hour;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;

    final tick = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final a = i / 12 * 2 * math.pi;
      final dir = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(c + dir * (r - 9), c + dir * (r - 5), tick);
    }

    void hand(double turns, double length, double width, Color color) {
      final a = turns * 2 * math.pi;
      canvas.drawLine(
        c,
        c + Offset(math.sin(a), -math.cos(a)) * length,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }

    hand(hour, r * 0.5, 3, const Color(0xFF172E73));
    hand(minute, r * 0.72, 2, const Color(0xFF3B82F6));
    canvas.drawCircle(c, 3, Paint()..color = const Color(0xFF1E40AF));
  }

  @override
  bool shouldRepaint(_ClockPainter old) =>
      old.minute != minute || old.hour != hour;
}
