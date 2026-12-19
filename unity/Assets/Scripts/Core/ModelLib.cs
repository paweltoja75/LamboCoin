using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using UnityEngine;

namespace LamboCoin
{
    /// <summary>
    /// Czyta modele z Blendera zapisane przez tools/unity/convert_models.py (format LMB1)
    /// i buduje z nich obiekty. Każda część (Body, Wheel_FL...) to osobny obiekt z pivotem,
    /// a materiały dobierane są po nazwie (Paint, Glass, Chrome, HeadLight...).
    /// </summary>
    public static class ModelLib
    {
        public class SubMat
        {
            public string name;
            public Color color;
            public float metallic, roughness;
        }

        public class Part
        {
            public string name;
            public Vector3 pivot;
            public Mesh mesh;
            public SubMat[] mats;
        }

        public class Model
        {
            public string name;
            public List<Part> parts = new List<Part>();
            public Bounds bounds;
        }

        static readonly Dictionary<string, Model> cache = new Dictionary<string, Model>();

        public static Model Get(string name)
        {
            if (cache.TryGetValue(name, out var m)) return m;
            var ta = Resources.Load<TextAsset>("Models/" + name);
            if (ta == null)
            {
                Debug.LogWarning("LamboCoin: brak modelu " + name);
                cache[name] = null;
                return null;
            }
            m = Parse(name, ta.bytes);
            cache[name] = m;
            return m;
        }

        static string ReadStr(BinaryReader r)
        {
            int n = r.ReadInt32();
            return Encoding.UTF8.GetString(r.ReadBytes(n));
        }

        static Vector3 V3(BinaryReader r) => new Vector3(r.ReadSingle(), r.ReadSingle(), r.ReadSingle());

        static Model Parse(string name, byte[] data)
        {
            var model = new Model { name = name };
            using (var r = new BinaryReader(new MemoryStream(data)))
            {
                var magic = Encoding.ASCII.GetString(r.ReadBytes(4));
                if (magic != "LMB1") throw new Exception("Zły format modelu " + name);
                int partCount = r.ReadInt32();
                bool first = true;
                for (int p = 0; p < partCount; p++)
                {
                    var part = new Part { name = ReadStr(r), pivot = V3(r) };
                    int vc = r.ReadInt32();
                    var pos = new Vector3[vc];
                    var nrm = new Vector3[vc];
                    for (int i = 0; i < vc; i++) pos[i] = V3(r);
                    for (int i = 0; i < vc; i++) nrm[i] = V3(r);
                    Vector2[] uv = null;
                    if (r.ReadByte() == 1)
                    {
                        uv = new Vector2[vc];
                        for (int i = 0; i < vc; i++) uv[i] = new Vector2(r.ReadSingle(), r.ReadSingle());
                    }
                    int subCount = r.ReadInt32();
                    var mesh = new Mesh { name = name + "_" + part.name };
                    if (vc > 65000) mesh.indexFormat = UnityEngine.Rendering.IndexFormat.UInt32;
                    mesh.vertices = pos;
                    mesh.normals = nrm;
                    if (uv != null) mesh.uv = uv;
                    mesh.subMeshCount = subCount;
                    part.mats = new SubMat[subCount];
                    for (int s = 0; s < subCount; s++)
                    {
                        var sm = new SubMat { name = ReadStr(r) };
                        sm.color = new Color(r.ReadSingle(), r.ReadSingle(), r.ReadSingle(), r.ReadSingle());
                        sm.metallic = r.ReadSingle();
                        sm.roughness = r.ReadSingle();
                        int ic = r.ReadInt32();
                        var idx = new int[ic];
                        for (int i = 0; i < ic; i++) idx[i] = r.ReadInt32();
                        mesh.SetTriangles(idx, s, false);
                        part.mats[s] = sm;
                    }
                    mesh.RecalculateBounds();
                    part.mesh = mesh;
                    model.parts.Add(part);
                    var b = new Bounds(mesh.bounds.center + part.pivot, mesh.bounds.size);
                    if (first) { model.bounds = b; first = false; }
                    else model.bounds.Encapsulate(b);
                }
            }
            return model;
        }

        public class Instance
        {
            public GameObject root;
            public Model model;
            public readonly Dictionary<string, Transform> parts = new Dictionary<string, Transform>();
            /// <summary>Materiały instancji wg nazwy (np. "Paint") – do zmiany koloru w garażu.</summary>
            public readonly Dictionary<string, Material> mats = new Dictionary<string, Material>();
            public readonly List<MeshRenderer> renderers = new List<MeshRenderer>();
        }

        /// <summary>
        /// Tworzy obiekt modelu. resolve(nazwaMateriału, dane z Blendera) zwraca materiał;
        /// gdy zwróci null, użyty zostanie wspólny materiał z koloru z Blendera.
        /// </summary>
        public static Instance Spawn(string name, Transform parent, Func<SubMat, Material> resolve = null, bool shadows = true)
        {
            var model = Get(name);
            var inst = new Instance { model = model };
            inst.root = new GameObject(name);
            if (parent != null) inst.root.transform.SetParent(parent, false);
            if (model == null) return inst;
            foreach (var part in model.parts)
            {
                var go = new GameObject(part.name);
                go.transform.SetParent(inst.root.transform, false);
                go.transform.localPosition = part.pivot;
                go.AddComponent<MeshFilter>().sharedMesh = part.mesh;
                var mr = go.AddComponent<MeshRenderer>();
                var arr = new Material[part.mats.Length];
                for (int i = 0; i < arr.Length; i++)
                {
                    var sm = part.mats[i];
                    Material mat = null;
                    if (!inst.mats.TryGetValue(sm.name, out mat))
                    {
                        mat = resolve?.Invoke(sm) ?? DefaultMaterial(name, sm);
                        inst.mats[sm.name] = mat;
                    }
                    arr[i] = mat;
                }
                mr.sharedMaterials = arr;
                mr.shadowCastingMode = shadows ? UnityEngine.Rendering.ShadowCastingMode.On : UnityEngine.Rendering.ShadowCastingMode.Off;
                inst.parts[part.name] = go.transform;
                inst.renderers.Add(mr);
            }
            return inst;
        }

        public static Material DefaultMaterial(string model, SubMat sm)
        {
            return Mats.Shared(model + "/" + sm.name, () => StandardFor(sm));
        }

        /// <summary>Wygląd materiału na podstawie nazwy z Blendera (wspólny dla aut, tirów i budynków).</summary>
        public static Material StandardFor(SubMat sm, Color? paintOverride = null)
        {
            float smooth = 1f - sm.roughness;
            switch (sm.name)
            {
                case "Paint":
                    return Mats.Lit(paintOverride ?? sm.color, 0.55f, 0.86f, true);
                case "Glass":
                    return Mats.Glass(new Color(0.05f, 0.07f, 0.09f, 0.82f), 0.97f);
                case "ShopGlass":
                    return Mats.Emissive(new Color(0.15f, 0.18f, 0.2f), new Color(0.35f, 0.3f, 0.2f), 0.9f, true);
                case "HeadLight":
                    return Mats.Emissive(new Color(0.9f, 0.9f, 0.95f), new Color(2.2f, 2.2f, 2.4f), 0.9f, true);
                case "BrakeLight":
                case "Tail":
                    return Mats.Emissive(new Color(0.5f, 0.02f, 0.02f), new Color(1.6f, 0.05f, 0.03f), 0.8f, true);
                case "Blinker":
                    return Mats.Emissive(new Color(0.6f, 0.35f, 0.02f), new Color(0.6f, 0.3f, 0.0f), 0.8f, true);
                case "Chrome":
                    return Mats.Lit(new Color(0.85f, 0.86f, 0.88f), 1f, 0.92f, true);
                case "Rim":
                    return Mats.Lit(sm.color, 0.9f, 0.8f, true);
                case "Rubber":
                    return Mats.Lit(new Color(0.06f, 0.06f, 0.065f), 0f, 0.25f, true);
                case "Sign":
                    return Mats.Emissive(sm.color, sm.color * 1.5f, 0.6f, true);
                case "Carbon":
                    return Mats.Lit(new Color(0.05f, 0.05f, 0.06f), 0.4f, 0.8f, true);
                default:
                    return Mats.Lit(sm.color, sm.metallic, Mathf.Clamp01(smooth), true);
            }
        }
    }
}
