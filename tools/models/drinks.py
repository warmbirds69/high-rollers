"""Builds the chip shop's drinks from code, with Blender's Python module.

    pip install bpy==5.3.1 pillow
    python tools/models/drinks.py           (from the repo root)

Writes assets/models/drinks.glb, assets/models/drink-labels.png (the printed labels) and
tools/models/drink-sizes.luau. Upload the .glb as one Model asset and the .png as an Image asset,
copy the ids into tools/models/drink-mesh-ids.luau, then run `lune run tools/models/drinks` to pack
the drinks into src/shared/Models/Drinks.rbxm.

Every drink stands on y = 0 with its middle at the origin, in studs, and its label faces -Z.
Liquids aren't modelled: the game draws them, so they can drain (client DrinkModels).
The lids, straws, cans and boxes are plain parts, added by tools/models/drinks.luau.
Everything here is soda or grape juice, is labelled that way and must look that way (Roblox rules).
"""

import math
import os

import bpy  # first: it provides bmesh

import bmesh  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GOLD, CREAM, NIGHT = (222, 178, 86), (250, 240, 214), (30, 18, 46)
models = {}  # name -> (verts, faces, uvs per vertex or None)


def lathe(outline, seg=80, wobble=None, closed=True):
    """Turns an outline of (radius, y) round the Y axis. wobble(angle, r, y) returns a new (r, y)."""
    verts, faces, n = [], [], len(outline)
    for i in range(seg):
        a = math.tau * i / seg
        for r, y in outline:
            if wobble:
                r, y = wobble(a, r, y)
            verts.append((r * math.sin(a), y, r * math.cos(a)))
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(n if closed else n - 1):
            m = (k + 1) % n
            faces.append((i * n + k, j * n + k, j * n + m, i * n + m))
    return verts, faces


def patch(radius, y0, y1, half, uv):
    """A curved label of the given half angle facing -Z, showing the uv box (left, top, right, bottom)."""
    verts, faces, uvs, n = [], [], [], 28
    for i in range(n + 1):
        t = i / n
        a = math.pi - half * (1 - 2 * t)  # read from the front, left to right
        for y, v in ((y0, uv[3]), (y1, uv[1])):
            verts.append((radius * math.sin(a), y, radius * math.cos(a)))
            uvs.append((uv[0] + (uv[2] - uv[0]) * t, 1 - v))
    for i in range(n):
        faces.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
    return verts, faces, uvs


# ------------------------------------------------------------------ the soda label (cup and can)
models["MugLabel"] = patch(0.612, 0.52, 1.22, 0.62, (0, 0, 0.5, 1))

# ------------------------------------------------------------------ the grape juice label (juice box)
models["BottleLabel"] = patch(0.469, 0.26, 1.06, 1.05, (0.5, 0, 1, 1))

# ------------------------------------------------------------------ the see-through cup (stretched to twice this size)
models["FizzGlass"] = lathe(
    [(0.001, 0.0), (0.2, 0.0), (0.225, 0.02), (0.232, 0.1), (0.24, 0.2), (0.285, 0.78), (0.275, 0.8), (0.25, 0.775),
     (0.215, 0.7), (0.215, 0.24), (0.19, 0.19), (0.001, 0.18)],
    48, lambda a, r, y: (r - (0.014 * (0.5 + 0.5 * math.cos(a * 8)) if r > 0.21 and 0.02 < y < 0.22 else 0), y), False,
)


# ------------------------------------------------------------------ the printed labels
def font(size, bold=True):
    return ImageFont.truetype(f"/usr/share/fonts/truetype/liberation/LiberationSerif-{'Bold' if bold else 'Regular'}.ttf", size)


def middle(d, x, y, text, size, fill, track=0):
    f = font(size)
    width = sum(d.textlength(c, f) + track for c in text) - track
    x -= width / 2
    for c in text:
        d.text((x, y), c, fill, f, "lm")
        x += d.textlength(c, f) + track


def crown(d, cx, cy, w, fill):
    h = w * 0.6
    d.polygon([(cx - w / 2, cy + h / 2), (cx - w / 2, cy - h * 0.3), (cx - w / 4, cy + h * 0.1), (cx, cy - h / 2),
               (cx + w / 4, cy + h * 0.1), (cx + w / 2, cy - h * 0.3), (cx + w / 2, cy + h / 2)], fill)
    for x, y in ((-w / 2, -h * 0.38), (0, -h * 0.6), (w / 2, -h * 0.38)):
        r = w * 0.07
        d.ellipse((cx + x - r, cy + y - r, cx + x + r, cy + y + r), fill)


def labels():
    im = Image.new("RGB", (1024, 512), NIGHT)
    d = ImageDraw.Draw(im)
    # Soda: black and gold.
    d.rectangle((0, 0, 511, 511), NIGHT)
    d.rectangle((14, 14, 497, 497), outline=GOLD, width=8)
    d.rectangle((32, 32, 479, 479), outline=GOLD, width=2)
    crown(d, 256, 118, 120, GOLD)
    middle(d, 256, 258, "SODA", 150, CREAM, 6)
    middle(d, 256, 372, "ICE COLD", 46, GOLD, 10)
    middle(d, 256, 432, "HIGH ROLLERS", 34, GOLD, 5)
    # Juice: cream with a bunch of grapes.
    d.rectangle((512, 0, 1023, 511), CREAM)
    d.rectangle((512, 0, 1023, 26), GOLD)
    d.rectangle((512, 485, 1023, 511), GOLD)
    d.rectangle((512, 34, 1023, 37), NIGHT)
    d.rectangle((512, 474, 1023, 477), NIGHT)
    for row, count in enumerate((5, 4, 3, 2, 1)):
        for i in range(count):
            x, y = 768 + (i - (count - 1) / 2) * 38, 104 + row * 31
            d.ellipse((x - 20, y - 20, x + 20, y + 20), (108, 48, 168), CREAM, 2)
            d.ellipse((x - 11, y - 12, x - 3, y - 4), (196, 156, 236))
    d.line((768, 92, 776, 58), (92, 70, 40), 7)
    d.ellipse((778, 54, 836, 82), (74, 126, 62))
    middle(d, 768, 298, "SPARKLING", 58, NIGHT, 5)
    middle(d, 768, 366, "GRAPE JUICE", 58, (92, 38, 146), 2)
    middle(d, 768, 432, "HIGH ROLLERS", 32, (150, 108, 34), 5)
    im.save(os.path.join(ROOT, "assets", "models", "drink-labels.png"))


def main():
    labels()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rows = []
    for name, shape in models.items():
        verts, faces = shape[0], shape[1]
        mesh = bpy.data.meshes.new(name)
        # Blender is Z up; the glTF exporter turns this back into Roblox's axes.
        mesh.from_pydata([(x, -z, y) for x, y, z in verts], [], faces)
        if len(shape) == 3:
            layer = mesh.uv_layers.new()
            for loop in mesh.loops:
                layer.data[loop.index].uv = shape[2][loop.vertex_index]
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        if len(shape) == 2:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        for face in bm.faces:
            face.smooth = True
        bm.to_mesh(mesh)
        bm.free()
        mesh.set_sharp_from_angle(angle=math.radians(40))
        assert len(mesh.polygons) < 20000, f"{name} is too heavy for Roblox"
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, mesh))
        points = [(v.co.x, v.co.z, -v.co.y) for v in mesh.vertices]
        lo = [min(p[i] for p in points) for i in range(3)]
        hi = [max(p[i] for p in points) for i in range(3)]
        size = ", ".join(f"{b - a:.4f}" for a, b in zip(lo, hi))
        centre = ", ".join(f"{(a + b) / 2:.4f}" for a, b in zip(lo, hi))
        rows.append(f"\t{name} = {{ size = {{ {size} }}, centre = {{ {centre} }} }},")
        print(f"{name:12} {len(mesh.polygons):6}")
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(ROOT, "assets", "models", "drinks.glb"),
        export_format="GLB",
        export_yup=True,
        export_materials="NONE",
        export_texcoords=True,
    )
    with open(os.path.join(ROOT, "tools", "models", "drink-sizes.luau"), "w", newline="\n") as file:
        file.write("-- Written by tools/models/drinks.py. Size and centre of each mesh in drinks.glb.\n")
        file.write("return {\n" + "\n".join(rows) + "\n}\n")


if __name__ == "__main__":
    main()
