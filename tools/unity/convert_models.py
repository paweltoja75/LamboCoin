# Konwertuje modele .glb (z Blendera, tools/blender/*) do prostego formatu binarnego
# czytanego przez grę w Unity (unity/Assets/Resources/Models/*.bytes).
# Dzięki temu Unity nie musi importować FBX/glTF: gra sama buduje siatki,
# a osie, skala i nazwy materiałów są zawsze takie same.
#
#   python3 tools/unity/convert_models.py
#
# Format "LMB1" (little-endian):
#   char[4] "LMB1", int32 partCount
#   part: str name, float3 pivot, int32 vertexCount, float3[] pos, float3[] nrm,
#         byte hasUv, float2[] uv, int32 subCount,
#         sub: str material, float4 color, float metallic, float roughness, int32 n, int32[] idx
#   str = int32 length + utf8
# Układ współrzędnych Unity: przód auta = +Z, góra = +Y, metry.
import json
import os
import struct
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "unity", "Assets", "Resources", "Models")

COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NUM = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def load_glb(path):
    b = open(path, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off:off + 4])[0]
    bin_ = b[off + 8: off + 8 + bl]
    return j, bin_


def accessor(j, bin_, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    dt = COMP[a["componentType"]]
    n = NUM[a["type"]]
    start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = v.get("byteStride", 0)
    item = np.dtype(dt).itemsize * n
    if stride and stride != item:
        raw = np.frombuffer(bin_, dtype=np.uint8, count=stride * a["count"], offset=start).reshape(a["count"], stride)
        arr = raw[:, :item].copy().view(dt).reshape(a["count"], n)
    else:
        arr = np.frombuffer(bin_, dtype=dt, count=a["count"] * n, offset=start).reshape(a["count"], n)
    return arr.astype(np.float64) if dt == np.float32 else arr.astype(np.int64)


def quat_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def local_matrix(n):
    if "matrix" in n:
        return np.array(n["matrix"]).reshape(4, 4).T
    m = np.eye(4)
    r = quat_mat(n.get("rotation", [0, 0, 0, 1]))
    s = np.array(n.get("scale", [1, 1, 1]))
    m[:3, :3] = r * s
    m[:3, 3] = n.get("translation", [0, 0, 0])
    return m


def wstr(f, s):
    e = s.encode("utf-8")
    f.write(struct.pack("<i", len(e)))
    f.write(e)


def convert(path, out_path):
    j, bin_ = load_glb(path)
    nodes = j["nodes"]
    mats = j.get("materials", [])
    parts = {}  # name -> dict(pivot, subs{mat: [pos,nrm,uv]})

    def part_for(stack):
        for nm in stack:
            if nm and nm.startswith("Wheel_") and not nm.endswith("_Mesh"):
                return nm
        return "Body"

    def visit(i, parent, stack, pivots):
        n = nodes[i]
        m = parent @ local_matrix(n)
        name = n.get("name", "")
        st = stack + [name]
        if name.startswith("Wheel_") and not name.endswith("_Mesh"):
            pivots[name] = m[:3, 3].copy()
        if "mesh" in n:
            pname = part_for(st)
            p = parts.setdefault(pname, {"subs": {}})
            nm3 = np.linalg.inv(m[:3, :3]).T
            for prim in j["meshes"][n["mesh"]]["primitives"]:
                at = prim["attributes"]
                pos = accessor(j, bin_, at["POSITION"])
                nrm = accessor(j, bin_, at["NORMAL"]) if "NORMAL" in at else np.zeros_like(pos)
                uv = accessor(j, bin_, at["TEXCOORD_0"]) if "TEXCOORD_0" in at else None
                idx = accessor(j, bin_, prim["indices"]).reshape(-1) if "indices" in prim else np.arange(len(pos))
                pw = (m[:3, :3] @ pos.T).T + m[:3, 3]
                nw = (nm3 @ nrm.T).T
                ln = np.linalg.norm(nw, axis=1, keepdims=True)
                nw = nw / np.maximum(ln, 1e-9)
                mi = prim.get("material", -1)
                key = mi
                p["subs"].setdefault(key, []).append((pw, nw, uv, idx))
        for c in n.get("children", []):
            visit(c, m, st, pivots)

    pivots = {}
    for root in j["scenes"][j.get("scene", 0)]["nodes"]:
        visit(root, np.eye(4), [], pivots)

    with open(out_path, "wb") as f:
        f.write(b"LMB1")
        f.write(struct.pack("<i", len(parts)))
        for pname, p in sorted(parts.items(), key=lambda kv: kv[0] != "Body"):
            pivot = pivots.get(pname, np.zeros(3))
            P, N, U, subs = [], [], [], []
            has_uv = all(u is not None for lst in p["subs"].values() for (_, _, u, _) in lst)
            base = 0
            for mi, lst in p["subs"].items():
                ids = []
                for pw, nw, uv, idx in lst:
                    P.append(pw - pivot)
                    N.append(nw)
                    if has_uv:
                        U.append(uv)
                    ids.append(idx + base)
                    base += len(pw)
                subs.append((mi, np.concatenate(ids)))
            P = np.concatenate(P)
            N = np.concatenate(N)
            # glTF (prawoskrętny, przód -Z) -> Unity (lewoskrętny, przód +Z): odbicie Z
            P[:, 2] *= -1
            N[:, 2] *= -1
            pv = pivot.copy()
            pv[2] *= -1
            wstr(f, pname)
            f.write(struct.pack("<3f", *pv))
            f.write(struct.pack("<i", len(P)))
            f.write(P.astype("<f4").tobytes())
            f.write(N.astype("<f4").tobytes())
            f.write(struct.pack("<B", 1 if has_uv else 0))
            if has_uv:
                Uc = np.concatenate(U).copy()
                Uc[:, 1] = 1.0 - Uc[:, 1]
                f.write(Uc.astype("<f4").tobytes())
            f.write(struct.pack("<i", len(subs)))
            for mi, ids in subs:
                tri = ids.reshape(-1, 3)[:, [0, 2, 1]].reshape(-1)  # odwrócona kolejność po odbiciu
                if mi >= 0:
                    mat = mats[mi]
                    pbr = mat.get("pbrMetallicRoughness", {})
                    name = mat.get("name", "Mat")
                    col = pbr.get("baseColorFactor", [1, 1, 1, 1])
                    met = pbr.get("metallicFactor", 0.0)
                    rough = pbr.get("roughnessFactor", 0.6)
                else:
                    name, col, met, rough = "Default", [0.8, 0.8, 0.8, 1], 0.0, 0.6
                wstr(f, name)
                f.write(struct.pack("<4f", *col))
                f.write(struct.pack("<2f", met, rough))
                f.write(struct.pack("<i", len(tri)))
                f.write(tri.astype("<i4").tobytes())
            mn, mx = P.min(0), P.max(0)
            print(f"  {os.path.basename(out_path)}:{pname} v={len(P)} pivot={np.round(pv,2)} min={np.round(mn+pv,2)} max={np.round(mx+pv,2)}")


def main():
    os.makedirs(OUT, exist_ok=True)
    for sub in ("cars", "vehicles", "buildings"):
        d = os.path.join(ROOT, "assets", sub)
        for fn in sorted(os.listdir(d)):
            if fn.endswith(".glb") and (len(sys.argv) < 2 or fn[:-4] in sys.argv[1:]):
                convert(os.path.join(d, fn), os.path.join(OUT, fn[:-4] + ".bytes"))


if __name__ == "__main__":
    main()
