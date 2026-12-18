# Generator budynków dla Lambo Coin (Blender jako moduł Pythona: pip install bpy).
#
#   python tools/blender/build_buildings.py          # wszystkie typy
#   python tools/blender/build_buildings.py office_a # jeden typ
#
# Każdy budynek ma te same materiały, które gra podmienia:
#   Wall (kolor elewacji z palety miasta), Trim (gzymsy, ramy), Glass (szyby: UV szyby
#   wskazuje losowe pole atlasu 4x4, więc w nocy świeci tylko część okien),
#   ShopGlass (witryny na parterze), Sign (świecący pas szyldu, kolor z gry),
#   Roof (dachówka), Metal (klimatyzatory, anteny, barierki).
# Początek układu = środek podstawy budynku. Jednostki w metrach. Fasady we wszystkich
# czterech kierunkach, bo budynki stoją po obu stronach drogi.

import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "assets", "buildings")

MATERIALS = {
    "Wall": ((0.8, 0.8, 0.8, 1), 0.0, 0.8),
    "Trim": ((0.25, 0.26, 0.28, 1), 0.3, 0.5),
    "Glass": ((0.12, 0.18, 0.26, 1), 0.8, 0.08),
    "ShopGlass": ((0.05, 0.07, 0.09, 1), 0.6, 0.1),
    "Sign": ((1.0, 0.3, 0.6, 1), 0.0, 0.5),
    "Roof": ((0.55, 0.2, 0.12, 1), 0.0, 0.85),
    "Metal": ((0.6, 0.62, 0.65, 1), 0.8, 0.35),
}
MAT_ORDER = list(MATERIALS.keys())


def mat_index(name):
    return MAT_ORDER.index(name)


def make_materials():
    mats = []
    for name in MAT_ORDER:
        col, metal, rough = MATERIALS[name]
        m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        mats.append(m)
    return mats


class Builder:
    """Zbiera geometrię jednego budynku w jednym bmesh (jeden węzeł = mało draw calli)."""

    def __init__(self, seed):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.rng = random.Random(seed)

    def box(self, center, size, mat, uv_cell=None):
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        m = Matrix.Translation(Vector(center)) @ Matrix.Diagonal(Vector((size[0], size[1], size[2], 1.0)))
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = mat_index(mat)
            for loop in f.loops:
                loop[self.uv].uv = (0.5, 0.5)
        return faces

    # Szyba: cienka płytka; UV = losowe pole atlasu 4x4 (nocne światło w oknie)
    def pane(self, center, size, lit_bias=0.5):
        faces = self.box(center, size, "Glass")
        cx = self.rng.randrange(4)
        cy = self.rng.randrange(4)
        for f in faces:
            for loop in f.loops:
                loop[self.uv].uv = ((cx + 0.5) / 4.0, (cy + 0.5) / 4.0)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name + "_Mesh")
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in make_materials():
            mesh.materials.append(m)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


# ---------- Elementy ----------

def facade_windows(b, w, d, z0, z1, floor_h, win_w, win_h, spacing, depth_out=0.04, frames=True, sills=True):
    """Okna na czterech ścianach prostopadłościanu w x [-w/2, w/2], y [-d/2, d/2]."""
    floors = int((z1 - z0) / floor_h)
    for side in range(4):
        along = w if side in (0, 1) else d
        count = max(1, int(along / spacing))
        step = along / count
        for f in range(floors):
            zc = z0 + f * floor_h + floor_h * 0.55
            if zc + win_h * 0.5 > z1 - 0.2:
                continue
            for i in range(count):
                u = -along * 0.5 + step * (i + 0.5)
                if side == 0:
                    pos, sz = (u, -d * 0.5 - depth_out, zc), (win_w, 0.04, win_h)
                elif side == 1:
                    pos, sz = (u, d * 0.5 + depth_out, zc), (win_w, 0.04, win_h)
                elif side == 2:
                    pos, sz = (-w * 0.5 - depth_out, u, zc), (0.04, win_w, win_h)
                else:
                    pos, sz = (w * 0.5 + depth_out, u, zc), (0.04, win_w, win_h)
                b.pane(pos, sz)
                if frames:
                    # Rama okna: nadproże i boki z jasnego obramowania
                    if side < 2:
                        y = pos[1] + (-0.03 if side == 0 else 0.03)
                        b.box((u, y, zc + win_h * 0.5 + 0.06), (win_w + 0.2, 0.1, 0.12), "Trim")
                        if sills:
                            b.box((u, y, zc - win_h * 0.5 - 0.06), (win_w + 0.3, 0.16, 0.1), "Trim")
                    else:
                        x = pos[0] + (-0.03 if side == 2 else 0.03)
                        b.box((x, u, zc + win_h * 0.5 + 0.06), (0.1, win_w + 0.2, 0.12), "Trim")
                        if sills:
                            b.box((x, u, zc - win_h * 0.5 - 0.06), (0.16, win_w + 0.3, 0.1), "Trim")


def shop_floor(b, w, d, h=3.4):
    """Parter: witryny, pas szyldu, gzyms nad parterem, filary w narożnikach."""
    b.box((0, 0, h * 0.5), (w + 0.1, d + 0.1, h), "ShopGlass")
    b.box((0, 0, h - 0.4), (w + 0.25, d + 0.25, 0.5), "Sign")
    b.box((0, 0, h + 0.08), (w + 0.5, d + 0.5, 0.18), "Trim")
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * w * 0.5, sy * d * 0.5, h * 0.5), (0.45, 0.45, h), "Wall")
    # Słupki między witrynami
    for side in range(2):
        for i in range(1, 4):
            u = -w * 0.5 + w * i / 4
            y = (-d * 0.5 - 0.06) if side == 0 else (d * 0.5 + 0.06)
            b.box((u, y, (h - 0.7) * 0.5), (0.18, 0.12, h - 0.7), "Trim")
    return h


def roof_units(b, w, d, z):
    for _ in range(b.rng.randint(2, 4)):
        b.box((b.rng.uniform(-w * 0.3, w * 0.3), b.rng.uniform(-d * 0.3, d * 0.3), z + 0.45), (1.2, 1.0, 0.9), "Metal")
    # Attyka (murek wokół dachu)
    for sx, sy, sw, sd in ((0, -1, w, 0.25), (0, 1, w, 0.25), (-1, 0, 0.25, d), (1, 0, 0.25, d)):
        b.box((sx * w * 0.5, sy * d * 0.5, z + 0.5), (sw + 0.1, sd + 0.1, 1.0), "Trim")


def gable_roof(b, w, d, z, h):
    """Dach dwuspadowy (kalenica wzdłuż x) z bmesh."""
    bm = b.bm
    ov = 0.35
    pts = [(-w / 2 - ov, -d / 2 - ov, z), (w / 2 + ov, -d / 2 - ov, z), (w / 2 + ov, d / 2 + ov, z), (-w / 2 - ov, d / 2 + ov, z),
           (-w / 2 - ov, 0, z + h), (w / 2 + ov, 0, z + h)]
    v = [bm.verts.new(p) for p in pts]
    faces = [(v[0], v[1], v[5], v[4]), (v[2], v[3], v[4], v[5]), (v[0], v[4], v[3]), (v[1], v[2], v[5]), (v[0], v[3], v[2], v[1])]
    for idx, fv in enumerate(faces):
        f = bm.faces.new(fv)
        f.material_index = mat_index("Roof" if idx < 2 else "Wall")
        for loop in f.loops:
            loop[b.uv].uv = (0.5, 0.5)


# ---------- Typy budynków ----------

def office_a(b):
    w, d, h = 8.0, 8.0, 30.0
    z = shop_floor(b, w, d)
    b.box((0, 0, z + (h - z) * 0.5), (w, d, h - z), "Wall")
    facade_windows(b, w, d, z + 0.3, h - 0.5, 3.2, 1.3, 1.9, 2.0)
    for k in range(int((h - z) / 6.4)):
        b.box((0, 0, z + (k + 1) * 6.4), (w + 0.2, d + 0.2, 0.2), "Trim")
    roof_units(b, w, d, h)


def office_b(b):
    w, d = 7.5, 9.0
    z = shop_floor(b, w, d)
    h1 = 18.0
    b.box((0, 0, z + (h1 - z) * 0.5), (w, d, h1 - z), "Wall")
    facade_windows(b, w, d, z + 0.3, h1 - 0.3, 3.0, 1.6, 1.7, 2.4)
    b.box((0, 0, h1 + 0.1), (w + 0.3, d + 0.3, 0.25), "Trim")
    w2, d2, h2 = w * 0.7, d * 0.7, 26.0
    b.box((0, 0, h1 + (h2 - h1) * 0.5), (w2, d2, h2 - h1), "Wall")
    facade_windows(b, w2, d2, h1 + 0.3, h2 - 0.3, 3.0, 1.6, 1.7, 2.4)
    roof_units(b, w2, d2, h2)
    b.box((0, 0, h2 + 3.0), (0.15, 0.15, 6.0), "Metal")


def glass_tower(b):
    w, d, h = 9.0, 9.0, 46.0
    z = shop_floor(b, w, d, 4.0)
    b.box((0, 0, z + (h - z) * 0.5), (w - 0.2, d - 0.2, h - z), "Trim")
    # Ściana kurtynowa: duże tafle + pionowe szprosy
    facade_windows(b, w, d, z + 0.1, h - 0.3, 3.6, 2.1, 3.4, 2.25, depth_out=-0.05, frames=False)
    for side in range(4):
        for i in range(5):
            u = -w * 0.5 + w * i / 4
            if side == 0:
                b.box((u, -d * 0.5, z + (h - z) * 0.5), (0.12, 0.2, h - z), "Metal")
            elif side == 1:
                b.box((u, d * 0.5, z + (h - z) * 0.5), (0.12, 0.2, h - z), "Metal")
            elif side == 2:
                b.box((-w * 0.5, u, z + (h - z) * 0.5), (0.2, 0.12, h - z), "Metal")
            else:
                b.box((w * 0.5, u, z + (h - z) * 0.5), (0.2, 0.12, h - z), "Metal")
    b.box((0, 0, h + 1.0), (w * 0.8, d * 0.8, 2.0), "Glass")
    b.box((0, 0, h + 2.1), (w * 0.82, d * 0.82, 0.2), "Sign")


def residential(b):
    w, d, h = 8.0, 10.0, 19.0
    z = shop_floor(b, w, d)
    b.box((0, 0, z + (h - z) * 0.5), (w, d, h - z), "Wall")
    facade_windows(b, w, d, z + 0.3, h - 0.4, 2.9, 1.2, 1.5, 2.0)
    # Balkony na dłuższych ścianach (do drogi)
    floors = int((h - z) / 2.9)
    for f in range(floors):
        zb = z + f * 2.9 + 0.2
        for sx in (-1, 1):
            for i in range(2):
                u = -d * 0.25 + i * d * 0.5
                b.box((sx * (w * 0.5 + 0.55), u, zb), (1.1, 2.6, 0.15), "Trim")
                b.box((sx * (w * 0.5 + 1.08), u, zb + 0.5), (0.05, 2.6, 0.9), "Glass")
    roof_units(b, w, d, h)


def tenement(b, gable=True):
    w, d = 7.0, 9.0
    h = b.rng.uniform(10.0, 12.5)
    z = shop_floor(b, w, d, 3.2)
    b.box((0, 0, z + (h - z) * 0.5), (w, d, h - z), "Wall")
    facade_windows(b, w, d, z + 0.3, h - 0.3, 2.8, 0.9, 1.6, 1.6)
    # Gzyms pod dachem i pilastry
    b.box((0, 0, h + 0.12), (w + 0.5, d + 0.5, 0.3), "Trim")
    for sy in (-1, 1):
        for i in range(5):
            u = -w * 0.5 + w * i / 4
            b.box((u, sy * (d * 0.5 + 0.04), z + (h - z) * 0.5), (0.22, 0.1, h - z), "Wall")
    if gable:
        gable_roof(b, w, d, h + 0.25, 3.0)
        # Lukarny
        for i in range(2):
            u = -w * 0.25 + i * w * 0.5
            b.box((u, -d * 0.35, h + 1.2), (1.2, 1.2, 1.3), "Wall")
            b.pane((u, -d * 0.35 - 0.62, h + 1.2), (0.7, 0.04, 0.8))
    else:
        b.box((0, 0, h + 1.0), (w * 0.8, d * 0.8, 1.6), "Roof")
    b.box((w * 0.3, d * 0.2, h + 3.2), (0.5, 0.5, 1.4), "Trim")  # komin


def desert_tower(b):
    # Smukła wieża z uskokami i złotymi pasami
    z = shop_floor(b, 10.0, 10.0, 4.5)
    levels = [(10.0, 18.0), (8.0, 16.0), (6.2, 14.0), (4.4, 10.0)]
    for w, hh in levels:
        b.box((0, 0, z + hh * 0.5), (w, w, hh), "Wall")
        facade_windows(b, w, w, z + 0.3, z + hh - 0.3, 3.0, 1.0, 2.4, 1.6, frames=False)
        b.box((0, 0, z + hh + 0.15), (w + 0.4, w + 0.4, 0.3), "Sign")
        z += hh
    b.box((0, 0, z + 5.0), (0.3, 0.3, 10.0), "Metal")


def neo_tower(b):
    w, d, h = 8.0, 8.0, 36.0
    z = shop_floor(b, w, d)
    b.box((0, 0, z + (h - z) * 0.5), (w, d, h - z), "Wall")
    facade_windows(b, w, d, z + 0.3, h - 0.5, 3.0, 1.1, 1.4, 1.6, frames=False)
    # Neonowe pionowe pasy na narożnikach
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * (w * 0.5 + 0.05), sy * (d * 0.5 + 0.05), z + (h - z) * 0.5), (0.18, 0.18, h - z), "Sign")
    b.box((0, -d * 0.5 - 0.6, h * 0.6), (3.0, 0.3, 8.0), "Sign")  # pionowy szyld
    roof_units(b, w, d, h)


TYPES = {
    "office_a": office_a,
    "office_b": office_b,
    "glass_tower": glass_tower,
    "residential": residential,
    "tenement": lambda b: tenement(b, True),
    "tenement_flat": lambda b: tenement(b, False),
    "desert_tower": desert_tower,
    "neo_tower": neo_tower,
}


def build(key):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b = Builder(sum(ord(c) * (i + 1) for i, c in enumerate(key)))
    TYPES[key](b)
    obj = b.finish("Building")
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, key + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False, export_apply=True)
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print("%s: %d trójkątów -> %s" % (key, tris, path))


if __name__ == "__main__":
    keys = sys.argv[1:] or list(TYPES.keys())
    for k in keys:
        build(k)
