#!/usr/bin/env python3
"""Generates Gadidost's truck illustrations (gadidost-core/assets/trucks/svg).

Three-quarter view: the cab front faces the viewer on the right and the body
goes back to the left, so you see the front, the near side and the roof.
Fills only (no strokes) so every SVG renderer draws them the same.

Re-run after editing:
    python3 tool/gen_truck_svgs.py
"""
import math
import os

OUT = os.path.join(os.path.dirname(__file__), '..', 'gadidost-core', 'assets', 'trucks', 'svg')

# Gadidost palette: soft, low-contrast greens and greys.
GREEN = '#3CB97E'        # body side
GREEN_FRONT = '#30A06B'  # body front (in shade)
GREEN_TOP = '#8EDDB6'    # body roof (lit)
GREEN_RIB = '#37AD76'
GREEN_RAIL = '#2F9A67'
GREEN_FLOOR = '#2C8F60'
CAB_SIDE = '#FFFFFF'
CAB_FRONT = '#EEF2F6'
CAB_TOP = '#F8FAFC'
CAB_EDGE = '#DCE3EB'
GLASS = '#3A5B82'
GLASS_HI = '#7C9DC4'
TYRE = '#2E3846'
TYRE_SIDE = '#232B36'
HUB = '#E5EAF0'
HUB_IN = '#94A3B8'
CHASSIS = '#64748B'
LAMP = '#FCD34D'
LAMP_WHITE = '#FFFBEB'
BUMPER = '#8392A6'
GRILLE = '#C3CDD9'
TARP = '#3E6390'
TARP_TOP = '#5C83B3'
TARP_FRONT = '#34557D'
TARP_ROPE = '#5277A6'

# GadiDost logo colours (assets/Logo.png)
LOGO_BLUE = '#1F84F9'
LOGO_GREEN = '#10CE5E'
LOGO_INK = '#0B2341'

# Projection: l = length (0 at the cab front, growing backwards),
# w = width (0 on the near side), z = height above the ground.
LX, LY = -1.0, -0.16
WX, WY = 0.52, -0.30

VIEW_W, VIEW_H = 240, 140


def P(l, w, z):
    return (l * LX + w * WX, l * LY + w * WY - z)


class Art:
    def __init__(self):
        self.parts = []
        self.points = []

    def track(self, *pts):
        self.points.extend(pts)

    def side(self, w, body):
        """Group in the side plane at width w; local (u=l, v=z)."""
        ox, oy = P(0, w, 0)
        self.parts.append(f'<g transform="matrix({LX} {LY} 0 -1 {ox:.2f} {oy:.2f})">{body}</g>')

    def front(self, l, body):
        """Group in the front plane at length l; local (s=w, v=z)."""
        ox, oy = P(l, 0, 0)
        self.parts.append(f'<g transform="matrix({WX} {WY} 0 -1 {ox:.2f} {oy:.2f})">{body}</g>')

    def top(self, z, body):
        """Group in the roof plane at height z; local (u=l, s=w)."""
        ox, oy = P(0, 0, z)
        self.parts.append(f'<g transform="matrix({LX} {LY} {WX} {WY} {ox:.2f} {oy:.2f})">{body}</g>')

    def decal(self, l, z, body):
        """Readable artwork on the near side (w=0), top-left corner at (l, z).

        Local x runs towards the cab (decreasing l), local y runs down, so
        text reads left to right instead of mirrored like side() groups.
        """
        ox, oy = P(l, 0, z)
        self.parts.append(f'<g transform="matrix({-LX} {-LY} 0 1 {ox:.2f} {oy:.2f})">{body}</g>')

    def raw(self, svg):
        self.parts.append(svg)

    def svg(self, footprint):
        xs = [p[0] for p in self.points]
        ys = [p[1] for p in self.points]
        min_x, max_x, min_y, max_y = min(xs), max(xs), min(ys), max(ys)
        w, h = max_x - min_x, max_y - min_y
        scale = min(214 / w, 110 / h)
        tx = (VIEW_W - w * scale) / 2 - min_x * scale
        ty = 128 - max_y * scale
        l0, l1, w0, w1 = footprint

        def shadow(pad, opacity):
            corners = [P(l0 - pad, w0 - pad, 0), P(l1 + pad, w0 - pad, 0),
                       P(l1 + pad, w1 + pad, 0), P(l0 - pad, w1 + pad, 0)]
            d = 'M' + ' L'.join(f'{x:.1f} {y:.1f}' for x, y in corners) + ' Z'
            # Fill and round-joined stroke under one group opacity, so the
            # overlap doesn't draw a darker rim.
            return (f'<g opacity="{opacity}"><path d="{d}" fill="#0F172A" stroke="#0F172A" '
                    f'stroke-width="{pad}" stroke-linejoin="round"/></g>')

        # Two stacked, round-cornered shadows fade out at the edge.
        shadows = shadow(10, 0.03) + shadow(4, 0.04)
        body = ''.join(self.parts)
        return (
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {VIEW_W} {VIEW_H}">'
            f'<g transform="translate({tx:.2f} {ty:.2f}) scale({scale:.4f})">'
            f'{shadows}{body}</g></svg>\n'
        )


def rect(x, y, w, h, fill, rx=0, opacity=None):
    op = f' fill-opacity="{opacity}"' if opacity is not None else ''
    r = f' rx="{min(rx, w / 2, h / 2):.2f}"' if rx else ''
    return f'<rect x="{x:.2f}" y="{y:.2f}" width="{w:.2f}" height="{h:.2f}"{r} fill="{fill}"{op}/>'


# ---------------------------------------------------------------------------
# GadiDost logo: "GD" monogram (blue G, green D) + "gadidost" wordmark, drawn
# as round strokes in a 123 x 20 box (y down) after assets/Logo.png.
LOGO_W, LOGO_H = 123.0, 20.0


def _stroke(d, color, width):
    return (f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" '
            f'stroke-linecap="round" stroke-linejoin="round"/>')


def _bowl(cx, color=LOGO_INK, cy=9.4, r=4.3, sw=2.1):
    return f'<circle cx="{cx:.2f}" cy="{cy}" r="{r}" fill="none" stroke="{color}" stroke-width="{sw}"/>'


def logo_svg():
    G, D, ink = LOGO_BLUE, LOGO_GREEN, LOGO_INK
    sw = 2.1
    out = []
    # G: an open ring with the bar coming in from the right.
    out.append(_stroke('M15.4 3.6 A8.3 8.3 0 1 0 17.8 10.4 H10.8', G, 3.2))
    # D: short stem on top, bowl round to a tail under the G.
    out.append(_stroke('M19.6 7.2 V1.7 H25.2 A8.15 8.15 0 0 1 25.2 18.3 H20.6', D, 3.2))
    # g
    out.append(_bowl(42.7))
    out.append(_stroke('M47.0 4.9 V15.3 A3.6 3.6 0 0 1 39.0 17.4', ink, sw))
    # a
    out.append(_bowl(55.9))
    out.append(_stroke('M60.2 4.9 V14.4', ink, sw))
    # d
    out.append(_bowl(68.3))
    out.append(_stroke('M72.6 0.9 V14.4', ink, sw))
    # i (blue dot)
    out.append(_stroke('M77.2 5.0 V14.4', ink, sw))
    out.append(f'<circle cx="77.2" cy="1.5" r="1.35" fill="{G}"/>')
    # d with the green dot inside
    out.append(_bowl(86.7))
    out.append(f'<circle cx="86.7" cy="9.4" r="2.1" fill="{D}"/>')
    out.append(_stroke('M91.0 0.9 V14.4', ink, sw))
    # o
    out.append(_bowl(99.6))
    # s
    out.append(_stroke('M113.9 6.4 C113.4 5.0 112.3 4.3 110.8 4.3 C109.0 4.3 107.8 5.2 107.8 6.6 '
                       'C107.8 9.8 114.3 8.6 114.3 11.9 C114.3 13.5 112.8 14.5 110.9 14.5 '
                       'C109.0 14.5 107.6 13.6 107.3 12.1', ink, sw))
    # t
    out.append(_stroke('M118.3 1.8 V12.0 A2.4 2.4 0 0 0 120.7 14.4 H122.0', ink, sw))
    out.append(_stroke('M116.3 5.4 H122.0', ink, sw))
    return ''.join(out)


def logo_badge(width, max_h=None):
    """White rounded decal with the logo, (width x height); returns (svg, w, h)."""
    def size(w):
        pad = w * 0.07
        s = (w - 2 * pad) / LOGO_W
        return pad, s, LOGO_H * s + 2 * pad * 0.8
    pad, s, h = size(width)
    if max_h is not None and h > max_h:
        width *= max_h / h
        pad, s, h = size(width)
    svg = (rect(0, 0, width, h, '#FFFFFF', rx=h * 0.3)
           + f'<g transform="translate({pad:.2f} {pad * 0.8:.2f}) scale({s:.4f})">{logo_svg()}</g>')
    return svg, width, h


def badge_on_side(art, l0, l1, z0, z1, frac=0.66, max_h=None):
    """Logo decal centred on the near side panel l0..l1, z0..z1."""
    L, H = l1 - l0, z1 - z0
    svg, bw, bh = logo_badge(L * frac, max_h=min(max_h or H, H * 0.78))
    art.decal(l0 + (L + bw) / 2, z0 + (H + bh) / 2, svg)


# ---------------------------------------------------------------------------


def track_box(art, l0, l1, w0, w1, z0, z1):
    for l in (l0, l1):
        for w in (w0, w1):
            for z in (z0, z1):
                art.track(P(l, w, z))


def wheel(art, l, w_near, r, depth=6):
    """Wheel in the side plane: tread first (deeper), then the face."""
    art.side(w_near + depth, rect(l - r, 0, 2 * r, 2 * r, TYRE_SIDE, rx=r))
    art.side(
        w_near,
        f'<circle cx="{l:.2f}" cy="{r:.2f}" r="{r:.2f}" fill="{TYRE}"/>'
        f'<circle cx="{l:.2f}" cy="{r:.2f}" r="{r*0.56:.2f}" fill="{HUB}"/>'
        f'<circle cx="{l:.2f}" cy="{r:.2f}" r="{r*0.22:.2f}" fill="{HUB_IN}"/>',
    )
    for a in range(0, 360, 30):
        art.track(P(l + r * math.cos(math.radians(a)), w_near, r + r * math.sin(math.radians(a))))


def chassis(art, l0, l1, W, z):
    track_box(art, l0, l1, 4, W - 4, z, z + 6)
    art.side(4, rect(l0, z, l1 - l0, 6, CHASSIS, rx=3))


def cab(art, l0, L, W, z0, H, round_roof=False, side_fill=CAB_SIDE, front_fill=CAB_FRONT, top_fill=CAB_TOP, stripe=GREEN):
    """Box cab whose front (l=l0) faces the viewer."""
    z1 = z0 + H
    track_box(art, l0, l0 + L, 0, W, z0, z1)
    rr = L * 0.4 if round_roof else 7
    art.top(z1, rect(l0, 0, L, W, top_fill, rx=rr * 0.8))
    side = (
        rect(l0, z0, L, H, side_fill, rx=rr)
        + rect(l0 + 2, z0 + H * 0.40, L - 4, H * 0.07, stripe, rx=1.5)              # brand stripe
        + rect(l0 + L * 0.12, z0 + H * 0.56, L * 0.60, H * 0.32, GLASS, rx=4)      # door window
        + rect(l0 + L * 0.18, z0 + H * 0.61, L * 0.09, H * 0.22, GLASS_HI, rx=2)
        + rect(l0 + L * 0.76, z0 + H * 0.12, 1.0, H * 0.40, CAB_EDGE)              # door line
        + rect(l0 + L * 0.54, z0 + H * 0.30, L * 0.14, 2.4, BUMPER, rx=1.2)        # handle
    )
    art.side(0, side)
    front = (
        rect(0, z0, W, H, front_fill, rx=rr * 0.7)
        + rect(W * 0.08, z0 + H * 0.52, W * 0.84, H * 0.36, GLASS, rx=4)           # windscreen
        + rect(W * 0.18, z0 + H * 0.58, W * 0.10, H * 0.24, GLASS_HI, rx=2)
        + rect(W * 0.33, z0 + H * 0.58, W * 0.05, H * 0.24, GLASS_HI, rx=1.5)
        + rect(W * 0.28, z0 + H * 0.21, W * 0.44, H * 0.14, GRILLE, rx=3)          # grille
        + rect(W * 0.07, z0 + H * 0.22, W * 0.14, H * 0.12, LAMP_WHITE, rx=3)      # headlamps
        + rect(W * 0.79, z0 + H * 0.22, W * 0.14, H * 0.12, LAMP_WHITE, rx=3)
        + rect(W * 0.07, z0 + H * 0.37, W * 0.08, H * 0.045, LAMP, rx=1.2)         # indicators
        + rect(W * 0.85, z0 + H * 0.37, W * 0.08, H * 0.045, LAMP, rx=1.2)
        + rect(0, z0, W, H * 0.12, BUMPER, rx=3)                                   # bumper
    )
    art.front(l0, front)
    art.front(l0 + 2, rect(-4, z0 + H * 0.52, 3, H * 0.24, CHASSIS, rx=1.5))      # mirror
    art.track(P(l0 + 2, -4, z0 + H * 0.8))


def container(art, l0, L, W, z0, H, ribs=None, logo=True):
    z1 = z0 + H
    track_box(art, l0, l0 + L, 0, W, z0, z1)
    n = ribs or max(3, round(L / 22))
    art.top(z1, rect(l0, 0, L, W, GREEN_TOP, rx=6))
    side = rect(l0, z0, L, H, GREEN, rx=6)
    side += ''.join(rect(l0 + i * L / n - 0.6, z0 + 6, 1.2, H - 12, GREEN_RIB, rx=0.6) for i in range(1, n))
    side += rect(l0 + L - 6, z0 + H * 0.36, 2.4, H * 0.22, GREEN_RAIL, rx=1.2)  # rear door handle
    art.side(0, side)
    art.front(l0, rect(0, z0, W, H, GREEN_FRONT, rx=5))
    if logo:
        badge_on_side(art, l0 + 4, l0 + L - 8, z0, z1, frac=0.66 if L > 100 else 0.9)


def open_tray(art, l0, L, W, z0, H, posts=None):
    z1 = z0 + H
    track_box(art, l0, l0 + L, 0, W, z0, z1)
    art.top(z1, rect(l0, 0, L, W, GREEN_TOP, rx=3) + rect(l0 + 2.5, 2.5, L - 5, W - 5, GREEN_FLOOR, rx=2))
    side = rect(l0, z0, L, H, GREEN, rx=4)
    art.side(0, side)
    art.front(l0, rect(0, z0, W, H, GREEN_FRONT, rx=3))
    badge_on_side(art, l0, l0 + L, z0, z1, frac=0.8, max_h=H - 4)


def tarp_body(art, l0, L, W, z0, wall_h, tarp_h):
    zw = z0 + wall_h
    z1 = zw + tarp_h
    track_box(art, l0, l0 + L, 0, W, z0, z1)
    art.top(z1, rect(l0 + 1, 1, L - 2, W - 2, TARP_TOP, rx=8))
    tarp = rect(l0 + 1, zw - 3, L - 2, tarp_h + 3, TARP, rx=8)
    tarp += ''.join(rect(l0 + i * L / 5 - 0.6, zw + 2, 1.2, tarp_h - 6, TARP_ROPE, rx=0.6) for i in range(1, 5))
    art.side(0.5, tarp)
    art.front(l0 + 1, rect(0.5, zw - 3, W - 1, tarp_h + 3, TARP_FRONT, rx=7))
    side = rect(l0, z0, L, wall_h, GREEN, rx=4)
    side += ''.join(rect(l0 + 3, z0 + i * wall_h / 3 - 0.5, L - 6, 1.0, GREEN_RIB, rx=0.5) for i in range(1, 3))
    art.side(0, side)
    art.front(l0, rect(0, z0, W, wall_h, GREEN_FRONT, rx=3))
    badge_on_side(art, l0, l0 + L, zw, z1, frac=0.6)


def shared_body(art, l0, L, W, z0, H):
    """Container with the near side open: loads from different customers."""
    container(art, l0, L, W, z0, H, ribs=4, logo=False)
    split = l0 + L * 0.50
    boxes = [
        (0.04, 0.06, 0.30, 0.42, '#FBBF24'), (0.06, 0.50, 0.24, 0.32, '#FDE68A'),
        (0.38, 0.06, 0.26, 0.56, '#93C5FD'), (0.70, 0.06, 0.26, 0.34, '#FBBF24'),
        (0.70, 0.42, 0.20, 0.28, '#FEF3C7'),
    ]
    iw, ih = split - l0 - 6, H - 10
    inner = rect(l0 + 3, z0 + 5, split - l0 - 3, H - 10, '#E8F7EF', rx=4)
    for fx, fy, fw, fh, c in boxes:
        x, y = l0 + 3 + iw * fx, z0 + 5 + ih * fy
        inner += rect(x, y, iw * fw, ih * fh, c, rx=2)
        inner += rect(x + iw * fw / 2 - 0.6, y, 1.2, ih * fh, '#FFFFFF', opacity=0.6)
    art.side(0, inner)
    badge_on_side(art, split + 2, l0 + L - 7, z0, z0 + H, frac=0.96)


def truck(body, body_len, body_h, *, W=40, cab_len=30, cab_h=50, r=11,
          rear_axles=1, front_axles=1, **kw):
    art = Art()
    gap = 3
    bl0 = cab_len + gap
    bl1 = bl0 + body_len
    bed = 2 * r + 4
    rear = [bl0 + body_len * 0.78 - i * (2 * r + 3) for i in range(rear_axles)]
    front = [cab_len * 0.45 + i * (2 * r + 4) for i in range(front_axles)]
    for l in rear + front:
        wheel(art, l, W - 7, r)          # far side, mostly hidden
    chassis(art, cab_len * 0.3, bl1 - 4, W, r + 3)
    if body == 'container':
        container(art, bl0, body_len, W, bed, body_h)
    elif body == 'open':
        open_tray(art, bl0, body_len, W, bed, body_h, kw.get('posts'))
    elif body == 'tarp':
        tarp_body(art, bl0, body_len, W, bed, body_h, kw.get('tarp_h', 24))
    elif body == 'shared':
        shared_body(art, bl0, body_len, W, bed, body_h)
    cab(art, 0, cab_len, W, r + 6, cab_h)
    for l in rear + front:
        wheel(art, l, 1.5, r)
    return art.svg((0, bl1, 0, W))


def three_wheeler():
    art = Art()
    r, W = 9, 34
    cab_len, cab_h = 24, 44
    gap = 2
    bl0, body_len = cab_len + gap, 56
    bed = 2 * r + 3
    rear = bl0 + body_len * 0.62
    wheel(art, rear, W - 6, r)
    chassis(art, cab_len * 0.5, bl0 + body_len - 3, W, r + 2)
    open_tray(art, bl0, body_len, W, bed, 20, posts=2)
    # single front wheel in the middle, under the nose
    wheel(art, cab_len * 0.42, W / 2 - 2, r, depth=4)
    cab(art, 0, cab_len, W, r + 5, cab_h, round_roof=True,
        side_fill=GREEN, front_fill=GREEN_FRONT, top_fill=GREEN_TOP, stripe='#FFFFFF')
    wheel(art, rear, 1.5, r)
    return art.svg((0, bl0 + body_len, 0, W))


TRUCKS = {
    '3_wheeler': three_wheeler,
    'tata_ace': lambda: truck('container', 58, 38, W=36, cab_len=26, cab_h=44, r=10),
    'pickup_8ft': lambda: truck('open', 70, 18, W=38, cab_len=28, cab_h=46, r=10),
    'pickup_10ft': lambda: truck('open', 90, 19, W=38, cab_len=28, cab_h=46, r=10),
    '14ft': lambda: truck('container', 104, 50, cab_len=30, cab_h=50),
    '17ft': lambda: truck('container', 124, 54, W=42, cab_len=31, cab_h=52),
    '19ft': lambda: truck('tarp', 132, 22, W=42, cab_len=31, cab_h=52, tarp_h=30),
    '22ft': lambda: truck('container', 150, 58, W=44, cab_len=32, cab_h=54, rear_axles=2),
    '32ft_sxl': lambda: truck('container', 186, 62, W=46, cab_len=33, cab_h=56),
    '32ft_mxl': lambda: truck('container', 186, 62, W=46, cab_len=33, cab_h=56, rear_axles=2, front_axles=2),
    'part': lambda: truck('shared', 108, 52, cab_len=30, cab_h=50),
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, build in TRUCKS.items():
        with open(os.path.join(OUT, f'{name}.svg'), 'w') as f:
            f.write(build())
    print('wrote', len(TRUCKS), 'files to', os.path.normpath(OUT))


if __name__ == '__main__':
    main()
