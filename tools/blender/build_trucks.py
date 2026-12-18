# Ciężarówka i laweta dla Lambo Coin (Blender jako moduł Pythona).
#   python tools/blender/build_trucks.py
# Wymiary muszą zgadzać się z lane_logic.gd: DECK_HEIGHT 2.1, TRUCK_LENGTH 11,
# CARRIER_LENGTH 15, RAMP_LENGTH 6, TRUCK_WIDTH 2.5. Przód = +Y w Blenderze (-Z w Godocie).
# Materiał "Body" gra przemalowuje (kolor kabiny / plandeki).

import math
import os

import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "assets", "vehicles")

DECK = 2.1
W = 2.5
MATS = {
    "Body": ((0.85, 0.1, 0.1, 1), 0.3, 0.35, 0),
    "Trim": ((0.08, 0.08, 0.09, 1), 0.3, 0.6, 0),
    "Glass": ((0.05, 0.08, 0.12, 1), 0.9, 0.05, 0),
    "Chrome": ((0.85, 0.86, 0.88, 1), 1.0, 0.15, 0),
    "Light": ((1.0, 0.95, 0.85, 1), 0.0, 0.3, 2.5),
    "Tail": ((1.0, 0.05, 0.03, 1), 0.0, 0.4, 1.5),
    "Rubber": ((0.03, 0.03, 0.03, 1), 0.0, 0.9, 0),
    "Metal": ((0.55, 0.57, 0.6, 1), 0.8, 0.35, 0),
    "Stripe": ((1.0, 0.7, 0.05, 1), 0.0, 0.5, 0.4),
    "Box": ((0.92, 0.92, 0.93, 1), 0.1, 0.5, 0),
}
ORDER = list(MATS.keys())


def materials():
    out = []
    for n in ORDER:
        c, metal, rough, em = MATS[n]
        m = bpy.data.materials.new(n)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = c
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        if em > 0:
            b.inputs["Emission Color"].default_value = c
            b.inputs["Emission Strength"].default_value = em
        out.append(m)
    return out


class B:
    def __init__(self):
        self.bm = bmesh.new()

    def box(self, c, s, mat, bevel=0.0, rot_x=0.0):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        v = r["verts"]
        m = Matrix.Translation(Vector(c)) @ Matrix.Rotation(rot_x, 4, "X") @ Matrix.Diagonal(Vector((s[0], s[1], s[2], 1)))
        bmesh.ops.transform(self.bm, matrix=m, verts=v)
        if bevel > 0:
            edges = list({e for vv in v for e in vv.link_edges})
            bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=2, affect="EDGES", profile=0.5)
            v = [vv for vv in self.bm.verts if not vv.tag]
        for f in self.bm.faces:
            if f.material_index == 0 and not f.tag:
                f.material_index = ORDER.index(mat)
                f.tag = True
        return r

    def cyl(self, c, r, depth, mat, seg=16):
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=depth)
        m = Matrix.Translation(Vector(c)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        bmesh.ops.transform(self.bm, matrix=m, verts=res["verts"])
        for f in self.bm.faces:
            if not f.tag:
                f.material_index = ORDER.index(mat)
                f.tag = True

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(mesh)
        for m in materials():
            mesh.materials.append(m)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for p in mesh.polygons:
            p.use_smooth = False
        return obj


def wheels(b, ys, r=0.5):
    for y in ys:
        for sx in (-1, 1):
            b.cyl((sx * 1.05, y, r), r, 0.42, "Rubber", 20)
            b.cyl((sx * 1.27, y, r), r * 0.6, 0.02, "Chrome", 16)
            b.cyl((sx * 1.29, y, r), r * 0.22, 0.03, "Trim", 10)


def cab(b, front_y):
    """Kabina z zaokrąglonymi krawędziami; dach na wysokości 2.05 (poniżej pokładu)."""
    cy = front_y - 1.25
    b.box((0, cy, 1.25), (2.45, 2.4, 1.6), "Body", bevel=0.12)
    b.box((0, front_y - 0.02, 1.62), (2.2, 0.08, 0.7), "Glass")       # przednia szyba
    for sx in (-1, 1):
        b.box((sx * 1.23, cy + 0.35, 1.62), (0.04, 1.1, 0.6), "Glass")  # boczne szyby
        b.box((sx * 1.4, front_y - 0.3, 1.55), (0.08, 0.2, 0.45), "Trim")  # lusterka
        b.box((sx * 0.85, front_y + 0.02, 0.78), (0.42, 0.06, 0.2), "Light")
    b.box((0, front_y + 0.02, 0.95), (1.3, 0.06, 0.5), "Chrome")     # grill
    b.box((0, front_y + 0.08, 0.45), (2.5, 0.22, 0.35), "Trim", bevel=0.05)  # zderzak
    b.box((0, cy, 2.06), (2.3, 2.2, 0.06), "Trim")
    b.box((0, cy - 0.2, 0.62), (2.3, 2.2, 0.3), "Trim")


def truck():
    b = B()
    L = 11.0
    front = L / 2
    cab(b, front)
    box_len = L - 2.7
    by = -L / 2 + box_len / 2
    b.box((0, by, 0.82 + (DECK - 0.82) / 2), (W, box_len, DECK - 0.82), "Box", bevel=0.06)
    for i in range(9):  # przetłoczenia na burtach
        y = -L / 2 + 0.4 + i * (box_len - 0.8) / 8
        for sx in (-1, 1):
            b.box((sx * (W / 2 + 0.01), y, 1.45), (0.03, 0.08, DECK - 0.95), "Metal")
    b.box((0, by, DECK - 0.015), (W + 0.02, box_len, 0.03), "Metal")  # dach naczepy
    b.box((0, 0, 0.6), (2.0, L, 0.25), "Trim")                         # rama
    b.box((0, -L / 2 - 0.02, 1.45), (W - 0.1, 0.04, DECK - 1.0), "Metal")  # drzwi z tyłu
    for sx in (-1, 1):
        b.box((sx * 0.95, -L / 2 - 0.04, 0.85), (0.35, 0.06, 0.18), "Tail")
        b.box((sx * 0.1, -L / 2 - 0.05, 1.45), (0.05, 0.05, 1.0), "Chrome")
    wheels(b, [front - 1.2, -L / 2 + 2.4, -L / 2 + 1.2])
    return b.finish("Truck")


def carrier():
    b = B()
    L, R = 15.0, 6.0
    front = L / 2
    cab(b, front)
    deck_len = L - R
    dy = front - deck_len / 2
    b.box((0, dy, DECK - 0.06), (W, deck_len, 0.12), "Metal")          # górny pokład
    for sx in (-1, 1):
        b.box((sx * (W / 2), dy, DECK + 0.02), (0.08, deck_len, 0.12), "Stripe")
        for k in range(5):
            y = front - 0.6 - k * (deck_len - 1.0) / 4
            b.box((sx * 1.1, y, (DECK + 0.85) / 2), (0.12, 0.12, DECK - 0.85), "Metal")
    b.box((0, 1.5 - L / 2 + (L - 3) / 2, 0.75), (2.2, L - 3.0, 0.22), "Trim")  # dolny pokład
    # Najazd od ziemi do pokładu
    rl = math.hypot(R, DECK)
    b.box((0, -L / 2 + R / 2, DECK / 2), (W, rl, 0.1), "Metal", rot_x=math.atan2(DECK, R))
    for k in range(6):
        t = (k + 0.5) / 6
        b.box((0, -L / 2 + R * t, DECK * t + 0.07), (W, 0.1, 0.05), "Stripe")
    for sx in (-1, 1):
        b.box((sx * 0.95, -L / 2 + 0.05, 0.3), (0.3, 0.06, 0.15), "Tail")
    wheels(b, [front - 1.2, 1.0, -0.2, -L / 2 + 1.6])
    return b.finish("Carrier")


def export(fn, name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obj = fn()
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB")
    print("%s: %d ścian -> %s" % (name, len(obj.data.polygons), path))


if __name__ == "__main__":
    export(truck, "truck")
    export(carrier, "carrier")
