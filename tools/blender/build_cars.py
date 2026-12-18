# Generator modeli aut dla Lambo Coin (Blender 5.x jako moduł Pythona: pip install bpy).
#
#   python tools/blender/build_cars.py            # wszystkie auta
#   python tools/blender/build_cars.py toro_verde # jedno auto
#
# Każde auto powstaje z tego samego szablonu i ma te same nazwy węzłów i materiałów,
# więc gra może je podmieniać bez zmian w kodzie:
#   Body (materiał "Paint" = lakier zmieniany w garażu), Glass, Trim, Chrome,
#   HeadLights, BrakeLights, Blinker_L, Blinker_R, Wheel_FL/FR/RL/RR (środek koła = oś).
# Przód auta jest w stronę -Z w Godocie (+Y w Blenderze), jednostki w metrach.

import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "assets", "cars")

# ---------- Specyfikacje aut ----------
# t = pozycja wzdłuż auta: 0 = tył, 1 = przód.
# L, W, H: długość, szerokość, wysokość [m]; wb: rozstaw osi; r: promień koła.
# clear: prześwit; nose/hood/belt/tail: wysokości przodu, maski, linii okien, tyłu.
# rw0 / roof0 / roof1 / ws0: początek tylnej szyby, początek i koniec dachu, dół przedniej szyby.
# gh: szerokość kabiny względem nadwozia; front_axle: położenie przedniej osi (t).
# style: rim (5/10/Y), wing, spoiler, side_intake, exhaust (liczba), quad_lights.

CARS = {
    "pchelka": dict(name="Pchełka", L=3.60, W=1.66, H=1.50, wb=2.32, r=0.29, clear=0.14,
                    nose=0.62, hood=0.86, belt=0.95, tail=0.92, rw0=0.04, roof0=0.10, roof1=0.62, ws0=0.80,
                    gh=0.80, front_axle=0.83, rim=5, exhaust=1, paint=(0.85, 0.85, 0.80)),
    "iskra_gti": dict(name="Iskra GTi", L=4.28, W=1.79, H=1.45, wb=2.63, r=0.32, clear=0.13,
                      nose=0.60, hood=0.84, belt=0.93, tail=0.90, rw0=0.05, roof0=0.14, roof1=0.60, ws0=0.76,
                      gh=0.78, front_axle=0.82, rim=5, exhaust=2, spoiler=True, paint=(0.75, 0.05, 0.06)),
    "sedan_rs": dict(name="Sedan RS", L=4.54, W=1.80, H=1.41, wb=2.63, r=0.33, clear=0.12,
                     nose=0.58, hood=0.80, belt=0.90, tail=0.92, rw0=0.17, roof0=0.30, roof1=0.62, ws0=0.76,
                     gh=0.76, front_axle=0.80, rim=10, exhaust=2, paint=(0.08, 0.12, 0.30)),
    "kaze_r": dict(name="Kaze R", L=4.71, W=1.90, H=1.37, wb=2.78, r=0.34, clear=0.12,
                   nose=0.55, hood=0.80, belt=0.88, tail=0.92, rw0=0.12, roof0=0.30, roof1=0.60, ws0=0.74,
                   gh=0.74, front_axle=0.81, rim=10, exhaust=4, wing=True, quad_lights=True, paint=(0.55, 0.57, 0.60)),
    "stallion_v8": dict(name="Stallion V8", L=4.79, W=1.92, H=1.38, wb=2.72, r=0.34, clear=0.13,
                        nose=0.66, hood=0.88, belt=0.92, tail=0.92, rw0=0.13, roof0=0.28, roof1=0.55, ws0=0.68,
                        gh=0.72, front_axle=0.81, rim=5, exhaust=4, spoiler=True, paint=(0.90, 0.55, 0.05)),
    "stuttgart_9": dict(name="Stuttgart 9", L=4.52, W=1.85, H=1.30, wb=2.45, r=0.34, clear=0.12,
                        nose=0.58, hood=0.72, belt=0.86, tail=0.86, rw0=0.08, roof0=0.36, roof1=0.58, ws0=0.72,
                        gh=0.70, front_axle=0.80, rim=5, exhaust=2, spoiler=True, paint=(0.92, 0.92, 0.93)),
    "toro_verde": dict(valley=0.04, fender=0.9, name="Toro Verde", L=4.52, W=1.93, H=1.17, wb=2.62, r=0.34, clear=0.11,
                       nose=0.42, hood=0.66, belt=0.80, tail=0.88, rw0=0.18, roof0=0.40, roof1=0.56, ws0=0.74,
                       gh=0.64, front_axle=0.80, rim=10, exhaust=2, side_intake=True, spoiler=True,
                       paint=(0.18, 0.80, 0.10)),
    "cavallo_rosso": dict(valley=0.09, fender=1.0, name="Cavallo Rosso", L=4.61, W=1.98, H=1.21, wb=2.65, r=0.34, clear=0.11,
                          nose=0.50, hood=0.68, belt=0.82, tail=0.90, rw0=0.16, roof0=0.32, roof1=0.48, ws0=0.64,
                          gh=0.64, front_axle=0.80, rim=5, exhaust=3, side_intake=True, spoiler=True,
                          paint=(0.80, 0.03, 0.03)),
    "woking_sport": dict(valley=0.025, fender=0.5, name="Woking Sport", L=4.54, W=1.93, H=1.19, wb=2.67, r=0.34, clear=0.11,
                         nose=0.40, hood=0.64, belt=0.80, tail=0.84, rw0=0.24, roof0=0.46, roof1=0.64, ws0=0.82,
                         gh=0.62, front_axle=0.80, rim=10, exhaust=2, side_intake=True, wing=True,
                         paint=(1.0, 0.42, 0.02)),
    "spektr": dict(valley=0.02, fender=0.4, name="Spektr", L=4.61, W=2.03, H=1.21, wb=2.70, r=0.35, clear=0.10,
                   nose=0.36, hood=0.58, belt=0.86, tail=0.98, rw0=0.20, roof0=0.40, roof1=0.56, ws0=0.78,
                   gh=0.62, front_axle=0.80, rim=10, exhaust=1, side_intake=True, wing=True,
                   paint=(0.92, 0.93, 0.95)),
    "vento": dict(valley=0.03, fender=0.7, name="Vento", L=4.60, W=2.04, H=1.10, wb=2.80, r=0.35, clear=0.10,
                  nose=0.36, hood=0.58, belt=0.74, tail=0.82, rw0=0.24, roof0=0.40, roof1=0.58, ws0=0.72,
                  gh=0.58, front_axle=0.80, rim=10, exhaust=4, side_intake=True, spoiler=True,
                  paint=(0.10, 0.12, 0.16)),
    "molsheim_16": dict(valley=0.11, fender=1.0, name="Molsheim 16", L=4.54, W=2.04, H=1.25, wb=2.71, r=0.36, clear=0.11,
                        nose=0.58, hood=0.76, belt=0.86, tail=0.96, rw0=0.20, roof0=0.36, roof1=0.60, ws0=0.74,
                        gh=0.62, front_axle=0.80, rim=10, exhaust=4, side_intake=True, spoiler=True,
                        paint=(0.05, 0.15, 0.55)),
}

STATIONS = 80


# ---------- Materiały ----------

def make_material(name, color, metallic=0.0, roughness=0.5, emission=None, coat=0.0, alpha=1.0, strength=4.0):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if coat > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.03
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.surface_render_method = "BLENDED"
    return mat


def materials(paint):
    return {
        "Paint": make_material("Paint", paint, metallic=0.6, roughness=0.22, coat=1.0),
        "Glass": make_material("Glass", (0.02, 0.025, 0.035), metallic=0.2, roughness=0.04),
        "Trim": make_material("Trim", (0.008, 0.008, 0.009), roughness=0.85),
        "Carbon": make_material("Carbon", (0.035, 0.035, 0.04), metallic=0.3, roughness=0.3, coat=0.8),
        "Chrome": make_material("Chrome", (0.9, 0.9, 0.92), metallic=1.0, roughness=0.08),
        "Rim": make_material("Rim", (0.62, 0.63, 0.66), metallic=1.0, roughness=0.25),
        "Rubber": make_material("Rubber", (0.025, 0.025, 0.027), roughness=0.9),
        "Caliper": make_material("Caliper", (0.85, 0.65, 0.05), roughness=0.4),
        "HeadLight": make_material("HeadLight", (0.9, 0.92, 1.0), roughness=0.1, emission=(0.9, 0.95, 1.0), strength=2.5),
        "BrakeLight": make_material("BrakeLight", (0.6, 0.02, 0.02), roughness=0.2, emission=(1.0, 0.02, 0.01), strength=1.2),
        "Blinker": make_material("Blinker", (0.9, 0.45, 0.02), roughness=0.2, emission=(1.0, 0.45, 0.0), strength=2.0),
    }


# ---------- Pomocnicze ----------

def lerp(a, b, f):
    return a + (b - a) * f


def smooth(f):
    f = max(0.0, min(1.0, f))
    return f * f * (3 - 2 * f)


def interp(keys, t):
    """Interpolacja wygładzona między kluczami [(t, value), ...] posortowanymi rosnąco."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t <= t1:
            return lerp(v0, v1, smooth((t - t0) / (t1 - t0)))
    return keys[-1][1]


def link(obj, parent=None):
    bpy.context.scene.collection.objects.link(obj)
    if parent:
        obj.parent = parent
    return obj


def mesh_object(name, bm, mat, parent=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return link(obj, parent)


def apply_modifiers(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    old = obj.data
    obj.modifiers.clear()
    obj.data = me
    bpy.data.meshes.remove(old)


# ---------- Nadwozie ----------

def section(spec, t):
    """Przekrój nadwozia w punkcie t: (połowa szerokości, dół, linia okien, dach, połowa szer. kabiny)."""
    s = spec
    hw = s["W"] * 0.5
    fa = s["front_axle"]
    ra = fa - s["wb"] / s["L"]
    # Szerokość: delikatne przewężenie przy końcach, poszerzenie nad kołami
    width = interp([(0.0, 0.80), (0.05, 0.95), (ra, 1.0), (0.5, 0.97), (fa, 1.0), (0.95, 0.94), (1.0, 0.78)], t) * hw
    bottom = interp([(0.0, s["clear"] + 0.16), (0.07, s["clear"]), (0.93, s["clear"]), (1.0, s["clear"] + 0.12)], t)
    belt = interp([
        (0.0, s["tail"] - 0.10), (0.04, s["tail"]), (s["rw0"], s["belt"] + (s["tail"] - s["belt"]) * 0.4),
        (s["roof0"], s["belt"]), (s["ws0"], s["hood"] + (s["belt"] - s["hood"]) * 0.6),
        (fa, s["hood"] - 0.02), (0.96, s["nose"]), (1.0, s["nose"] - 0.12)], t)
    crown = 0.035
    top = interp([
        (0.0, belt + 0.0), (s["rw0"], belt + crown), (s["roof0"], s["H"]), (s["roof1"], s["H"]),
        (s["ws0"], belt + crown), (1.0, belt)], t)
    top = max(top, belt + 0.005)
    in_cabin = s["rw0"] < t < s["ws0"]
    gw = interp([(s["rw0"] - 0.04, 0.86), (s["roof0"], s["gh"]), (s["roof1"], s["gh"]), (s["ws0"] + 0.04, 0.86)], t)
    if not in_cabin:
        gw = 0.86
    return width, bottom, belt, top, gw * width


def fender_top(spec, t):
    """Wysokość błotnika nad kołem: błotniki wystają ponad maskę jak w supersamochodach."""
    fa = spec["front_axle"]
    ra = fa - spec["wb"] / spec["L"]
    # Szerszy, łagodny garb (kosinus) zamiast ostrego guza; "fender" = jak mocno wystaje
    reach = spec["r"] * 2.4 / spec["L"]
    need = spec["r"] * 2.0 + 0.06 * spec.get("fender", 0.8)
    bump = 0.0
    for a in (fa, ra):
        d = abs(t - a) / reach
        if d < 1.0:
            bump = max(bump, need * (0.5 + 0.5 * math.cos(math.pi * d)) ** 0.6)
    return bump


def profile(spec, t):
    w, b, belt, top, gw = section(spec, t)
    shoulder = max(belt, fender_top(spec, t))
    rise = shoulder - b
    cab = top - belt
    # Prawa połowa: od środka spodu do środka dachu. Punkty "podpierające" trzymają
    # ostre krawędzie (próg, bark) po wygładzeniu Subdivision Surface.
    # Kabina (szyby) i maska między błotnikami; płynne przejście zależne od wysokości kabiny
    k = max(0.0, min(1.0, (cab - 0.04) / 0.15))
    cabin_pts = [
        (min(gw * 1.06, w * 0.86), max(belt + cab * 0.04, shoulder - 0.01)),
        (gw, belt + cab * 0.16),
        (gw * 0.88, belt + cab * 0.74),
        (gw * 0.55, top),
    ]
    # Maska: środek najwyżej o "valley" niżej niż błotniki (bez głębokiej doliny między nimi)
    htop = max(top, shoulder - spec.get("valley", 0.05))
    hood_pts = [
        (w * 0.82, shoulder - 0.015),
        (w * 0.66, lerp(shoulder, htop, 0.6)),
        (w * 0.45, lerp(shoulder, htop, 0.92)),
        (w * 0.22, htop),
    ]
    mid = [(lerp(hx, cx, k), lerp(hz, cz, k)) for (hx, hz), (cx, cz) in zip(hood_pts, cabin_pts)]
    return [
        (0.0, b),
        (w * 0.88, b),
        (w * 0.97, b + 0.03),
        (w, b + rise * 0.30),
        (w, b + rise * 0.72),
        (w * 0.985, shoulder - 0.03),
        (w * 0.93, shoulder),
    ] + mid + [(0.0, lerp(htop, top, k))]


GLASS_SIDE = (8,)       # segment 8-9: szyba boczna
GLASS_TOP = (8, 9, 10)  # segmenty 8..11: szyba przednia/tylna


def face_material(spec, t, seg):
    s = spec
    ws_top = s["roof1"]
    if s["roof1"] + 0.005 < t < s["ws0"] - 0.005 and seg in GLASS_TOP:
        return "Glass"
    if s["rw0"] + 0.005 < t < s["roof0"] - 0.005 and seg in GLASS_TOP:
        return "Glass"
    # Boczne okna z cienkim słupkiem B
    if s["rw0"] + 0.05 < t < s["ws0"] - 0.02 and seg in GLASS_SIDE:
        mid = lerp(s["roof0"], s["roof1"], 0.45)
        if abs(t - mid) > 0.008:
            return "Glass"
    if seg == 0:
        return "Trim"  # spód
    return "Paint"


def build_body(spec, mats, parent):
    L = spec["L"]
    bm = bmesh.new()
    rings = []
    ts = [i / (STATIONS - 1) for i in range(STATIONS)]
    for t in ts:
        prof = profile(spec, t)
        y = (t - 0.5) * L
        right = [bm.verts.new((x, y, z)) for (x, z) in prof]
        left = [bm.verts.new((-x, y, z)) for (x, z) in reversed(prof[1:-1])]
        rings.append(right + left)  # obwód: środek spodu -> prawa -> dach -> lewa
    n = len(rings[0])
    half = len(profile(spec, 0.5))
    mat_index = {"Paint": 0, "Glass": 1, "Trim": 2}
    for i in range(len(rings) - 1):
        tm = (ts[i] + ts[i + 1]) * 0.5
        for j in range(n):
            k = (j + 1) % n
            f = bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            # Numer segmentu w połówce profilu (lewa strona lustrzanie)
            seg = j if j < half - 1 else (n - 1 - j)
            f.material_index = mat_index[face_material(spec, tm, seg)]
    # Czarny dolny pas z przodu (splitter) i z tyłu (dyfuzor)
    for f in bm.faces:
        c = f.calc_center_median()
        if (c.y > L * 0.5 - 0.30 and c.z < spec["clear"] + 0.20) or (c.y < -L * 0.5 + 0.30 and c.z < spec["clear"] + 0.22):
            f.material_index = mat_index["Trim"]
    # Zaokrąglone dekle: pierścień zmniejszony do środka
    for ring, sign in ((rings[0], -1), (rings[-1], 1)):
        c = sum((v.co for v in ring), Vector()) / len(ring)
        inner = [bm.verts.new(c + (v.co - c) * 0.55 + Vector((0, sign * 0.04, 0))) for v in ring]
        for j in range(n):
            k = (j + 1) % n
            f = bm.faces.new((ring[j], ring[k], inner[k], inner[j]) if sign > 0 else (ring[k], ring[j], inner[j], inner[k]))
            f.material_index = 0
        cap = bm.faces.new(inner if sign > 0 else list(reversed(inner)))
        cap.material_index = 0
    # Ostre linie charakteru: próg (1-2) i linia barku (4-5)
    crease_pairs = set()
    for ring in rings:
        for a, b2 in ((2, 3), (5, 6)):
            crease_pairs.add((ring[a], ring[b2]))
            crease_pairs.add((ring[n - a], ring[n - b2]))
    longitudinal = []
    for i in range(len(rings) - 1):
        for j in (2, 5, 6, n - 2, n - 5, n - 6):
            longitudinal.append((rings[i][j], rings[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj_name = "Body"
    crease_edges = []
    for va, vb in longitudinal:
        e = bm.edges.get((va, vb))
        if e:
            crease_edges.append(e.index if False else e)
    bm.edges.index_update()
    crease_idx = [e.index for e in crease_edges]
    obj = mesh_object(obj_name, bm, mats["Paint"], parent)
    attr = obj.data.attributes.new("crease_edge", "FLOAT", "EDGE")
    for i in crease_idx:
        attr.data[i].value = 0.85
    obj.data.materials.append(mats["Glass"])
    obj.data.materials.append(mats["Trim"])
    sub = obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    apply_modifiers(obj)
    cut_wheel_arches(spec, obj, mats)
    return obj


def axle_positions(spec):
    L = spec["L"]
    fy = (spec["front_axle"] - 0.5) * L
    ry = fy - spec["wb"]
    return fy, ry


def cut_wheel_arches(spec, body, mats):
    fy, ry = axle_positions(spec)
    r = spec["r"]
    for y in (fy, ry):
      for side in (-1, 1):
        bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r * 1.06, depth=0.44,
                                            location=(side * (spec["W"] * 0.5 + 0.08), y, r), rotation=(0, math.pi / 2, 0))
        cutter = bpy.context.active_object
        # Nadkole przesunięte trochę w górę, żeby było widać oponę
        cutter.location.z = r + 0.02
        cutter.data.materials.append(mats["Trim"])
        mod = body.modifiers.new("Arch", "BOOLEAN")
        mod.material_mode = "TRANSFER"
        mod.object = cutter
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        apply_modifiers(body)
        bpy.data.objects.remove(cutter, do_unlink=True)


# ---------- Koła ----------

def build_wheel(spec, mats, name, location, side):
    r = spec["r"]
    width = 0.26 if r < 0.33 else 0.30
    wheel = bpy.data.objects.new(name, None)
    link(wheel, bpy.data.objects["Car"])
    wheel.location = location

    def add(obj):
        obj.parent = wheel
        obj.matrix_parent_inverse = Matrix.Identity(4)
        return obj

    # Opona: obrócony profil (bark zaokrąglony, w środku otwarta na felgę)
    rim_r = r * 0.68
    hwid = width * 0.5
    prof = []
    for k in range(7):
        a = math.pi * 0.5 * k / 6
        prof.append((hwid - 0.04 + math.sin(a) * 0.04, r - 0.04 + math.cos(a) * 0.04))
    prof = [(-x, z) for (x, z) in reversed(prof)] + prof
    prof = [(-hwid * 0.95, rim_r)] + prof + [(hwid * 0.95, rim_r)]
    bm = bmesh.new()
    verts = [bm.verts.new((x, 0.0, z)) for (x, z) in prof]
    edges = [bm.edges.new((verts[i], verts[i + 1])) for i in range(len(verts) - 1)]
    bmesh.ops.spin(bm, geom=verts + edges, cent=(0, 0, 0), axis=(1, 0, 0), angle=2 * math.pi, steps=28, use_duplicate=False)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    tire = mesh_object(name + "_Tire", bm, mats["Rubber"], wheel)
    tire.matrix_parent_inverse = Matrix.Identity(4)

    outer = side * width * 0.5
    # Bęben felgi
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=rim_r, depth=width * 0.9, rotation=(0, math.pi / 2, 0))
    barrel = add(bpy.context.active_object)
    barrel.location = (0, 0, 0)
    barrel.name = name + "_Barrel"
    barrel.data.materials.append(mats["Trim"])
    # Tarcza hamulcowa i zacisk
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=rim_r * 0.82, depth=0.03, rotation=(0, math.pi / 2, 0))
    disc = add(bpy.context.active_object)
    disc.location = (outer * 0.4, 0, 0)
    disc.data.materials.append(mats["Chrome"])
    bpy.ops.mesh.primitive_cube_add(size=1)
    cal = add(bpy.context.active_object)
    cal.scale = (0.06, 0.12, 0.16)
    cal.location = (outer * 0.55, -0.05, rim_r * 0.55)
    cal.data.materials.append(mats["Caliper"])
    # Szprychy
    spokes = spec.get("rim", 5)
    for i in range(spokes):
        a = 2 * math.pi * i / spokes
        bpy.ops.mesh.primitive_cube_add(size=1)
        sp = add(bpy.context.active_object)
        thick = 0.075 if spokes == 5 else 0.04
        sp.scale = (0.035, thick, rim_r * 0.95)
        sp.rotation_euler = (a, 0, 0)
        sp.location = (outer * 0.85, -math.sin(a) * rim_r * 0.47, math.cos(a) * rim_r * 0.47)
        sp.data.materials.append(mats["Rim"])
        bev = sp.modifiers.new("Bevel", "BEVEL")
        bev.width = 0.012
        bev.segments = 2
        apply_modifiers(sp)
    # Rant felgi i środek
    bpy.ops.mesh.primitive_torus_add(major_radius=rim_r, minor_radius=0.022, major_segments=40, minor_segments=8,
                                     rotation=(0, math.pi / 2, 0))
    lip = add(bpy.context.active_object)
    lip.location = (outer * 0.88, 0, 0)
    lip.data.materials.append(mats["Rim"])
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.055, depth=0.05, rotation=(0, math.pi / 2, 0))
    hub = add(bpy.context.active_object)
    hub.location = (outer * 0.9, 0, 0)
    hub.data.materials.append(mats["Chrome"])
    # Łączymy części koła w jedną siatkę (mniej wywołań rysowania)
    parts = [c for c in wheel.children if c.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = tire
    bpy.ops.object.join()
    tire.name = name + "_Mesh"
    for p in tire.data.polygons:
        p.use_smooth = True
    return wheel


# ---------- Detale przyklejone do karoserii ----------

class Surface:
    def __init__(self, body):
        dg = bpy.context.evaluated_depsgraph_get()
        self.tree = BVHTree.FromObject(body, dg)

    def hit(self, origin, direction):
        loc, normal, _, _ = self.tree.ray_cast(Vector(origin), Vector(direction).normalized(), 20.0)
        return loc, normal


def place_slab(surface, name, mat, origin, direction, size, parent, push=0.004):
    loc, normal = surface.hit(origin, direction)
    if loc is None:
        return None
    bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(mat)
    obj.scale = size
    # Orientacja: oś Y obiektu wzdłuż normalnej
    rot = normal.to_track_quat("Y", "Z")
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = rot
    obj.location = loc + normal * push
    bev = obj.modifiers.new("Bevel", "BEVEL")
    bev.width = min(size) * 0.45
    bev.segments = 2
    apply_modifiers(obj)
    obj.parent = parent
    obj.matrix_parent_inverse = parent.matrix_world.inverted()
    return obj


def build_details(spec, body, mats, car):
    s = spec
    L, W = s["L"], s["W"]
    hw = W * 0.5
    surf = Surface(body)
    front = L * 0.5 + 1.0
    rear = -L * 0.5 - 1.0
    nose_z = s["nose"]
    tail_z = s["tail"]

    lights = []
    # Reflektory: smukłe, pochylone paski
    head_y = (0.955 - 0.5) * L
    for side in (-1, 1):
        xs = (0.70, 0.48) if s.get("quad_lights") else (0.64,)
        for xf in xs:
            lights.append(place_slab(surf, "HeadLight", mats["HeadLight"], (side * hw * xf, head_y + 0.3 * (2.5 - nose_z), 2.5),
                                     (0, -0.3, -1.0), (0.38 / len(xs), 0.02, 0.075), car))
    # Tylne światła STOP (osobny węzeł, gra je rozjaśnia przy hamowaniu)
    brake = []
    bz = tail_z - 0.10
    for side in (-1, 1):
        brake.append(place_slab(surf, "BrakeLight", mats["BrakeLight"], (side * hw * 0.62, rear, bz), (0, 1, -0.1),
                                (0.40, 0.03, 0.07), car))
    if s["W"] > 1.95 or s.get("wing"):
        brake.append(place_slab(surf, "BrakeLight", mats["BrakeLight"], (0, rear, bz), (0, 1, -0.1),
                                (0.55, 0.03, 0.035), car))
    # Kierunkowskazy
    for side, label in ((-1, "Blinker_L"), (1, "Blinker_R")):
        b = place_slab(surf, label, mats["Blinker"], (side * hw * 0.86, rear, bz + 0.02), (0, 1, -0.1),
                       (0.12, 0.03, 0.05), car)
    # Grill tylko w autach "cywilnych" (supersamochody mają czarny dolny pas z nadwozia)
    if s["H"] > 1.25:
        place_slab(surf, "Grille", mats["Trim"], (0, front, s["nose"] - 0.12), (0, -1, 0), (W * 0.36, 0.02, 0.10), car)
    # Tablica
    if s["H"] > 1.25:
        place_slab(surf, "Plate", mats["Chrome"], (0, rear, tail_z - 0.30), (0, 1, 0), (0.52, 0.02, 0.11), car)
    # Wydech
    n = s.get("exhaust", 2)
    xs = {1: [0.0], 2: [-0.45, 0.45], 3: [-0.12, 0.0, 0.12], 4: [-0.55, -0.40, 0.40, 0.55]}[n]
    for x in xs:
        loc, normal = surf.hit((x * hw, rear, s["clear"] + 0.16), (0, 1, 0))
        if loc:
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.045, depth=0.14,
                                                location=loc + Vector((0, -0.03, 0)), rotation=(math.pi / 2, 0, 0))
            ex = bpy.context.active_object
            ex.name = "Exhaust"
            ex.data.materials.append(mats["Chrome"])
            ex.parent = car
    # Boczne wloty powietrza (auta z silnikiem centralnym)
    if s.get("side_intake"):
        fy, ry = axle_positions(s)
        y = ry + s["r"] * 2.0
        for side in (-1, 1):
            place_slab(surf, "SideIntake", mats["Trim"], (side * (hw + 1.0), y, s["belt"] - 0.25),
                       (-side, 0, 0), (0.55, 0.03, 0.20), car, push=0.002)
    # Lusterka
    y_m = (s["ws0"] - 0.5) * L - 0.05
    for side in (-1, 1):
        loc, normal = surf.hit((side * (hw + 1.0), y_m, s["belt"] + 0.06), (-side, 0, 0))
        if loc:
            bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1,
                                                 location=loc + Vector((side * 0.10, 0, 0.02)))
            m = bpy.context.active_object
            m.name = "Mirror"
            m.scale = (0.11, 0.06, 0.055)
            m.data.materials.append(mats["Paint"])
            for p in m.data.polygons:
                p.use_smooth = True
            m.parent = car
    # Spojler na klapie albo duże skrzydło
    if s.get("wing"):
        y = -L * 0.5 + 0.28
        loc, _ = surf.hit((0, y, 3.0), (0, 0, -1))
        if loc:
            z = loc.z + 0.26
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0, y - 0.02, z))
            wing = bpy.context.active_object
            wing.name = "Wing"
            wing.scale = (W * 0.86, 0.30, 0.025)
            wing.rotation_euler = (math.radians(-7), 0, 0)
            wing.data.materials.append(mats["Carbon"])
            wing.parent = car
            for side in (-1, 1):
                bpy.ops.mesh.primitive_cube_add(size=1, location=(side * W * 0.27, y, loc.z + 0.13))
                st = bpy.context.active_object
                st.name = "WingStand"
                st.scale = (0.02, 0.12, 0.26)
                st.data.materials.append(mats["Carbon"])
                st.parent = car
                bpy.ops.mesh.primitive_cube_add(size=1, location=(side * W * 0.43, y - 0.02, z + 0.04))
                ep = bpy.context.active_object
                ep.name = "WingEnd"
                ep.scale = (0.012, 0.36, 0.12)
                ep.data.materials.append(mats["Carbon"])
                ep.parent = car
    elif s.get("spoiler"):
        y = -L * 0.5 + 0.12
        loc, normal = surf.hit((0, y, 3.0), (0, 0, -1))
        if loc:
            bpy.ops.mesh.primitive_cube_add(size=1, location=loc + Vector((0, 0, 0.03)))
            sp = bpy.context.active_object
            sp.name = "Spoiler"
            sp.scale = (W * 0.78, 0.16, 0.03)
            sp.rotation_euler = (math.radians(-12), 0, 0)
            sp.data.materials.append(mats["Carbon"])
            bev = sp.modifiers.new("Bevel", "BEVEL")
            bev.width = 0.012
            apply_modifiers(sp)
            sp.parent = car
    # Szyby: dla supersamochodów czarny dach
    if s["W"] > 1.9 and s["H"] < 1.25:
        pass


def join_by_name(car, prefix, final_name):
    objs = [o for o in car.children if o.type == "MESH" and o.name.startswith(prefix)]
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = final_name
    return obj


# ---------- Składanie auta ----------

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def build_car(key):
    spec = CARS[key]
    reset_scene()
    mats = materials(spec["paint"])
    car = bpy.data.objects.new("Car", None)
    link(car)
    body = build_body(spec, mats, car)
    build_details(spec, body, mats, car)
    # Porządkujemy węzły według szablonu
    join_by_name(car, "HeadLight", "HeadLights")
    join_by_name(car, "BrakeLight", "BrakeLights")
    for prefix in ("Grille", "SideIntake"):
        for o in [c for c in car.children if c.name.startswith(prefix)]:
            o.name = "TrimPart"
    join_by_name(car, "TrimPart", "Trim")
    join_by_name(car, "Exhaust", "Chrome")
    plate = join_by_name(car, "Plate", "Plate")
    join_by_name(car, "Mirror", "Mirrors")
    aero = join_by_name(car, "Wing", "Aero") or join_by_name(car, "Spoiler", "Aero")
    fy, ry = axle_positions(spec)
    hw = spec["W"] * 0.5
    inset = 0.2 if spec["W"] < 1.85 else 0.22
    for name, y, side in (("Wheel_FL", fy, -1), ("Wheel_FR", fy, 1), ("Wheel_RL", ry, -1), ("Wheel_RR", ry, 1)):
        build_wheel(spec, mats, name, (side * (hw - inset), y, spec["r"]), side)
    return car


def export(key):
    path = os.path.join(OUT_DIR, key + ".glb")
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True,
                              export_yup=True, export_extras=False, export_cameras=False, export_lights=False)
    tris = 0
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
            tris += len(o.data.loop_triangles)
    print("%-14s %6d trójkątów -> %s" % (key, tris, os.path.relpath(path, ROOT)))


if __name__ == "__main__":
    keys = [a for a in sys.argv[1:] if not a.startswith("-")] or list(CARS.keys())
    for k in keys:
        build_car(k)
        export(k)
