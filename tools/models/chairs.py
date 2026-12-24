"""Builds the chip shop's chairs and the VIP one, from code, with Blender's Python module.

    pip install bpy==5.3.1
    python tools/models/chairs.py            (from the repo root)

Writes assets/models/chairs.glb (one mesh per colour and material) and
tools/models/chair-sizes.luau. Upload the .glb as one Model asset, copy the mesh ids into
tools/models/chair-mesh-ids.luau, then `lune run tools/models/chairs` packs the chairs into
src/shared/Models/Chairs.rbxm. Name meshes to write just those to assets/models/changed.glb.

Seat space, in studs: the seat's own centre is the origin, the cushion's top is y = 0.3, the
player faces -Z and the floor is about y = -1.8. Two seats stand between the room camera and
the table, so nothing on them may rise above SHORT: the thrones come in a tall and a short
version, each shaped for its height rather than squashed.
"""

import math
import os
import sys

import bpy  # first: it provides bmesh and mathutils

import bmesh  # noqa: E402

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lounge import ROOT, Shape, box, lathe, round_rect, slab, tube, wrap  # noqa: E402

FLOOR = -1.8
SHORT = 4.15  # SeatStyles.limitAt is 4.18 on seat 4 and 4.80 on seat 5
MAX_TRIANGLES = 18000

models = {}


def save(name, *shapes, sharp=40):
    models[name] = (Shape().join(*shapes), sharp)


# ------------------------------------------------------------------ building blocks
def lerp(a, b, t):
    return a + (b - a) * t


def ease(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def ball(x, y, z, r, seg=12, squash=1.0):
    n = max(4, seg // 2)
    outline = [(r * math.sin(math.pi * i / n), -r * squash * math.cos(math.pi * i / n)) for i in range(n + 1)]
    outline[0], outline[-1] = (0, outline[0][1]), (0, outline[-1][1])
    return lathe(outline, seg, closed=False).moved(x, y, z)


def post(x, z, outline, seg=20):
    """A turned post: (radius, y) from bottom to top, both ends closed."""
    return lathe([(0, outline[0][1])] + outline + [(0, outline[-1][1])], seg, closed=False).moved(x, 0, z)


def mirror(shape):
    out = Shape()
    out.v = [(-x, y, z) for x, y, z in shape.v]
    out.f = [tuple(reversed(f)) for f in shape.f]
    return out


def both(shape):
    return Shape().join(shape, mirror(shape))


def pillow(place, depth, nu, nv, relief=None, edge=0.1, back=0.0):
    """Upholstery. place(u, v) gives the point and the way out for u, v = -1..1 and 0..1;
    the front swells by depth and dips where relief(u, v) is below 1. The rim rolls over."""
    s = Shape()
    verts, faces = [], []

    def grid(sign, amount):
        base = len(verts)
        for j in range(nv + 1):
            for i in range(nu + 1):
                # Points crowd towards the rim, where the roll is.
                u = math.sin(math.pi / 2 * (-1 + 2 * i / nu))
                v = 0.5 + 0.5 * math.sin(math.pi / 2 * (-1 + 2 * j / nv))
                rim = min((1 - abs(u)) / edge, min(v, 1 - v) * 2 / edge, 1)
                swell = math.sqrt(max(0, 1 - (1 - rim) ** 2))
                dip = relief(u, v) if relief and sign > 0 else 1
                (x, y, z), (nx, ny, nz) = place(u, v)
                d = sign * amount * swell * dip
                verts.append((x + nx * d, y + ny * d, z + nz * d))
        for j in range(nv):
            for i in range(nu):
                a = base + j * (nu + 1) + i
                quad = (a, a + 1, a + nu + 2, a + nu + 1)
                faces.append(quad if sign > 0 else tuple(reversed(quad)))

    grid(1, depth)
    if back:
        grid(-1, back)
    else:  # never seen: one flat face closes it
        w = nu + 1
        rim = list(range(w)) + [j * w + nu for j in range(1, nv + 1)]
        rim += [nv * w + i for i in range(nu - 1, -1, -1)] + [j * w for j in range(nv - 1, 0, -1)]
        faces.append(tuple(reversed(rim)))
    return s.add(verts, faces)


def tufts(columns, rows, deep=0.62):
    """Diamond buttoning: pleats along both diagonals, a button where they cross."""

    def relief(u, v):
        p, q = u * columns / 2, v * rows
        a, b = abs(math.sin(math.pi * (p + q) / 2)), abs(math.sin(math.pi * (p - q) / 2))
        return 1 - deep + deep * (a * b) ** 0.45

    return relief


def buttons(place, columns, rows, out, r, inside=0.86):
    s = Shape()
    for j in range(1, rows * 2):
        v = j / rows
        if v >= 0.98:
            continue
        for i in range(-columns, columns + 1):
            u = 2 * i / columns
            if abs(u) < inside and (i + j) % 2 == 0 and v > 0.04:
                (x, y, z), (nx, ny, nz) = place(u, v)
                s.join(ball(x + nx * out, y + ny * out, z + nz * out, r, 10))
    return s


def cushion(w, d, z, y0, y1, r=0.18, square=0.5):
    n = 56
    outline = []
    for i in range(n):
        a = 2 * math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        outline.append((w / 2 * math.copysign(abs(c) ** square, c), z + d / 2 * math.copysign(abs(s) ** square, s)))
    return slab(outline, y0, y1, r, 4), [(x, z) for x, z in outline]


def ring(outline, y, r):
    """Piping round a cushion."""
    pts = [(x, y, z) for x, z in outline]
    return tube(pts + pts[:2], r, 8)


def smooth(points, n=10):
    """A Catmull-Rom curve through the points."""
    out = []
    pts = [points[0]] + list(points) + [points[-1]]
    for i in range(1, len(pts) - 2):
        a, b, c, d = pts[i - 1 : i + 3]
        for k in range(n):
            t = k / n
            out.append(tuple(
                0.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - s) * t * t + (3 * q - p - 3 * r + s) * t**3)
                for p, q, r, s in zip(a, b, c, d)
            ))
    out.append(tuple(points[-1]))
    return out


def crown(size, y, z):
    """A crown to stand on a throne: (gold, jewels, pearls). size 1 is 2.2 wide, 1.55 tall."""
    gold, jewels, pearls = Shape(), Shape(), Shape()
    R = 0.95
    gold.join(lathe(round_rect(R - 0.1, R + 0.04, 0, 0.36, 0.03, 1), 48))
    for h in (0.02, 0.34):
        gold.join(lathe(round_rect(R - 0.12, R + 0.1, h - 0.045, h + 0.045, 0.04, 2), 48))
    # The wall flares outwards and rises to eight points.
    n = 96
    verts, faces = [], []
    for i in range(n):
        a = 2 * math.pi * i / n
        saw = abs(((i / n * 8) % 1) * 2 - 1)  # 1 at a point, 0 between two
        top = 0.5 + 0.62 * saw**1.5
        for side in (-1, 1):
            for h in (0.3, top):
                r = R - 0.03 + side * 0.045 + 0.2 * (h - 0.3)
                verts.append((r * math.sin(a), h, r * math.cos(a)))
    for i in range(n):
        j = (i + 1) % n
        a, b = i * 4, j * 4
        faces += [(a, a + 1, b + 1, b), (a + 2, b + 2, b + 3, a + 3), (a + 1, a + 3, b + 3, b + 1), (a, b, b + 2, a + 2)]
    gold.add(verts, faces)
    for k in range(8):
        a = 2 * math.pi * k / 8
        r = R + 0.14
        pearls.join(ball(r * math.sin(a), 1.17, r * math.cos(a), 0.115, 12))
        gem = ball(0, 0, 0, 0.13, 8).warp(lambda x, yy, zz: (x, yy * 0.85, zz * 0.6))
        b = a + math.pi / 8
        jewels.join(gem.moved((R + 0.05) * math.sin(b), 0.18, (R + 0.05) * math.cos(b), math.degrees(b)))
        # Arches that meet under the orb.
        if k % 2 == 0:
            arc = [(0.9, 0.42), (0.86, 0.85), (0.6, 1.2), (0.25, 1.32), (0, 1.3)]
            gold.join(tube(smooth([(r2 * math.sin(a), h, r2 * math.cos(a)) for r2, h in arc], 5), 0.055, 8))
    gold.join(ball(0, 1.42, 0, 0.17, 14))
    jewels.join(ball(0, 1.68, 0, 0.12, 8))
    # The crown is a little flattened front to back, like the throne under it.
    return [s.warp(lambda x, yy, zz: (x * size, yy * size + y, zz * size * 0.72 + z)) for s in (gold, jewels, pearls)]


# ------------------------------------------------------------------ Velvet Chair: a scallop shell
LOBES = 9
FAN = math.radians(96)  # each side of straight up


def shell_edge(phi):
    """How far the shell reaches from its hinge, with a bump for each lobe."""
    t = abs(phi) / FAN
    reach = lerp(3.95, 2.42, ease(t))
    return reach * (1 + 0.05 * abs(math.cos(phi / FAN * LOBES * math.pi / 2)))


def shell_point(phi, k):
    r = shell_edge(phi) * k
    x, y = r * math.sin(phi) * 1.02, -0.42 + r * math.cos(phi)
    y = max(y, -0.55)
    # Curves forward at the sides, and leans back a little at the top.
    z = 1.5 - 1.95 * (abs(x) / 2.4) ** 2.2 + 0.09 * max(0, y - 0.5)
    return x, y, z


def shell_normal(phi, k):
    x, y, z = shell_point(phi, k)
    slope = -1.95 * 2.2 * (abs(x) / 2.4) ** 1.2 / 2.4 * math.copysign(1, x)
    ln = math.hypot(slope, 1)
    return slope / ln, 0, -1 / ln


def scallop():
    nphi, nk = LOBES * 12, 22
    verts, faces = [], []
    for sign in (1, -1):
        base = len(verts)
        for i in range(nphi + 1):
            phi = -FAN + 2 * FAN * i / nphi
            lobe = abs(math.cos(phi / FAN * LOBES * math.pi / 2))
            ends = math.sqrt(max(0, 1 - max(0, 1 - (1 - abs(phi) / FAN) * 14) ** 2))
            for j in range(nk + 1):
                k = 0.02 + 0.98 * math.sin(math.pi / 2 * j / nk)
                rim = min(1, (1 - k) / 0.09)
                roll = math.sqrt(max(0, 1 - (1 - rim) ** 2)) * ends
                fat = (0.07 + (0.36 * k) * lobe**0.55) if sign > 0 else (0.16 + 0.12 * k * lobe**0.7)
                x, y, z = shell_point(phi, k)
                nx, ny, nz = shell_normal(phi, k)
                d = sign * fat * roll
                verts.append((x + nx * d, y, z + nz * d))
        for i in range(nphi):
            for j in range(nk):
                a = base + i * (nk + 1) + j
                faces.append((a, a + 1, a + nk + 2, a + nk + 1))
    return Shape().add(verts, faces)


save("VelvetShell", scallop(), sharp=50)
seat, line = cushion(3.55, 2.7, -0.2, -0.42, 0.3, 0.2, 0.66)
save("VelvetCushion", seat)
rim = [shell_point(-FAN + 2 * FAN * i / 144, 1.0) for i in range(145)]
velvet = Shape().join(tube(rim, 0.075, 10), ring(line, -0.05, 0.05))
velvet.join(both(ball(rim[0][0], rim[0][1], rim[0][2], 0.15, 14)))
# A fan of fine gold ribs up the outside of the back.
for i in range(1, LOBES):
    phi = -FAN + 2 * FAN * i / LOBES
    rib = []
    for j in range(13):
        k = 0.3 + 0.66 * j / 12
        x, y, z = shell_point(phi, k)
        nx, ny, nz = shell_normal(phi, k)
        rib.append((x - nx * 0.17, y, z - nz * 0.17))
    velvet.join(tube(rib, 0.04, 6))
# The hinge of the shell: a half round gold plate with a boss, where the ribs meet.
for r, z0, z1 in ((0.86, 1.5, 1.72), (0.62, 1.68, 1.8), (0.3, 1.76, 1.9)):
    plate = [(0, z0), (r - 0.04, z0), (r, z0 + 0.04), (r, z1 - 0.04), (r - 0.04, z1), (0, z1)]
    velvet.join(lathe(plate, 40, closed=False).warp(lambda x, y, z: (x, max(z - 0.3, -0.58), y)))
# A drum under the seat and four slim legs with ball feet.
velvet.join(lathe([(0, -0.42), (1.62, -0.42), (1.68, -0.5), (1.62, -0.62), (0, -0.62)], 48, closed=False).moved(dz=-0.05))
for a in (40, 140, 220, 320):
    s, c = math.sin(math.radians(a)), math.cos(math.radians(a))
    velvet.join(tube([(1.3 * s, -0.55, 1.3 * c), (1.62 * s, FLOOR + 0.1, 1.62 * c)], 0.09, 10))
    velvet.join(ball(1.62 * s, FLOOR + 0.11, 1.62 * c, 0.14, 12))
save("VelvetGold", velvet)


# ------------------------------------------------------------------ VIP Lounge Seat: a wingback
WING_TOP = 4.0


def u_path(t):
    """The plan of the chair, t = -1..1 from the front of one arm round to the other: the
    point, and the way out of the chair."""
    half, back, front, r = 2.05, 1.62, -1.25, 0.8
    side, corner, rear = back - r - front, r * math.pi / 2, half - r
    total = side + corner + rear
    s, sign = abs(t) * total, math.copysign(1, t)
    if s < rear:
        return (sign * s, back), (0, 1)
    if s < rear + corner:
        a = (s - rear) / r
        return (sign * (rear + r * math.sin(a)), back - r + r * math.cos(a)), (sign * math.sin(a), math.cos(a))
    return (sign * half, back - r - (s - rear - corner)), (sign, 0)


def wing_top(t):
    t = abs(t)
    if t < 0.36:  # the crest: a shallow bow
        return WING_TOP - 0.3 * (t / 0.36) ** 2
    if t < 0.56:  # the wing
        return lerp(WING_TOP - 0.3, 3.1, ease((t - 0.36) / 0.2))
    return lerp(3.1, 1.2, ease((t - 0.56) / 0.2))


def wing_lean(t, y):
    """The back leans, and the wings spread, more the higher they are."""
    return 0.07 * max(0, y - 0.4)


def wing_shell():
    steps, rings = 96, []
    verts, faces = [], []
    ends = [math.sin(math.pi / 2 * (i + 0.4) / 4) for i in range(4)]
    path = [(-1, f) for f in ends] + [(-1 + 2 * i / steps, 1) for i in range(steps + 1)] + [(1, f) for f in reversed(ends)]
    for t, fat in path:
        (x, z), (nx, nz) = u_path(t)
        z -= 0.2 * math.sqrt(1 - fat * fat)
        top = wing_top(t) - (1 - fat) * 0.2
        section = round_rect(-0.23 * fat, 0.23 * fat, -0.7, top, 0.21 * fat, 5)
        # Extra rings up the sides, so the lean is a curve.
        for d, y in section:
            d += wing_lean(t, y)
            verts.append((x + nx * d, y, z + nz * d))
        rings.append(len(section))
    n = rings[0]
    for i in range(len(path) - 1):
        for k in range(n):
            m = (k + 1) % n
            faces.append((i * n + k, (i + 1) * n + k, (i + 1) * n + m, i * n + m))
    faces += [tuple(range(n)), tuple(range(len(verts) - n, len(verts)))]
    return Shape().add(verts, faces)


# Buttoned leather inside the back and the wings.
VIP_COLS, VIP_ROWS = 8, 4


def vip_back(u, v):
    t = u * 0.47
    (x, z), (nx, nz) = u_path(t)
    y = lerp(0.2, wing_top(t) - 0.2, v)
    d = -0.2 + wing_lean(t, y)
    return (x + nx * d, y, z + nz * d), (-nx, 0, -nz)


# Rolled arms, thick in front where they end in a scroll.
roll = [(2.13, 1.2, -1.32), (2.14, 1.2, -0.6), (2.12, 1.22, 0.1), (2.06, 1.35, 0.6)]
arms = both(tube(smooth(roll, 6), 0.34, 18))
seat, line = cushion(3.7, 2.95, -0.13, -0.38, 0.3, 0.2, 0.42)
save("VipShell", wing_shell(), arms, box(4.1, 0.5, 2.7, 0, -0.62, 0.05, 0.12, 3))
save("VipTufts", pillow(vip_back, 0.36, 96, 72, tufts(VIP_COLS, VIP_ROWS), 0.1), seat, sharp=70)
gold = Shape().join(buttons(vip_back, VIP_COLS, VIP_ROWS, 0.13, 0.075, 0.9), ring(line, -0.04, 0.045))
# Arm scrolls: a gold boss with a ring round it.
for r, w in ((0.34, 0.05), (0.2, 0.035)):
    circle = [(2.13 + r * math.cos(a), 1.2 + r * math.sin(a), -1.34) for a in [2 * math.pi * i / 28 for i in range(30)]]
    gold.join(both(tube(circle, w, 8)))
gold.join(both(ball(2.13, 1.2, -1.36, 0.1, 12)))
# A gold ring hangs from a boss on the outside of the back.
gold.join(lathe([(0, 0), (0.3, 0), (0.32, 0.05), (0.22, 0.1), (0.12, 0.2), (0, 0.22)], 28, closed=False).warp(lambda x, y, z: (x, 2.75 + z, 1.98 + y)))
gold.join(tube([(0.42 * math.sin(a), 2.33 + 0.42 * math.cos(a), 2.13 - 0.04 * math.cos(a)) for a in [2 * math.pi * i / 36 for i in range(38)]], 0.055, 8))
# Studs down the front of the arms and round the bottom edge.
for i in range(9):
    gold.join(both(ball(2.05, 0.74 - i * 0.16, -1.47, 0.055, 8)))
for i in range(37):  # and under the crest, across the back
    t = -0.42 + 0.84 * i / 36
    (x, z), (nx, nz) = u_path(t)
    y = wing_top(t) - 0.32
    gold.join(ball(x + nx * (0.23 + wing_lean(t, y)), y, z + nz * (0.23 + wing_lean(t, y)), 0.05, 8))
for i in range(49):
    (x, z), (nx, nz) = u_path(-0.97 + 1.94 * i / 48)
    gold.join(ball(x + nx * 0.24, -0.52, z + nz * 0.24, 0.055, 8))
gold.join(box(4.2, 0.1, 2.85, 0, -0.9, 0.08, 0.04, 2))
for x in (-1.75, 1.75):
    for z in (-1.1, 1.3):
        gold.join(post(x, z, [(0.09, FLOOR), (0.11, FLOOR + 0.06), (0.21, -0.94)], 16))
save("VipGold", gold)
glow = [(*u_path(-0.74 + 1.48 * i / 120), wing_top(-0.74 + 1.48 * i / 120)) for i in range(121)]
save("VipGlow", tube([(p[0] + n[0] * wing_lean(0, y), y + 0.02, p[1] + n[1] * wing_lean(0, y)) for p, n, y in glow], 0.05, 8))


# ------------------------------------------------------------------ Gold Throne: art deco
def deco(tag, top):
    """A stepped fan of gold pipes, tallest in the middle, round a buttoned purple panel."""
    gold, pale = Shape(), Shape()
    pipes = 13
    for i in range(pipes):
        k = i - (pipes - 1) / 2
        x = k * 0.33
        step = abs(k)
        h = top - 0.12 - (0 if step < 1 else 0.055 * step + 0.036 * step * step) * (top / 5.4)
        z = 1.66 - 0.012 * step * step
        r = 0.185
        gold.join(post(x, z, [(r, -0.7), (r, h - 0.34), (r * 1.2, h - 0.32), (r * 1.2, h - 0.24), (r, h - 0.22), (r * 0.98, h - 0.1), (r * 0.7, h + 0.02), (r * 0.25, h + 0.09)], 16))
        pale.join(ball(x, h + 0.1, z, 0.085, 10))
    # Bands and a fan on the outside of the back.
    for y in (0.2, 0.42, top * 0.5):
        pale.join(tube([(x, y, 1.86 - 0.11 * x * x) for x in [-1.75 + 3.5 * i / 20 for i in range(21)]], 0.06, 8))
    for i in range(-4, 5):
        a = math.radians(i * 19)
        reach = (0.3 * top - 0.05 * abs(i)) * 0.95
        tip = (reach * math.sin(a), top * 0.5 + 0.1 + reach * math.cos(a), 1.84)
        pale.join(tube([(0.2 * math.sin(a), top * 0.5 + 0.1, 1.87), tip], 0.05, 8), ball(*tip, 0.085, 10))
    # The panel's frame, arched, standing in front of the pipes.
    half, spring = 1.36, top * 0.52
    peak = top - (1.35 if top > 4.5 else 1.0)

    def arch(k):
        """k = -1..1 along the outline from the bottom left, over the top, to the bottom right."""
        side = spring - 0.1
        bow = math.pi * half * 0.5 + (peak - spring) * 0.6
        s = (k + 1) / 2 * (2 * side + bow)
        if s < side:
            return -half, 0.1 + s
        if s > side + bow:
            return half, 0.1 + (2 * side + bow - s)
        a = math.pi * (1 - (s - side) / bow)
        return half * math.cos(a), spring + (peak - spring) * math.sin(a)

    outline = [(*arch(-1 + 2 * i / 80), 1.27) for i in range(81)]
    pale.join(tube(outline, 0.095, 10))
    gold.join(tube([(x * 1.11, 0.1 + (y - 0.1) * 1.035, z + 0.06) for x, y, z in outline], 0.1, 10))

    def place(u, v):
        x = u * (half - 0.05)
        ceiling = spring + (peak - spring) * math.sqrt(max(0, 1 - u * u)) - 0.05
        return (x, lerp(0.1, ceiling, v), 1.36), (0, 0, -1)

    rows = max(3, round(peak / 0.82))
    purple = pillow(place, 0.32, 72, 84, tufts(6, rows), 0.12)
    pale.join(buttons(place, 6, rows, 0.115, 0.07, 0.8))
    # A fan of rays between the arch and the tallest pipe.
    for i in range(-3, 4):
        a = math.radians(i * 21)
        reach = 0.62 if top > 4.5 else 0.42
        base = (half * 1.1 * math.sin(a) * 0.8, spring + (peak - spring) * math.cos(a * 0.8) + 0.1)
        end = (base[0] + reach * math.sin(a), base[1] + reach * math.cos(a) * (1 - 0.06 * abs(i)))
        pale.join(tube([(base[0], base[1], 1.36), (end[0], end[1], 1.36)], 0.05, 8), ball(end[0], end[1], 1.36, 0.09, 10))
    save(f"Deco{tag}Gold", gold)
    save(f"Deco{tag}Pale", pale)
    save(f"Deco{tag}Purple", purple, sharp=70)


deco("Tall", 5.4)
deco("Short", SHORT - 0.1)
seat, line = cushion(3.6, 2.9, -0.15, -0.36, 0.3, 0.2, 0.42)
save("DecoSeat", seat, both(box(0.44, 0.2, 2.0, 2.1, 1.17, 0.12, 0.09, 4)))
# Arms: stepped blocks with a fluted front.
base = Shape().join(ring(line, -0.03, 0.045))
arm = Shape().join(
    box(0.56, 0.16, 2.5, 2.1, 1.0, 0.12, 0.05, 2),
    box(0.4, 1.7, 2.2, 2.1, 0.1, 0.2, 0.05, 2),
    box(0.5, 0.18, 2.4, 2.1, -0.62, 0.14, 0.05, 2),
)
for dx in (-0.16, 0, 0.16):
    arm.join(post(2.1 + dx, -0.93, [(0.085, -0.55), (0.085, 0.92)], 12))
arm.join(ball(2.1, 1.02, -1.18, 0.2, 16))
for i in range(5):  # a deco fan on the outside of each arm
    a = math.radians(-50 + 25 * i)
    arm.join(tube([(2.31, -0.35, 0.2), (2.31, -0.35 + 1.05 * math.cos(a), 0.2 + 1.05 * math.sin(a))], 0.045, 8))
base.join(both(arm))
for k, (w, d, y) in enumerate(((4.5, 2.9, -0.82), (4.75, 3.15, -1.12), (5.0, 3.4, -1.42))):
    base.join(box(w * 0.94, 0.3, d * 0.94, 0, y, 0.2, 0.03, 2), box(w, 0.09, d, 0, y - 0.13, 0.2, 0.035, 2))
base.join(box(5.1, 0.24, 3.5, 0, FLOOR + 0.12, 0.2, 0.05, 2))
base.join(box(3.7, 0.45, 2.7, 0, -0.55, 0.0, 0.03, 2))
save("DecoBase", base)


# ------------------------------------------------------------------ Royal Throne
def royal(tag, height, crown_size):
    """An arched velvet back in a carved gold frame, with spires, jewels and a crown on top."""
    gold, pale, jewels, pearls = Shape(), Shape(), Shape(), Shape()
    half = 1.62
    big = height / 5.7
    spring = height * 0.6

    def edge(k, grow=0.0):
        """The frame's line, bottom left to bottom right: waisted sides under an ogee arch."""
        a = abs(k)
        sign = math.copysign(1, k)
        if a > 0.42:  # the side
            v = (1 - a) / 0.58
            w = half + 0.16 * math.sin(math.pi * v) * -1 + 0.12 * v
            return sign * (w + grow), lerp(-0.5, spring, v)
        u = a / 0.42
        w = (half + 0.12) * math.sin(math.pi / 2 * u) ** 0.9
        y = spring + (height - spring) * (math.cos(math.pi / 2 * u) ** 0.8)
        return sign * (w + grow * math.sin(math.pi / 2 * u)), y + grow * math.cos(math.pi / 2 * u)

    n = 120
    keys = [-1 + 2 * i / n for i in range(n + 1)]
    gold.join(tube([(*edge(k), 1.5) for k in keys], 0.2, 14))
    pale.join(tube([(*edge(k, -0.22), 1.33) for k in keys], 0.07, 8))
    pale.join(tube([(*edge(k, -0.12), 1.75) for k in keys], 0.07, 8))
    # Pearls sit along the front of the frame, a jewel every sixth.
    total = 42
    for i in range(1, total):
        k = -0.97 + 1.94 * i / total
        x, y = edge(k)
        if i % 6 == 3:
            jewels.join(ball(x, y, 1.27, 0.135, 8))
            pale.join(lathe([(0.12, -0.05), (0.19, -0.05), (0.19, 0.05), (0.12, 0.05)], 16).warp(lambda a, b, c: (a + x, c + y, b + 1.33)))
        else:
            pearls.join(ball(x, y, 1.31, 0.075, 8))

    def place(u, v):
        s = max(-1, min(1, u))
        # Widest line of the frame at this height; the top follows the arch.
        x = s * (half - 0.1)
        lo, hi = 0.0, 1.0
        for _ in range(24):
            mid = (lo + hi) / 2
            if edge(0.42 * mid, -0.16)[0] < abs(x):
                lo = mid
            else:
                hi = mid
        return (x, lerp(-0.4, edge(0.42 * lo, -0.16)[1], v), 1.48), (0, 0, -1)

    rows = max(3, round(height / 0.95))
    velvet = pillow(place, 0.34, 60, 68, tufts(6, rows), 0.1, back=0.1)
    pale.join(buttons(place, 6, rows, 0.125, 0.075, 0.82))
    # Spires fan out behind the arch.
    for i in range(-3, 4):
        if i == 0:
            continue
        k = i * 0.105
        x, y = edge(k, 0.1)
        a = math.atan2(x * 0.75, (y - spring * 0.75))
        reach = (1.05 - 0.2 * abs(i)) * (big if tag == "Tall" else 0.34)
        reach = max(reach, 0.2)
        spire = lathe([(0, 0), (0.13, 0), (0.15, 0.08), (0.09, 0.16), (0.075, reach * 0.8), (0.0, reach + 0.12)], 12, closed=False)
        c, s = math.cos(a), math.sin(a)
        gold.join(spire.warp(lambda px, py, pz: (x + px * c + py * s, y - px * s + py * c, 1.55 + pz)))
        pearls.join(ball(x + (reach + 0.14) * s, y + (reach + 0.14) * c, 1.55, 0.075, 10))
    # Side posts with urn finials, standing outside the waist of the frame.
    tall = spring * 0.98
    column = [(0.24, -0.75), (0.24, -0.6), (0.16, -0.5), (0.15, 0.5), (0.2, 0.62), (0.13, 0.75), (0.12, tall - 0.5), (0.2, tall - 0.35), (0.2, tall - 0.25), (0.1, tall - 0.12), (0.22, tall + 0.08), (0.24, tall + 0.2), (0.12, tall + 0.34)]
    gold.join(both(post(1.98, 1.52, column, 18)))
    jewels.join(both(ball(1.98, tall + 0.42, 1.52, 0.15, 8)))
    # The outside of the back: scrolls and a jewelled medallion.
    y = height * 0.52
    for turn in (1, -1):
        curl = [(0.55 + 0.42 * math.cos(q) * (1 - i / 34), y + turn * (0.62 * big + 0.42 * math.sin(q) * (1 - i / 34)), 1.68) for i, q in enumerate([math.pi * 1.1 + i * 0.32 for i in range(28)])]
        gold.join(both(tube(curl, 0.06, 8)))
    for r, w in ((0.44, 0.075), (0.3, 0.045)):
        gold.join(tube([(r * math.cos(a), y + r * math.sin(a), 1.66) for a in [2 * math.pi * i / 32 for i in range(34)]], w, 8))
    jewels.join(ball(0, y, 1.62, 0.24, 10))
    # The crown, on a small pedestal.
    top = height + 0.12
    gold.join(lathe([(0, top - 0.2), (0.5, top - 0.2), (0.42, top), (0.8, top + 0.12), (0, top + 0.12)], 32, closed=False).warp(lambda x, yy, z: (x * crown_size, yy, z * crown_size * 0.72 + 1.5)))
    g, j, p = crown(crown_size, top + 0.1, 1.5)
    pale.join(g)
    jewels.join(j)
    pearls.join(p)
    save(f"Royal{tag}Gold", gold)
    save(f"Royal{tag}Pale", pale)
    save(f"Royal{tag}Velvet", velvet, sharp=70)
    save(f"Royal{tag}Jewels", jewels, sharp=20)
    save(f"Royal{tag}Pearls", pearls)


royal("Tall", 5.7, 1.0)
royal("Short", 2.93, 0.55)
seat, line = cushion(3.75, 3.0, -0.15, -0.42, 0.3, 0.24, 0.45)
pad = tube(smooth([(2.12, 1.16, 1.2), (2.14, 1.2, 0.4), (2.14, 1.17, -0.4), (2.14, 1.12, -0.95)], 6), 0.19, 14)
save("RoyalSeat", seat, both(pad))
base, studs = Shape(), Shape()
base.join(ring(line, -0.06, 0.055))
arm = Shape()
# Arms sweep out of the back and end in a scroll over a turned post.
arm.join(tube(smooth([(2.0, 1.25, 1.5), (2.14, 1.0, 0.7), (2.14, 1.0, -0.4), (2.14, 0.98, -1.05), (2.14, 0.78, -1.42), (2.14, 0.5, -1.36), (2.14, 0.5, -1.1)], 8), 0.15, 12))
arm.join(post(2.14, -0.98, [(0.2, -0.62), (0.2, -0.5), (0.11, -0.4), (0.1, -0.2), (0.22, 0.15), (0.24, 0.3), (0.11, 0.55), (0.18, 0.7), (0.14, 0.9)], 18))
for z in (-0.35, 0.25, 0.85):
    arm.join(post(2.14, z, [(0.1, -0.6), (0.06, -0.4), (0.1, 0.2), (0.06, 0.6), (0.1, 0.95)], 12))
base.join(both(arm))
studs.join(both(ball(2.14, 0.52, -1.16, 0.15, 8)))
base.join(box(4.75, 0.42, 3.1, 0, -0.7, 0.12, 0.09, 3), box(4.95, 0.1, 3.3, 0, -0.5, 0.12, 0.045, 2), box(4.95, 0.1, 3.3, 0, -0.92, 0.12, 0.045, 2))
# Swags of small beads and jewels along the front of the seat.
for i in range(-3, 4):
    studs.join(ball(i * 0.62, -0.71, -1.45, 0.12, 8))
    base.join(tube([(i * 0.62 + 0.19 * math.cos(a), -0.71 + 0.17 * math.sin(a), -1.44) for a in [2 * math.pi * q / 18 for q in range(20)]], 0.035, 6))
# Curved legs on ball feet.
for x in (-1.95, 1.95):
    for z in (-1.1, 1.35):
        sx, sz = math.copysign(1, x), math.copysign(1, z)
        leg = [(x, -0.85, z), (x + 0.2 * sx, -1.1, z + 0.16 * sz), (x + 0.12 * sx, -1.4, z + 0.1 * sz), (x + 0.22 * sx, FLOOR + 0.17, z + 0.18 * sz)]
        base.join(tube(smooth(leg, 6), 0.15, 12), ball(x + 0.24 * sx, FLOOR + 0.19, z + 0.2 * sz, 0.2, 14))
base.join(box(3.9, 0.3, 2.8, 0, -0.42, 0.0, 0.04, 2))
save("RoyalBase", base)
save("RoyalStuds", studs, sharp=20)


# ------------------------------------------------------------------ VIP Gold Chair: golden wings
def feather(x, y, z, angle, length, width, curl=18, thick=0.075):
    """One feather from its root at x, y, pointing angle degrees off straight up and curling
    further out. It has a quill and a rounded vane on both faces."""
    ns, nt = 12, 8
    verts, faces = [], []
    px, py = x, y
    line = []
    steps = [math.sin(math.pi / 2 * i / ns) for i in range(ns + 1)]  # closer together at the tip
    for i, s in enumerate(steps):
        a = math.radians(angle + curl * (s - 0.35))
        line.append((px, py, a))
        if i < ns:
            px += math.sin(a) * length * (steps[i + 1] - s)
            py += math.cos(a) * length * (steps[i + 1] - s)
    for sign in (-1, 1):
        for i, (cx, cy, a) in enumerate(line):
            s = steps[i]
            w = width / 2 * (0.45 + 0.55 * math.sin(math.pi * min(1, s * 1.25 + 0.1) / 2)) * math.sqrt(max(0, 1 - max(0, (s - 0.62) / 0.38) ** 2))
            for j in range(nt + 1):
                t = -1 + 2 * j / nt
                vane = (1 - t * t) ** 0.5 * thick * (0.35 + 0.65 * min(1, 3 * (1 - s)))
                quill = 0.035 * max(0, 1 - abs(t) * 4) * (1 - s)
                verts.append((cx + math.cos(a) * w * t, cy - math.sin(a) * w * t, z + sign * (vane + quill)))
        base = len(verts) - (ns + 1) * (nt + 1)
        for i in range(ns):
            for j in range(nt):
                q = base + i * (nt + 1) + j
                quad = (q, q + 1, q + nt + 2, q + nt + 1)
                faces.append(quad if sign > 0 else tuple(reversed(quad)))
    start = (ns + 1) * (nt + 1)
    faces.append(tuple(list(range(nt + 1)) + [start + j for j in range(nt, -1, -1)]))
    return Shape().add(verts, faces)


def gem(x, y, z, r):
    """A cut diamond facing the table."""
    outline = [(0, r * 0.42), (r * 0.55, r * 0.42), (r, r * 0.1), (r, 0), (0, -r * 0.5)]
    return lathe(outline, 8, closed=False).warp(lambda a, b, c: (x + a, y + c, z - b))


def winged(tag, height, lift):
    """lift 1 is the tall chair; less lowers the wings and spreads them flatter."""
    gold, pale, soft, gems, plume = Shape(), Shape(), Shape(), Shape(), Shape()
    short = lift < 1
    # Rows of feathers that overlap like shingles: the longest in the middle, shorter ones on
    # both sides of them, so the wings are full from behind too.
    rows = (
        # shape, count, roots from, to, angles, lengths, width, z
        (gold, 9, (1.05, 3.05), (1.35, 0.95), (13, 102), (2.75, 1.45), 0.52, 1.72),
        (plume, 8, (1.0, 2.95), (1.3, 1.0), (16, 100), (1.85, 1.05), 0.46, 1.58),
        (plume, 8, (1.0, 2.95), (1.3, 1.0), (16, 100), (1.7, 0.95), 0.46, 1.88),
        (gold, 7, (0.95, 2.85), (1.25, 1.1), (20, 98), (1.1, 0.72), 0.42, 1.44),
    )
    for shape, count, a, b, turn, reach, width, z in rows:
        for i in range(count):
            t = i / (count - 1)
            bow = math.sin(math.pi * t) * 0.28
            x, y = lerp(a[0], b[0], t) + bow, lerp(a[1], b[1], t) * lerp(1, 0.86, short)
            angle = lerp(turn[0] + (26 if short else 0), turn[1], t)
            length = lerp(reach[0] * lift, reach[1], ease(t))
            f = feather(x, y, z + 0.028 * (i % 2), angle, length, width)
            shape.join(f, mirror(f))
    # The shoulder of each wing.
    bone = smooth([(0.75, 3.3 * lerp(1, 0.8, short), 1.5), (1.15, 3.12 * lerp(1, 0.82, short), 1.44), (1.42, 2.3 * lerp(1, 0.86, short), 1.4), (1.4, 1.5, 1.4), (1.5, 1.0, 1.4)], 6)
    pale.join(both(tube(bone, 0.13, 10)))

    # The back: a tall oval, buttoned in gold leather, with diamonds round its frame.
    top = height
    mid, half, rise = top * 0.5 + 0.05, 1.22, top * 0.5 - 0.05

    def oval(a, grow=0.0):
        return (half + grow) * math.sin(a), mid + (rise + grow) * math.cos(a)

    circle = [2 * math.pi * i / 72 for i in range(74)]
    pale.join(tube([(*oval(a), 1.3) for a in circle], 0.13, 12))
    gold.join(tube([(*oval(a, 0.14), 1.42) for a in circle], 0.13, 12))
    gold.join(tube([(*oval(a), 1.58) for a in circle], 0.13, 12))
    count = 24 if not short else 20
    for i in range(count):
        a = 2 * math.pi * (i + 0.5) / count
        if math.cos(a) > -0.62:
            gems.join(gem(*oval(a), 1.19, 0.105))

    def place(u, v):
        y = lerp(0.05, top - 0.12, v)
        w = half * math.sqrt(max(0.0, 1 - ((y - mid) / rise) ** 2))
        return (u * max(w, 0.3), y, 1.38), (0, 0, -1)

    rows_up = max(3, round(top / 0.85))
    cushioned = pillow(place, 0.34, 60, 68, tufts(6, rows_up), 0.12, back=0.26)
    soft.join(cushioned)
    pale.join(buttons(place, 6, rows_up, 0.12, 0.07, 0.78))
    # VIP in raised letters on the outside of the back.
    k = 1.15 if not short else 1.0
    y0 = mid + 0.1
    letters = [
        [(-0.72, 0.36), (-0.46, -0.36), (-0.2, 0.36)],
        [(0.02, 0.36), (0.02, -0.36)],
        [(0.26, -0.36), (0.26, 0.36), (0.5, 0.36), (0.66, 0.28), (0.7, 0.16), (0.66, 0.04), (0.5, -0.04), (0.26, -0.04)],
    ]
    for points in letters:
        path = [(x * k, y0 + y * k, 1.68) for x, y in points]
        pale.join(tube(path, 0.075, 8))
        for q in path:
            pale.join(ball(*q, 0.075, 8))
    # The crown.
    size = 0.72 if not short else 0.5
    g, j, p = crown(size, top + 0.02, 1.45)
    pale.join(g)
    gems.join(j, p)
    save(f"Gold{tag}Wings", gold)
    save(f"Gold{tag}Plume", plume)
    save(f"Gold{tag}Pale", pale)
    save(f"Gold{tag}Soft", soft, sharp=70)
    save(f"Gold{tag}Gems", gems, sharp=20)


winged("Tall", 4.45, 1.0)
winged("Short", 3.2, 0.62)
# The tub: the low curved arms of the room's own chairs, quilted inside.


def tub_top(t):
    return 1.22 - 0.1 * math.cos(math.pi * t)


seat, line = cushion(3.7, 2.8, -0.12, -0.42, 0.3, 0.22, 0.6)
tub = wrap(math.radians(104), 2.25, 1.7, 0.44, -0.66, tub_top, 44, 0.2, 5)
save("GoldSeat", seat, tub)
base = Shape().join(ring(line, -0.05, 0.05))
for height, r in ((1.32, 0.07), (-0.5, 0.06)):
    base.join(tube([((2.25 + (0 if height > 0 else 0.23)) * math.sin(a), height if height < 0 else tub_top(a / math.radians(104)) + 0.02, (1.7 + (0 if height > 0 else 0.23)) * math.cos(a)) for a in [math.radians(-104 + 208 * i / 60) for i in range(61)]], r, 8))
gemstones = Shape()
for side in (-1, 1):
    a = math.radians(104) * side
    x, z = 2.25 * math.sin(a), 1.7 * math.cos(a)
    base.join(post(x, z - 0.12, [(0.2, -0.75), (0.2, -0.62), (0.13, -0.5), (0.13, 0.85), (0.22, 1.0), (0.24, 1.16), (0.14, 1.26)], 18))
    base.join(ball(x, 1.4, z - 0.12, 0.2, 16))
# A round plinth: a fluted drum on two wide steps, with a belt of diamonds.
base.join(lathe([(0, -0.6), (1.95, -0.6), (2.02, -0.66), (1.95, -0.74), (1.5, -0.82), (0, -0.82)], 56, closed=False))
verts, faces = [], []
SEG = 144
for y, r in ((-0.8, 1.5), (-1.0, 1.28), (-1.25, 1.28), (-1.46, 1.55)):
    for i in range(SEG):
        a = 2 * math.pi * i / SEG
        q = r - 0.1 + 0.1 * abs(math.sin(a * 18))
        verts.append((math.sin(a) * q, y, math.cos(a) * q))
for k in range(3):
    for i in range(SEG):
        j = (i + 1) % SEG
        faces.append((k * SEG + i, k * SEG + j, (k + 1) * SEG + j, (k + 1) * SEG + i))
base.add(verts, faces)
base.join(lathe(round_rect(0.02, 1.85, -1.62, -1.44, 0.05, 2), 64), lathe(round_rect(0.02, 2.15, FLOOR, -1.6, 0.06, 2), 64))
for i in range(28):
    a = 2 * math.pi * i / 28
    gemstones.join(gem(0, -0.67, -2.0, 0.09).moved(turn=math.degrees(a)))
save("GoldBase", base)
save("GoldGems", gemstones, sharp=20)


# ------------------------------------------------------------------ write the files
def make():
    """Adds every mesh to an empty Blender scene; returns the rows of chair-sizes.luau."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rows = []
    for name, (shape, sharp) in models.items():
        mesh = bpy.data.meshes.new(name)
        # Blender is Z up; the glTF exporter turns this back into Roblox's axes.
        mesh.from_pydata([(x, -z, y) for x, y, z in shape.v], [], shape.f)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        for face in bm.faces:
            face.smooth = True
        bm.to_mesh(mesh)
        bm.free()
        mesh.set_sharp_from_angle(angle=math.radians(sharp))
        count = len(mesh.polygons)
        assert count <= MAX_TRIANGLES, f"{name} has {count} triangles"
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, mesh))
        points = [(v.co.x, v.co.z, -v.co.y) for v in mesh.vertices]
        lo = [min(p[i] for p in points) for i in range(3)]
        hi = [max(p[i] for p in points) for i in range(3)]
        if "Short" in name:
            assert hi[1] <= SHORT, f"{name} reaches {hi[1]:.2f}, over the limit of {SHORT}"
        size = ", ".join(f"{b - a:.4f}" for a, b in zip(lo, hi))
        centre = ", ".join(f"{(a + b) / 2:.4f}" for a, b in zip(lo, hi))
        rows.append(f"\t{name} = {{ size = {{ {size} }}, centre = {{ {centre} }} }},")
        print(f"{name:16} {count:6}  top {hi[1]:.2f}")
    return rows


def main():
    changed = sys.argv[1:]
    rows = make()
    for obj in bpy.context.scene.objects:
        obj.select_set(obj.name in changed)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(ROOT, "assets", "models", "changed.glb" if changed else "chairs.glb"),
        use_selection=bool(changed),
        export_format="GLB",
        export_yup=True,
        export_materials="NONE",
        export_texcoords=False,
    )
    with open(os.path.join(ROOT, "tools", "models", "chair-sizes.luau"), "w", newline="\n") as file:
        file.write("-- Written by tools/models/chairs.py. Size and centre of each mesh in chairs.glb.\n")
        file.write("return {\n" + "\n".join(rows) + "\n}\n")


if __name__ == "__main__":
    main()
