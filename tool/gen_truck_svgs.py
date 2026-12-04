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

# Gadidost palette
GREEN = '#2FA56E'        # body side
GREEN_FRONT = '#248A5B'  # body front (in shade)
GREEN_TOP = '#5FCC97'    # body roof (lit)
GREEN_RIB = '#28935F'
GREEN_RAIL = '#1D7A4E'
GREEN_FLOOR = '#1B6E47'
CAB_SIDE = '#FFFFFF'
CAB_FRONT = '#E9EEF4'
CAB_TOP = '#F6F8FB'
CAB_EDGE = '#CBD4E0'
GLASS = '#1E3A5F'
GLASS_HI = '#4A73A8'
TYRE = '#1F2937'
TYRE_SIDE = '#111827'
HUB = '#D5DCE5'
HUB_IN = '#64748B'
CHASSIS = '#334155'
LAMP = '#FBBF24'
LAMP_WHITE = '#FFF7D6'
BUMPER = '#475569'
GRILLE = '#94A3B8'
TARP = '#1E3A5F'
TARP_TOP = '#2E5384'
TARP_FRONT = '#183150'
TARP_ROPE = '#3D6699'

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
        pad = 6
        corners = [P(l0 - pad, w0 - pad, 0), P(l1 + pad, w0 - pad, 0), P(l1 + pad, w1 + pad, 0), P(l0 - pad, w1 + pad, 0)]
        shadow = 'M' + ' L'.join(f'{x:.1f} {y:.1f}' for x, y in corners) + ' Z'
        body = ''.join(self.parts)
        return (
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {VIEW_W} {VIEW_H}">'
            f'<g transform="translate({tx:.2f} {ty:.2f}) scale({scale:.4f})">'
            f'<path d="{shadow}" fill="#0F172A" fill-opacity="0.08"/>'
            f'{body}</g></svg>\n'
        )


def rect(x, y, w, h, fill, rx=0, opacity=None):
    op = f' fill-opacity="{opacity}"' if opacity is not None else ''
    r = f' rx="{rx}"' if rx else ''
    return f'<rect x="{x:.2f}" y="{y:.2f}" width="{w:.2f}" height="{h:.2f}"{r} fill="{fill}"{op}/>'


def track_box(art, l0, l1, w0, w1, z0, z1):
    for l in (l0, l1):
        for w in (w0, w1):
            for z in (z0, z1):
                art.track(P(l, w, z))


def wheel(art, l, w_near, r, depth=6):
    """Wheel in the side plane: tread first (deeper), then the face."""
    art.side(w_near + depth, rect(l - r, r - r, 2 * r, 2 * r, TYRE_SIDE, rx=r))
    art.side(
        w_near,
        f'<circle cx="{l:.2f}" cy="{r:.2f}" r="{r:.2f}" fill="{TYRE}"/>'
        f'<circle cx="{l:.2f}" cy="{r:.2f}" r="{r*0.58:.2f}" fill="{HUB}"/>'
        f'<circle cx="{l:.2f}" cy="{r:.2f}" r="{r*0.24:.2f}" fill="{HUB_IN}"/>',
    )
    for a in range(0, 360, 30):
        art.track(P(l + r * math.cos(math.radians(a)), w_near, r + r * math.sin(math.radians(a))))


def chassis(art, l0, l1, W, z):
    track_box(art, l0, l1, 4, W - 4, z, z + 6)
    art.side(4, rect(l0, z, l1 - l0, 6, CHASSIS))


def cab(art, l0, L, W, z0, H, round_roof=False, side_fill=CAB_SIDE, front_fill=CAB_FRONT, top_fill=CAB_TOP, stripe=GREEN):
    """Box cab whose front (l=l0) faces the viewer."""
    z1 = z0 + H
    track_box(art, l0, l0 + L, 0, W, z0, z1)
    rr = L * 0.35 if round_roof else 3
    # roof
    art.top(z1, rect(l0, 0, L, W, top_fill, rx=rr * 0.6))
    # near side
    side = (
        rect(l0, z0, L, H, side_fill, rx=rr)
        + rect(l0, z0, L, H * 0.16, front_fill)                     # sill shade
        + rect(l0, z0 + H * 0.40, L, H * 0.08, stripe)              # brand stripe
        + rect(l0 + L * 0.10, z0 + H * 0.56, L * 0.62, H * 0.34, GLASS, rx=2)  # door window
        + rect(l0 + L * 0.16, z0 + H * 0.60, L * 0.10, H * 0.26, GLASS_HI, rx=1)
        + rect(l0 + L * 0.76, z0 + H * 0.10, 1.2, H * 0.44, CAB_EDGE)  # door line
        + rect(l0 + L * 0.56, z0 + H * 0.30, L * 0.14, 2.2, BUMPER, rx=1.1)  # handle
    )
    art.side(0, side)
    # front
    front = (
        rect(0, z0, W, H, front_fill, rx=rr * 0.5)
        + rect(W * 0.07, z0 + H * 0.52, W * 0.86, H * 0.38, GLASS, rx=2)      # windscreen
        + rect(W * 0.18, z0 + H * 0.58, W * 0.10, H * 0.28, GLASS_HI, rx=1)
        + rect(W * 0.34, z0 + H * 0.58, W * 0.05, H * 0.28, GLASS_HI, rx=1)
        + rect(W * 0.26, z0 + H * 0.20, W * 0.48, H * 0.16, GRILLE, rx=2)     # grille
        + rect(W * 0.06, z0 + H * 0.22, W * 0.14, H * 0.12, LAMP_WHITE, rx=2)  # headlamps
        + rect(W * 0.80, z0 + H * 0.22, W * 0.14, H * 0.12, LAMP_WHITE, rx=2)
        + rect(W * 0.06, z0 + H * 0.36, W * 0.08, H * 0.05, LAMP, rx=1)       # indicators
        + rect(W * 0.86, z0 + H * 0.36, W * 0.08, H * 0.05, LAMP, rx=1)
        + rect(-1, z0, W + 2, H * 0.12, BUMPER, rx=2)                          # bumper
    )
    art.front(l0, front)
    # mirror sticking out on the near side
    art.front(l0 + 2, rect(-4, z0 + H * 0.52, 3, H * 0.26, CHASSIS, rx=1.5))
    art.track(P(l0 + 2, -4, z0 + H * 0.8))


def container(art, l0, L, W, z0, H, ribs=None):
    z1 = z0 + H
    track_box(art, l0, l0 + L, 0, W, z0, z1)
    n = ribs or max(3, round(L / 22))
    art.top(z1, rect(l0, 0, L, W, GREEN_TOP, rx=2))
    side = rect(l0, z0, L, H, GREEN, rx=3)
    side += ''.join(rect(l0 + i * L / n - 0.9, z0 + 5, 1.8, H - 10, GREEN_RIB) for i in range(1, n))
    side += rect(l0, z0, L, 4, GREEN_RAIL) + rect(l0, z1 - 3, L, 3, GREEN_TOP)
    side += rect(l0 + L - 5, z0 + H * 0.35, 2.4, H * 0.25, GREEN_RAIL, rx=1.2)  # rear door handle
    art.side(0, side)
    art.front(l0, rect(0, z0, W, H, GREEN_FRONT, rx=2))


def open_tray(art, l0, L, W, z0, H, posts=None):
    z1 = z0 + H
    track_box(art, l0, l0 + L, 0, W, z0, z1)
    # floor seen from above, with the far and back walls' inner faces
    art.top(z1, rect(l0, 0, L, W, GREEN_TOP, rx=1) + rect(l0 + 2.5, 2.5, L - 5, W - 5, GREEN_FLOOR))
    n = posts or max(2, round(L / 26))
    side = rect(l0, z0, L, H, GREEN, rx=2)
    side += ''.join(rect(l0 + i * L / n - 1.4, z0, 2.8, H, GREEN_RAIL) for i in range(1, n))
    side += rect(l0, z0, L, 3, GREEN_RAIL) + rect(l0, z1 - 2.5, L, 2.5, GREEN_TOP)
    art.side(0, side)
    art.front(l0, rect(0, z0, W, H, GREEN_FRONT, rx=1))


def tarp_body(art, l0, L, W, z0, wall_h, tarp_h):
    zw = z0 + wall_h
    z1 = zw + tarp_h
    track_box(art, l0, l0 + L, 0, W, z0, z1)
    art.top(z1, rect(l0 + 1, 1, L - 2, W - 2, TARP_TOP, rx=4))
    tarp = rect(l0 + 1, zw - 2, L - 2, tarp_h + 2, TARP, rx=5)
    tarp += ''.join(rect(l0 + i * L / 5 - 0.9, zw, 1.8, tarp_h - 3, TARP_ROPE) for i in range(1, 5))
    art.side(0.5, tarp)
    art.front(l0 + 1, rect(0.5, zw - 2, W - 1, tarp_h + 2, TARP_FRONT, rx=4))
    side = rect(l0, z0, L, wall_h, GREEN, rx=2)
    side += ''.join(rect(l0 + 2, z0 + i * wall_h / 4 - 0.6, L - 4, 1.2, GREEN_RIB) for i in range(1, 4))
    side += rect(l0, z0, L, 3, GREEN_RAIL)
    art.side(0, side)
    art.front(l0, rect(0, z0, W, wall_h, GREEN_FRONT, rx=1))


def shared_body(art, l0, L, W, z0, H):
    """Container with the near side open: loads from different customers."""
    container(art, l0, L, W, z0, H, ribs=4)
    split = l0 + L * 0.50
    boxes = [
        (0.04, 0.06, 0.30, 0.42, '#F59E0B'), (0.06, 0.50, 0.24, 0.32, '#FCD34D'),
        (0.38, 0.06, 0.26, 0.56, '#60A5FA'), (0.70, 0.06, 0.26, 0.34, '#F59E0B'),
        (0.70, 0.42, 0.20, 0.28, '#FDE68A'),
    ]
    iw, ih = split - l0 - 6, H - 10
    inner = rect(l0 + 3, z0 + 5, split - l0 - 3, H - 10, '#E3F4EA', rx=1.5)
    for fx, fy, fw, fh, c in boxes:
        x, y = l0 + 3 + iw * fx, z0 + 5 + ih * fy
        inner += rect(x, y, iw * fw, ih * fh, c, rx=1.5)
        inner += rect(x + iw * fw / 2 - 0.7, y, 1.4, ih * fh, '#FFFFFF', opacity=0.55)
    inner += ''.join(rect(split - 1, z0 + 6 + i * 6, 2, 3.5, '#FFFFFF') for i in range(int((H - 12) / 6)))
    art.side(0, inner)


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
    bl0, body_len = cab_len + gap, 52
    bed = 2 * r + 3
    rear = bl0 + body_len * 0.62
    wheel(art, rear, W - 6, r)
    chassis(art, cab_len * 0.5, bl0 + body_len - 3, W, r + 2)
    open_tray(art, bl0, body_len, W, bed, 18, posts=2)
    # single front wheel in the middle, under the nose
    wheel(art, cab_len * 0.42, W / 2 - 2, r, depth=4)
    cab(art, 0, cab_len, W, r + 5, cab_h, round_roof=True,
        side_fill=GREEN, front_fill=GREEN_FRONT, top_fill='#1D7A4E', stripe='#FFFFFF')
    wheel(art, rear, 1.5, r)
    return art.svg((0, bl0 + body_len, 0, W))


TRUCKS = {
    '3_wheeler': three_wheeler,
    'tata_ace': lambda: truck('container', 58, 38, W=36, cab_len=26, cab_h=44, r=10),
    'pickup_8ft': lambda: truck('open', 70, 16, W=38, cab_len=28, cab_h=46, r=10),
    'pickup_10ft': lambda: truck('open', 90, 17, W=38, cab_len=28, cab_h=46, r=10, posts=4),
    '14ft': lambda: truck('container', 104, 50, cab_len=30, cab_h=50),
    '17ft': lambda: truck('container', 124, 54, W=42, cab_len=31, cab_h=52),
    '19ft': lambda: truck('tarp', 132, 26, W=42, cab_len=31, cab_h=52, tarp_h=28),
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
