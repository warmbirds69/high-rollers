"""Builds the Gold Room's furniture models, from code, with Blender's Python module.

    pip install bpy==5.3.1
    python tools/models/lounge.py            (from the repo root)

Writes assets/models/lounge.glb (every model in one file, one mesh per colour and material) and
tools/maps/lounge-models.luau (each mesh's size and centre, which tools/maps/gold-room needs to
place it). Upload the .glb as one Model asset, then copy the mesh ids into
tools/maps/lounge-mesh-ids.luau. A mesh whose shape didn't change can keep its id: name the
changed ones to write just those to assets/models/changed.glb and upload that instead.

All shapes are written in Roblox axes (Y up) and in studs.
"""

import math
import os
import random
import sys

import bpy  # first: it provides bmesh and mathutils

import bmesh  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MAX_TRIANGLES = 18000  # Roblox refuses meshes over 20,000

models = {}


class Shape:
    """Points and faces, gathered from the helpers below."""

    def __init__(self):
        self.v, self.f = [], []

    def add(self, verts, faces):
        base = len(self.v)
        self.v += [tuple(p) for p in verts]
        self.f += [tuple(base + i for i in face) for face in faces]
        return self

    def moved(self, dx=0, dy=0, dz=0, turn=0, scale=1):
        """A copy turned about Y (degrees), scaled, then moved."""
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        out = Shape()
        out.f = list(self.f)
        out.v = [
            ((x * c + z * s) * scale + dx, y * scale + dy, (z * c - x * s) * scale + dz)
            for x, y, z in self.v
        ]
        return out

    def join(self, *others):
        for o in others:
            self.add(o.v, o.f)
        return self

    def warp(self, fn):
        self.v = [fn(*p) for p in self.v]
        return self


def save(name, shape, sharp=38):
    models[name] = (shape, sharp)


def round_rect(x0, x1, y0, y1, r, n=4):
    """A closed outline: a rectangle with rounded corners."""
    r = min(r, (x1 - x0) / 2 - 1e-3, (y1 - y0) / 2 - 1e-3)
    out = []
    for cx, cy, start in ((x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270)):
        for i in range(n + 1):
            a = math.radians(start + 90 * i / n)
            out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return out


def lathe(outline, seg=96, a0=0, a1=360, closed=True):
    """Turns an outline of (radius, y) round the Y axis. Angle 0 is +Z."""
    s = Shape()
    full = abs(a1 - a0) >= 360
    rings = seg if full else seg + 1
    n = len(outline)
    verts = []
    for i in range(rings):
        a = math.radians(a0 + (a1 - a0) * i / seg)
        verts += [(r * math.sin(a), y, r * math.cos(a)) for r, y in outline]
    faces = []
    for i in range(seg):
        j = (i + 1) % rings
        for k in range(n if closed else n - 1):
            m = (k + 1) % n
            faces.append((i * n + k, j * n + k, j * n + m, i * n + m))
    if not full and closed:
        faces.append(tuple(range(n)))
        faces.append(tuple(range((rings - 1) * n, rings * n)))
    return s.add(verts, faces)


def box(w, h, d, x=0, y=0, z=0, r=0.0, n=3, cuts=0):
    """A box with rounded edges. cuts adds loops along X, for shapes that get bent."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=(w, h, d), verts=bm.verts)
    if r > 0:
        r = min(r, w / 2.02, h / 2.02, d / 2.02)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=n, profile=0.5, affect="EDGES")
    for i in range(cuts):
        at = -w / 2 + w * (i + 1) / (cuts + 1)
        bmesh.ops.bisect_plane(
            bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(at, 0, 0), plane_no=(1, 0, 0)
        )
    bm.verts.index_update()
    s = Shape().add([(p.co.x + x, p.co.y + y, p.co.z + z) for p in bm.verts], [[p.index for p in f.verts] for f in bm.faces])
    bm.free()
    return s


def slab(outline, y0, y1, r=0.0, n=2):
    """A flat outline of (x, z) given thickness between y0 and y1, with rounded rims."""
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new((x, y0, z)) for x, z in outline])
    up = bmesh.ops.extrude_face_region(bm, geom=[face])["geom"]
    bmesh.ops.translate(bm, vec=(0, y1 - y0, 0), verts=[g for g in up if isinstance(g, bmesh.types.BMVert)])
    if r > 0:
        rims = [e for e in bm.edges if abs(e.verts[0].co.y - e.verts[1].co.y) < 1e-6]
        bmesh.ops.bevel(bm, geom=rims, offset=r, segments=n, profile=0.5, affect="EDGES")
    bm.verts.index_update()
    s = Shape().add([tuple(p.co) for p in bm.verts], [[p.index for p in f.verts] for f in bm.faces])
    bm.free()
    return s


def tube(points, r, sides=10):
    """A round bar through the given points."""
    from mathutils import Vector

    pts = [Vector(p) for p in points]
    verts, faces = [], []
    side = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if side is None:
            side = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))).normalized()
        side = (side - d * side.dot(d)).normalized()
        other = d.cross(side)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            verts.append(p + side * math.cos(a) * r + other * math.sin(a) * r)
    for i in range(len(pts) - 1):
        for k in range(sides):
            m = (k + 1) % sides
            faces.append((i * sides + k, i * sides + m, (i + 1) * sides + m, (i + 1) * sides + k))
    faces.append(tuple(range(sides)))
    faces.append(tuple(range((len(pts) - 1) * sides, len(pts) * sides)))
    return Shape().add(verts, faces)


def wrap(half, rx, rz, thick, y0, top, steps=36, rim=0.16, n=4):
    """An upholstered shell that curves round the back (+Z) of a chair. top(t) is its height at
    t = -1..1 along the curve. The ends are rounded off."""
    verts, faces = [], []
    ends = 4
    path = [(-1 + 2 * i / steps, 1.0) for i in range(steps + 1)]
    cap = [math.sin(math.pi / 2 * (i + 0.35) / ends) for i in range(ends)]
    path = [(-1, c) for c in cap] + path + [(1, c) for c in reversed(cap)]
    extent = thick / 2 / rx
    for i, (t, fat) in enumerate(path):
        a = half * t
        if fat < 1:
            a += math.copysign(extent * math.sqrt(1 - fat * fat), t)
        cx, cz = rx * math.sin(a), rz * math.cos(a)
        nx, nz = math.sin(a) / rx, math.cos(a) / rz
        ln = math.hypot(nx, nz)
        nx, nz = nx / ln, nz / ln
        inset = (1 - fat) * thick / 2
        for d, y in round_rect(-thick / 2 * fat, thick / 2 * fat, y0 + inset, top(t) - inset, rim * fat, n):
            verts.append((cx + nx * d, y, cz + nz * d))
    ring = len(verts) // len(path)
    for i in range(len(path) - 1):
        for k in range(ring):
            m = (k + 1) % ring
            faces.append((i * ring + k, (i + 1) * ring + k, (i + 1) * ring + m, i * ring + m))
    faces.append(tuple(range(ring)))
    faces.append(tuple(range((len(path) - 1) * ring, len(path) * ring)))
    return Shape().add(verts, faces)


# ------------------------------------------------------------------ the table (y = 0 at the felt)
save("TableRail", lathe(round_rect(8.3, 9.6, -0.62, 0.06, 0.3, 6), 112))
save(
    "TableBrass",
    lathe(round_rect(9.02, 9.66, -0.84, -0.66, 0.07, 2), 112).join(
        lathe(round_rect(8.2, 8.32, -0.1, 0.06, 0.03, 1), 112)
    ),
)
save("TableApron", lathe([(9.1, -0.84), (8.7, -1.25), (7.2, -1.55), (3.0, -1.6), (3.0, -0.84)], 96))
# A fluted stone drum that flares at the foot.
flutes = Shape()
SEG, drum = 144, [(-1.6, 3.0), (-1.75, 2.72), (-2.1, 2.55), (-2.5, 2.62), (-2.8, 2.9), (-2.95, 3.25)]
verts, faces = [], []
for y, r in drum:
    for i in range(SEG):
        a = 2 * math.pi * i / SEG
        depth = 0.13 * abs(math.sin(a * 18))
        verts.append((math.sin(a) * (r - 0.13 + depth), y, math.cos(a) * (r - 0.13 + depth)))
for k in range(len(drum) - 1):
    for i in range(SEG):
        j = (i + 1) % SEG
        faces.append((k * SEG + i, k * SEG + j, (k + 1) * SEG + j, (k + 1) * SEG + i))
save("TableDrum", flutes.add(verts, faces), 60)
save("TableFoot", lathe([(0.1, -2.95), (3.75, -2.95), (3.9, -3.0), (3.9, -3.1), (0.1, -3.1)], 72))


# ------------------------------------------------------------------ the dealer's chip tray
# Table space: the origin is the middle of the felt, the dealer stands at angle 0. Two curved
# trays with a clear lane between them, where the House Prize is pushed in and cards are dealt.
# The rows hold the players' own chips (ChipStacks) at four fifths of their size. Everything
# stays under half a stud: the dealer reaches over it.
CHIP_R, CHIP_THICK, CHIP_PITCH, CHIP_Y = 0.32, 0.098, 0.112, 0.19
CHIPS_IN_ROW, TRAY_R, ROW_TURN = 9, 7.45, 5.3


def chip_disc(z, r, thick, sides=20):
    """A disc facing along Z, with its edges taken off."""
    edge = 0.016
    outline = [(0, -thick / 2), (r - edge, -thick / 2), (r, -thick / 2 + edge), (r, thick / 2 - edge), (r - edge, thick / 2), (0, thick / 2)]
    turned = lathe(outline, sides, closed=False)
    return turned.warp(lambda x, y, dz: (x, dz, y + z))


tray, trim = Shape(), Shape()
chips = {"Purple": Shape(), "Black": Shape()}
inserts = Shape()
for side in (-1, 1):
    a0, a1 = sorted((side * 8.9, side * 25.3))
    tray.join(lathe(round_rect(6.84, 8.06, 0, 0.16, 0.02, 1), 24, a0, a1))
    for r0, r1 in ((6.8, 6.9), (8.0, 8.1)):
        tray.join(lathe(round_rect(r0, r1, 0, 0.27, 0.02, 1), 24, a0, a1))
        trim.join(lathe(round_rect(r0 - 0.012, r1 + 0.012, 0.265, 0.305, 0.012, 1), 24, a0, a1))
    for a in (a0, a1):
        tray.join(box(0.08, 0.27, 1.12, 0, 0.135, TRAY_R).moved(turn=a))
        trim.join(box(0.104, 0.04, 1.08, 0, 0.285, TRAY_R).moved(turn=a))
    for row in range(3):
        turn = side * (11.8 + row * ROW_TURN)
        kind, bars, width = ("Black", 3, 0.176) if row == 1 else ("Purple", 4, 0.104)
        discs, gold = Shape(), Shape()
        for i in range(CHIPS_IN_ROW):
            z = TRAY_R + (i - (CHIPS_IN_ROW - 1) / 2) * CHIP_PITCH
            discs.join(chip_disc(z, CHIP_R, CHIP_THICK))
            for k in range(bars * 2):
                a = math.pi * k / bars
                c, s = math.cos(a), math.sin(a)
                insert = box(width, 0.07, CHIP_THICK + 0.005, 0, CHIP_R - 0.029, z)
                gold.join(insert.warp(lambda x, y, dz: (x * c - y * s, x * s + y * c, dz)))
        # A gold ring on the face at each end of the row.
        for i in (0, CHIPS_IN_ROW - 1):
            z = TRAY_R + (i - (CHIPS_IN_ROW - 1) / 2) * CHIP_PITCH
            half = CHIP_THICK / 2 + 0.004
            ring = lathe([(0.19, -half), (0.225, -half), (0.225, half), (0.19, half)], 20)
            gold.join(ring.warp(lambda x, y, dz: (x, dz, y + z)))
        chips[kind].join(discs.moved(dy=CHIP_Y, turn=turn))
        inserts.join(gold.moved(dy=CHIP_Y, turn=turn))
# Two fine brass lines in the felt join the halves into one piece.
for r in (6.85, 8.05):
    trim.join(lathe(round_rect(r - 0.025, r + 0.025, 0, 0.012, 0.004, 1), 24, -8.9, 8.9))
save("TrayBody", tray)
save("TrayBrass", trim)
save("TrayChipsPurple", chips["Purple"])
save("TrayChipsBlack", chips["Black"])
save("TrayChipsGold", inserts)


# ------------------------------------------------------------------ chairs at the table
# Seat space: the seat's own centre is the origin, its top is y = 0.3, the player faces -Z.
def tub(height, side):
    return lambda t: side + (height - side) * (0.5 + 0.5 * math.cos(math.pi * min(1, abs(t) ** 1.7)))


for name, height, side in (("Chair", 2.75, 1.15), ("HostChair", 3.75, 1.3)):
    save(name + "Shell", wrap(math.radians(84), 2.28, 1.72, 0.42, -0.62, tub(height, side)))
    line = []
    for i in range(41):
        t = -1 + 2 * i / 40
        a = math.radians(83) * t
        line.append((2.28 * math.sin(a), tub(height, side)(t) + 0.02, 1.72 * math.cos(a)))
    save(name + "Trim", tube(line, 0.065, 8))
    # Upright channels on the inside of the back.
    pads = Shape()
    count = 7
    for i in range(count):
        t = (i - (count - 1) / 2) * 0.158
        a = math.radians(84) * t
        top = tub(height, side)(t) - 0.24
        pad = box(0.52, top - 0.3, 0.26, 0, (top + 0.3) / 2, 0, 0.12, 3)
        pads.join(pad.moved(1.99 * math.sin(a), 0, 1.44 * math.cos(a), math.degrees(a) * 0.86))
    save(name + "Pads", pads)
save(
    "ChairCushion",
    slab(
        [(2.02 * math.copysign(abs(math.cos(a)) ** 0.62, math.cos(a)), -0.02 + 1.46 * math.copysign(abs(math.sin(a)) ** 0.62, math.sin(a))) for a in [2 * math.pi * i / 48 for i in range(48)]],
        -0.34,
        0.3,
        0.16,
        4,
    ),
)
save(
    "ChairBase",
    lathe([(0.0, -0.62), (1.35, -0.62), (1.35, -0.72), (0.3, -0.82), (0.17, -1.0), (0.17, -1.45), (0.36, -1.62), (1.15, -1.68), (1.22, -1.76), (0.0, -1.76)], 40, closed=False),
)


# ------------------------------------------------------------------ the audience's curved sofas
def bend(shape, radius):
    def fn(x, y, z):
        a = x / radius
        return ((radius + z) * math.sin(a), y, (radius + z) * math.cos(a) - radius)

    return shape.warp(fn)


for row, radius in ((1, 19.0), (2, 23.5)):
    width = radius * math.radians(15) - 0.05
    save(f"Sofa{row}Seat", bend(box(width, 0.72, 3.0, 0, -0.06, -0.05, 0.2, 4, 6), radius))
    back = Shape()
    step = width / 4
    for i in range(4):
        back.join(box(step - 0.015, 2.5, 0.72, (i - 1.5) * step, 1.0, 1.72, 0.24, 4, 1))
    save(f"Sofa{row}Back", bend(back, radius))
    save(f"Sofa{row}Base", bend(box(width + 0.05, 0.34, 2.5, 0, -0.63, 0.15, 0.03, 1, 6), radius))
    save(f"Sofa{row}Foot", bend(box(width + 0.05, 0.12, 2.6, 0, -1.72, 0.15, 0.02, 1, 6), radius))


# ------------------------------------------------------------------ chandelier (y = 0 at its ring)
save("HaloBody", lathe(round_rect(4.86, 5.14, -0.2, 0.2, 0.05, 2), 112))
save("HaloGlow", lathe(round_rect(4.8, 4.92, -0.1, 0.1, 0.04, 1), 112).join(lathe(round_rect(4.92, 5.08, -0.25, -0.17, 0.03, 1), 112)))
rng = random.Random(7)
rods, caps = Shape(), Shape()
for ring, count, r in ((0, 6, 0.55), (1, 12, 1.15), (2, 18, 1.75)):
    for i in range(count):
        a = 2 * math.pi * (i + ring * 0.5) / count
        length = 1.5 + (2 - ring) * 0.55 + rng.random() * 0.5
        x, z = math.sin(a) * r, math.cos(a) * r
        rods.join(lathe([(0.0, -length - 0.16), (0.09, -length), (0.09, 0), (0.0, 0)], 8, closed=False).moved(x, 0, z))
        caps.join(lathe([(0.0, 0.1), (0.11, 0.1), (0.11, -0.08), (0.0, -0.08)], 8, closed=False).moved(x, 0, z))
save("CrystalRods", rods, 30)
save("CrystalCaps", caps.join(lathe(round_rect(0.05, 2.0, 0.1, 0.24, 0.04, 1), 48)))


# ------------------------------------------------------------------ walls
def flute_panel(width, height, count, depth):
    line = []
    for i in range(count):
        x0 = -width / 2 + width * i / count
        for k in range(7):
            a = math.pi * k / 6
            line.append((x0 + width / count * (0.5 - 0.47 * math.cos(a)), 0.06 + (depth - 0.06) * math.sin(a)))
    line = [(-width / 2, 0)] + line + [(width / 2, 0)]
    n = len(line)
    verts = [(x, y, -z) for y in (-height / 2, height / 2) for x, z in line]
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n)), tuple(range(n, 2 * n))]
    return Shape().add(verts, faces)


save("FlutedPanel", flute_panel(5, 14, 8, 0.36), 50)
save("CoveRing", lathe([(9.2, 0), (12.4, 0), (12.4, -0.55), (12.2, -0.75), (9.9, -0.75), (9.6, -0.55), (9.6, -0.25), (9.2, -0.25)], 112))
save("CoveGlow", lathe(round_rect(9.2, 9.5, -0.42, -0.3, 0.04, 1), 112))

# The house crown: a flat brass outline with round tips.
crown = [(-2.5, -1.5), (2.5, -1.5), (2.75, 1.0), (1.35, -0.05), (0, 1.75), (-1.35, -0.05), (-2.75, 1.0)]
emblem = slab(crown, 0, 0.28, 0.06, 2).join(box(5.0, 0.28, 0.34, 0, 0.14, -2.0, 0.06, 2))
for x, y in ((2.8, 1.35), (0, 2.15), (-2.8, 1.35)):
    ball = lathe([(0, 0.27)] + [(0.27 * math.sin(a), 0.27 * math.cos(a)) for a in [math.pi * i / 8 for i in range(1, 8)]] + [(0, -0.27)], 16, closed=False)
    emblem.join(ball.moved(x, 0.14, y))
save("Crown", emblem.warp(lambda x, y, z: (x, z, -y)))


# ------------------------------------------------------------------ furniture round the room
save("SideTable", lathe([(0, 0.06), (0.98, 0.06), (1.02, 0.0), (0.98, -0.06), (0.16, -0.1), (0.07, -0.25), (0.07, -1.7), (0.2, -1.92), (0.66, -1.98), (0.7, -2.05), (0, -2.05)], 40, closed=False))
# A round lounge armchair, y = 0 at the floor.
save("ArmchairBody", wrap(math.radians(118), 1.85, 1.7, 0.62, 0.35, lambda t: 2.75 - 0.75 * abs(t) ** 2.4, 40, 0.28, 5))
save("ArmchairSeat", lathe([(0, 1.62), (1.3, 1.62), (1.55, 1.5), (1.6, 1.3), (1.55, 1.05), (1.3, 0.45), (0, 0.45)], 48, closed=False))
save("ArmchairBase", lathe([(0, 0.36), (1.5, 0.36), (1.5, 0.12), (1.3, 0.1), (1.3, 0), (0, 0)], 48, closed=False))

# Tumbler, tall glass and coupe, in one piece each. y = 0 at the foot.
save("Tumbler", lathe([(0, 0), (0.19, 0), (0.22, 0.04), (0.24, 0.5), (0.215, 0.5), (0.19, 0.08), (0, 0.08)], 20, closed=False))
save("Coupe", lathe([(0, 0), (0.22, 0.015), (0.03, 0.05), (0.025, 0.42), (0.1, 0.5), (0.27, 0.62), (0.3, 0.74), (0.275, 0.74), (0.24, 0.64), (0.08, 0.54), (0, 0.53)], 24, closed=False))
# Display pieces for the shelves.
save("VaseTall", lathe([(0, 0), (0.32, 0), (0.5, 0.35), (0.46, 0.9), (0.18, 1.45), (0.14, 1.85), (0.24, 2.0), (0.19, 2.0), (0.1, 1.85), (0, 1.8)], 32, closed=False))
save("VaseRound", lathe([(0, 0), (0.3, 0), (0.62, 0.3), (0.72, 0.68), (0.55, 1.05), (0.24, 1.25), (0.28, 1.36), (0.22, 1.36), (0.18, 1.25), (0, 1.2)], 32, closed=False))
save("Decanter", lathe([(0, 0), (0.42, 0), (0.46, 0.08), (0.4, 0.62), (0.16, 0.95), (0.13, 1.25), (0.2, 1.3), (0.12, 1.36), (0.2, 1.55), (0.12, 1.75), (0, 1.78)], 8, closed=False), 20)
knot = [((0.5 + 0.2 * math.cos(3 * a)) * math.cos(2 * a), 0.85 + (0.5 + 0.2 * math.cos(3 * a)) * math.sin(2 * a), 0.22 * math.sin(3 * a)) for a in [2 * math.pi * i / 90 for i in range(91)]]
save("Sculpture", tube(knot, 0.095, 10).join(box(0.9, 0.16, 0.6, 0, 0.08, 0, 0.04, 2)))
books = Shape()
for i, (w, h, lean) in enumerate(((0.24, 1.25, 0), (0.18, 1.1, 0), (0.3, 1.32, 0), (0.2, 1.0, 0), (0.26, 1.2, 0))):
    books.join(box(w, h, 0.85, -0.55 + i * 0.27, h / 2, 0, 0.03, 1))
save("Books", books)

# Planter and a big leafy plant, y = 0 at the floor.
save("Planter", lathe([(0, 0), (0.8, 0), (0.95, 0.12), (1.2, 2.1), (1.12, 2.2), (1.0, 2.1), (0.95, 1.9), (0, 1.9)], 40, closed=False))
leaves, stems = Shape(), Shape()
for i in range(30):
    turn = i * 137.5
    lift = i / 29
    base = 2.0 + lift * 3.6
    reach = 1.7 - lift * 0.7
    tip = base + 1.1 + lift * 0.7
    a = math.radians(turn)
    ex, ez = math.sin(a) * reach, math.cos(a) * reach
    stems.join(tube([(0, base - 0.4, 0), (ex * 0.35, base + (tip - base) * 0.6, ez * 0.35), (ex * 0.7, tip, ez * 0.7)], 0.035, 5))
    length, width = 1.7 - lift * 0.35, 0.62 - lift * 0.1
    rows = 7
    v, f = [], []
    for k in range(rows):
        u = k / (rows - 1)
        half = width * math.sin(math.pi * min(1, u * 0.94 + 0.05)) ** 0.75
        droop = -0.95 * u * u * length * 0.55
        for side in (-1, 0, 1):
            v.append((side * half, droop + abs(side) * half * 0.3, u * length))
    for k in range(rows - 1):
        for c in (0, 1):
            q = (k * 3 + c, k * 3 + c + 1, k * 3 + c + 4, k * 3 + c + 3)
            f.append(q)
    leaf = Shape().add(v, f).moved(ex * 0.7, tip, ez * 0.7, turn)
    leaves.join(leaf)
stems.join(tube([(0, 1.8, 0), (0.1, 3.4, 0.05), (0, 5.6, 0)], 0.09, 7))
save("PlantLeaves", leaves, 60)
save("PlantStems", stems, 60)

# An arched floor lamp; the globe is a Roblox ball at (2.1, 4.95, 0).
arc = [(0, 0.1, 0), (0, 5.4, 0)] + [(1.05 - 1.05 * math.cos(a), 5.4 + 1.3 * math.sin(a), 0) for a in [math.pi * i / 16 for i in range(1, 17)]]
save("ArcLamp", tube(arc, 0.07, 8).join(lathe([(0, 0.16), (0.85, 0.16), (0.92, 0.1), (0.92, 0), (0, 0)], 36, closed=False)))
save("GlobeLamp", lathe([(0, 0), (0.42, 0), (0.42, 0.1), (0.1, 0.16), (0.07, 0.7), (0.3, 0.82), (0.36, 0.92), (0, 0.92)], 32, closed=False))


# ------------------------------------------------------------------ grand piano
# Keys face -Z (the player's side), y = 0 at the floor, about 5 wide and 6.4 long.
def spline(points, steps=10):
    out = []
    for i in range(len(points) - 1):
        p = [points[max(0, min(len(points) - 1, i + k))] for k in (-1, 0, 1, 2)]
        for s in range(steps):
            t = s / steps
            out.append(
                tuple(
                    0.5 * (2 * p[1][c] + (p[2][c] - p[0][c]) * t + (2 * p[0][c] - 5 * p[1][c] + 4 * p[2][c] - p[3][c]) * t * t + (3 * p[1][c] - p[0][c] - 3 * p[2][c] + p[3][c]) * t**3)
                    for c in (0, 1)
                )
            )
    return out + [points[-1]]


curve = spline([(2.45, -1.6), (2.4, 0.0), (1.7, 1.3), (0.5, 2.2), (0.1, 3.1), (-0.7, 3.75), (-1.7, 3.7), (-2.35, 3.0)])
rim = [(-2.45, -1.6)] + curve + [(-2.45, 2.4)]
save("PianoBody", slab(rim, 2.15, 3.05, 0.07, 2).join(box(4.9, 0.55, 1.15, 0, 2.42, -2.15, 0.07, 2), box(0.32, 0.5, 1.1, -2.29, 2.85, -2.15, 0.08, 2), box(0.32, 0.5, 1.1, 2.29, 2.85, -2.15, 0.08, 2), box(4.6, 0.75, 0.14, 0, 3.3, -1.5, 0.04, 2)))
lid = slab([(x, z) for x, z in rim], 0, 0.12, 0.04, 1)
tilt = math.radians(34)
save("PianoLid", lid.warp(lambda x, y, z: (-2.45 + (x + 2.45) * math.cos(tilt) - y * math.sin(tilt), 3.1 + (x + 2.45) * math.sin(tilt) + y * math.cos(tilt), z)))
legs = Shape()
for x, z in ((-1.95, -1.7), (1.95, -1.7), (-1.1, 2.7)):
    legs.join(lathe([(0, 2.2), (0.24, 2.2), (0.16, 1.5), (0.1, 0.3), (0.18, 0.18), (0.18, 0), (0, 0)], 16, closed=False).moved(x, 0, z))
legs.join(tube([(1.35, 3.05, 1.2), (1.05, 5.45, 1.2)], 0.05, 6), tube([(-0.25, 2.1, -1.2), (-0.25, 0.3, -1.6)], 0.05, 6), tube([(0.25, 2.1, -1.2), (0.25, 0.3, -1.6)], 0.05, 6), box(0.9, 0.2, 0.4, 0, 0.3, -1.7, 0.05, 2))
save("PianoBrass", legs)
white, black = Shape(), Shape()
for i in range(28):
    white.join(box(0.145, 0.1, 0.8, -2.03 + i * 0.15, 2.76, -2.25, 0.02, 1))
    if i % 7 in (0, 1, 3, 4, 5) and i < 27:
        black.join(box(0.08, 0.1, 0.5, -1.955 + i * 0.15, 2.85, -2.1, 0.02, 1))
save("PianoWhite", white)
save("PianoBlack", black)
save("PianoBench", box(2.6, 0.5, 1.1, 0, 1.6, 0, 0.16, 3))

# ------------------------------------------------------------------ the dealer's side
save("DealerDais", lathe(round_rect(9.75, 13.0, 0, 0.32, 0.05, 2), 40, -20, 20))
save("DealerDaisGlow", lathe(round_rect(13.0, 13.08, 0.08, 0.2, 0.02, 1), 40, -20, 20))
save("ConsoleBody", lathe(round_rect(14.05, 15.05, 0.15, 2.7, 0.06, 2), 56, -36, 36))
save("ConsoleTop", lathe(round_rect(13.9, 15.2, 2.78, 2.96, 0.06, 3), 56, -36.6, 36.6))
save("ConsoleBrass", lathe(round_rect(13.98, 15.12, 0, 0.16, 0.02, 1), 56, -36, 36))
save("ConsoleGlow", lathe(round_rect(14.0, 15.1, 2.7, 2.78, 0.02, 1), 56, -36.2, 36.2))

# A plain disc, smoother at large sizes than Roblox's own cylinder.
save("Disc", lathe([(0, 0), (10, 0), (10, -1), (0, -1)], 160, closed=False))

# ------------------------------------------------------------------ the audience's two steps
for name, inner, outer, height in (("StepFront", 16.3, 21.12, 0.6), ("StepBack", 21.14, 26.2, 1.7)):
    save(name, lathe(round_rect(inner, outer, 0, height, 0.05, 2), 80, -61, 61))
    save(name + "Brass", lathe(round_rect(inner - 0.04, inner + 0.14, height - 0.05, height + 0.03, 0.02, 1), 80, -61, 61))
    save(name + "Glow", lathe(round_rect(inner - 0.05, inner + 0.02, height - 0.34, height - 0.22, 0.02, 1), 80, -60.8, 60.8))

# ------------------------------------------------------------------ the city outside
# Towers stand along +X from the window (x = 0); y = 0 is the lounge floor.
rng = random.Random(24)
towers, lamps = Shape(), [Shape(), Shape(), Shape()]
placed = []
for depth in (0, 1, 2):
    z = -95 - depth * 30
    while z < 95 + depth * 30:
        w = rng.uniform(9, 17)
        x = 48 + depth * 36 + rng.uniform(-5, 5)
        top = rng.uniform(-6, 15) + depth * 13
        d = rng.uniform(9, 14)
        placed.append((x, z + w / 2, w, d, top, depth))
        z += w + rng.uniform(1.5, 6)
for x, z, w, d, top, depth in placed:
    low = -46
    towers.join(box(d, top - low, w, x + d / 2, (top + low) / 2, z))
    if rng.random() < 0.45:
        towers.join(box(d * 0.6, 4, w * 0.6, x + d / 2, top + 2, z))
    tone = rng.choices((0, 1, 2), (6, 3, 2))[0]
    lit = rng.uniform(0.1, 0.34)
    pitch_y, pitch_z = 1.35 + depth * 0.45, 0.95 + depth * 0.35
    y = top - 1.4
    while y > -14 - depth * 6:
        k = int((w - 1.2) / pitch_z)
        for i in range(k):
            if rng.random() > lit:
                continue
            cz = z - (k - 1) * pitch_z / 2 + i * pitch_z
            hw, hh = pitch_z * 0.24, pitch_y * 0.24
            q = [(x - 0.08, y - hh, cz - hw), (x - 0.08, y - hh, cz + hw), (x - 0.08, y + hh, cz + hw), (x - 0.08, y + hh, cz - hw)]
            pick = tone if rng.random() < 0.85 else rng.randrange(3)
            lamps[pick].add(q, [(0, 1, 2, 3)])
        y -= pitch_y
save("CityTowers", towers, 10)
for shape, name in zip(lamps, ("CityWarm", "CityViolet", "CityCool")):
    save(name, shape, 10)


# ------------------------------------------------------------------ write the files
def main():
    changed = sys.argv[1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rows, total = [], 0
    for name, (shape, sharp) in models.items():
        mesh = bpy.data.meshes.new(name)
        # Blender is Z up; the glTF exporter turns this back into Roblox's axes.
        mesh.from_pydata([(x, -z, y) for x, y, z in shape.v], [], shape.f)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        if name.startswith("City") and name != "CityTowers":
            for face in bm.faces:
                if face.normal.x > 0:
                    face.normal_flip()
        elif name != "PlantLeaves":
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        for face in bm.faces:
            face.smooth = True
        bm.to_mesh(mesh)
        bm.free()
        mesh.set_sharp_from_angle(angle=math.radians(sharp))
        count = len(mesh.polygons)
        assert count <= MAX_TRIANGLES, f"{name} has {count} triangles"
        total += count
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        lo = [min(p[i] for p in shape.v) for i in range(3)]
        hi = [max(p[i] for p in shape.v) for i in range(3)]
        size = ", ".join(f"{b - a:.4f}" for a, b in zip(lo, hi))
        centre = ", ".join(f"{(a + b) / 2:.4f}" for a, b in zip(lo, hi))
        rows.append(f"\t{name} = {{ size = {{ {size} }}, centre = {{ {centre} }} }},")
        print(f"{name:16} {count:6}")
    os.makedirs(os.path.join(ROOT, "assets", "models"), exist_ok=True)
    for obj in bpy.context.scene.objects:
        obj.select_set(obj.name in changed)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(ROOT, "assets", "models", "changed.glb" if changed else "lounge.glb"),
        use_selection=bool(changed),
        export_format="GLB",
        export_yup=True,
        export_materials="NONE",
        export_texcoords=False,
    )
    with open(os.path.join(ROOT, "tools", "maps", "lounge-models.luau"), "w", newline="\n") as file:
        file.write("-- Written by tools/models/lounge.py. Size and centre of each mesh in assets/models/lounge.glb.\n")
        file.write("return {\n" + "\n".join(rows) + "\n}\n")
    print("total", total, "triangles in", len(models), "meshes")


if __name__ == "__main__":
    main()
