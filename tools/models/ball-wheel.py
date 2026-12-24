"""Builds the Stop the Ball wheel's meshes, from code, with Blender's Python module.

    pip install bpy==5.3.1
    python tools/models/ball-wheel.py       (from the repo root)

Writes assets/models/ball-wheel.glb and tools/models/ball-wheel-sizes.luau. Upload the .glb as
one Model asset, copy the mesh ids into tools/models/ball-wheel-mesh-ids.luau, then run
`lune run tools/models/ball-wheel` to pack the wheel into src/shared/Models/BallWheel.rbxm.

The measurements match StopTheBall.WHEEL (src/shared/Games/StopTheBall.luau). Y is up; the
wheel stands on y = 0 with its middle at the origin, and angle 0 is +X.
"""

import math
import os

import bpy  # first: it provides bmesh

import bmesh  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SEG = 128
models = {}


def lathe(outline, a0=0.0, a1=math.tau, seg=SEG):
    """Turns a closed outline of (radius, y) round the Y axis."""
    full = a1 - a0 >= math.tau - 1e-6
    rings = seg if full else seg + 1
    n = len(outline)
    verts, faces = [], []
    for i in range(rings):
        a = a0 + (a1 - a0) * i / seg
        verts += [(r * math.cos(a), y, r * math.sin(a)) for r, y in outline]
    for i in range(seg):
        j = (i + 1) % rings
        for k in range(n):
            m = (k + 1) % n
            faces.append((i * n + k, j * n + k, j * n + m, i * n + m))
    if not full:
        faces += [tuple(range(n)), tuple(range((rings - 1) * n, rings * n))]
    return verts, faces


def join(*shapes):
    verts, faces = [], []
    for v, f in shapes:
        base = len(verts)
        verts += v
        faces += [tuple(base + i for i in face) for face in f]
    return verts, faces


def ring(r, y, thick):
    """A round gold wire at radius r."""
    return lathe([(r + thick * math.cos(a), y + thick * math.sin(a)) for a in [math.tau * i / 10 for i in range(10)]])


def arc(cx, cy, r, d0, d1, n=5):
    return [
        (cx + r * math.cos(math.radians(d0 + (d1 - d0) * i / n)), cy + r * math.sin(math.radians(d0 + (d1 - d0) * i / n)))
        for i in range(n + 1)
    ]


def bulbs(first):
    out = []
    for i in range(first, 32, 2):
        a = math.tau * i / 32
        cx, cz, r, seg = 7.42 * math.cos(a), 7.42 * math.sin(a), 0.13, 12
        verts, faces = [(cx, 1.08 + r, cz)], []
        for k in range(1, 5):
            t = math.pi / 2 * k / 4
            for s in range(seg):
                b = math.tau * s / seg
                verts.append((cx + r * math.sin(t) * math.cos(b), 1.08 + r * math.cos(t), cz + r * math.sin(t) * math.sin(b)))
        faces += [(0, 1 + (s + 1) % seg, 1 + s) for s in range(seg)]
        for k in range(3):
            for s in range(seg):
                p, q = 1 + k * seg, 1 + (k + 1) * seg
                faces.append((p + s, p + (s + 1) % seg, q + (s + 1) % seg, q + s))
        out.append((verts, faces))
    return join(*out)


# The outer shell: a rounded lacquer rim that curls down into the track.
models["Shell"] = lathe(
    [(7.35, 0)] + arc(7.4, 0.4, 0.4, -90, 0) + arc(7.45, 0.75, 0.35, 0, 90) + arc(7.2, 0.9, 0.2, 90, 180) + [(6.98, 0.72), (6.98, 0)]
)
# Where the balls race, curling up at the outside and down towards the lanes.
models["Track"] = lathe([(6.99, 0.02), (6.99, 0.84), (6.9, 0.76), (6.78, 0.72), (6.35, 0.72), (6.15, 0.7), (6.02, 0.62), (6.02, 0.02)])
models["LaneOut"] = lathe([(5.98, 0.02), (5.98, 0.28), (5.325, 0.28), (5.325, 0.02)])
models["LaneMid"] = lathe([(5.325, 0.02), (5.325, 0.28), (4.675, 0.28), (4.675, 0.02)])
models["LaneIn"] = lathe([(4.675, 0.02), (4.675, 0.28), (3.9, 0.28), (3.9, 0.02)])
# The middle: a dark dish rising to the stand for the House Prize.
models["Dish"] = lathe([(3.86, 0.02), (3.86, 0.44), (3.6, 0.45), (3.1, 0.5), (2.72, 0.62), (2.72, 0.02)])
models["Stand"] = lathe([(2.7, 0.02), (2.7, 0.58)] + arc(2.6, 0.55, 0.1, 0, 90) + [(0.01, 0.65), (0.01, 0.02)])
models["Gold"] = join(
    ring(7.72, 0.98, 0.07),
    ring(7.02, 0.98, 0.05),
    ring(6.0, 0.63, 0.06),
    ring(5.325, 0.285, 0.03),
    ring(4.675, 0.285, 0.03),
    ring(3.88, 0.45, 0.07),
    ring(2.7, 0.63, 0.06),
    lathe([(7.55, 0), (7.86, 0), (7.86, 0.09), (7.55, 0.12)]),
)
models["BulbsA"] = bulbs(0)
models["BulbsB"] = bulbs(1)
# The target lies across the lanes at angle 0 and is turned by the game.
models["TargetGlow"] = lathe([(3.93, 0.284), (3.93, 0.3), (5.95, 0.3), (5.95, 0.284)], -0.13, 0.13, 16)
models["TargetLine"] = lathe([(3.93, 0.284), (3.93, 0.312), (5.95, 0.312), (5.95, 0.284)], -0.028, 0.028, 4)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rows = []
    for name, (verts, faces) in models.items():
        mesh = bpy.data.meshes.new(name)
        # Blender is Z up; the glTF exporter turns this back into Roblox's axes.
        mesh.from_pydata([(x, -z, y) for x, y, z in verts], [], faces)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        for face in bm.faces:
            face.smooth = True
        bm.to_mesh(mesh)
        bm.free()
        mesh.set_sharp_from_angle(angle=math.radians(35))
        assert len(mesh.polygons) < 20000, f"{name} is too heavy for Roblox"
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, mesh))
        lo = [min(p[i] for p in verts) for i in range(3)]
        hi = [max(p[i] for p in verts) for i in range(3)]
        size = ", ".join(f"{b - a:.4f}" for a, b in zip(lo, hi))
        centre = ", ".join(f"{(a + b) / 2:.4f}" for a, b in zip(lo, hi))
        rows.append(f"\t{name} = {{ size = {{ {size} }}, centre = {{ {centre} }} }},")
        print(f"{name:12} {len(mesh.polygons):6}")
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(ROOT, "assets", "models", "ball-wheel.glb"),
        export_format="GLB",
        export_yup=True,
        export_materials="NONE",
        export_texcoords=False,
    )
    with open(os.path.join(ROOT, "tools", "models", "ball-wheel-sizes.luau"), "w", newline="\n") as file:
        file.write("-- Written by tools/models/ball-wheel.py. Size and centre of each mesh in ball-wheel.glb.\n")
        file.write("return {\n" + "\n".join(rows) + "\n}\n")


main()
