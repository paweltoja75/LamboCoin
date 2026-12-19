using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    /// <summary>
    /// Wygląd auta gracza: model z Blendera + części tuningu (spoilery, zderzaki, maska,
    /// naklejki, neon, felgi, wydech z płomieniami), obracające się koła i przechyły nadwozia.
    /// </summary>
    public class CarVisual : MonoBehaviour
    {
        public string carId;
        public float length = 4.5f, width = 1.95f, height = 1.2f;
        public Transform body;          // przechyla się (roll/pitch/yaw driftu)
        ModelLib.Instance inst;
        readonly List<Transform> wheels = new List<Transform>();
        readonly List<Transform> steerPivots = new List<Transform>();
        Transform tuningRoot;
        float wheelAngle;
        float[] heightProfile;          // wysokość dachu/maski wzdłuż auta (z)
        const int ProfileBins = 40;
        public readonly List<Vector3> exhaustPoints = new List<Vector3>();
        public ParticleSystem flames, smokeL, smokeR, hoverSmoke;
        public Material headLightMat, underglowMat, f1LightMat;
        Color headColor = Color.white;
        float f1Blink;
        public bool hasF1Light;
        public string exhaustId = "stock";
        GameObject underglow;

        public static CarVisual Build(string carId, Transform parent, bool withFx = true)
        {
            var go = new GameObject("Car_" + carId);
            go.transform.SetParent(parent, false);
            var cv = go.AddComponent<CarVisual>();
            cv.Init(carId, withFx);
            return cv;
        }

        void Init(string id, bool withFx)
        {
            carId = id;
            body = new GameObject("Body").transform;
            body.SetParent(transform, false);
            inst = ModelLib.Spawn(id, body, sm => sm.name == "Paint" || sm.name == "Rim" || sm.name == "HeadLight"
                ? ModelLib.StandardFor(sm) : null);
            if (inst.model != null)
            {
                var b = inst.model.bounds;
                length = b.size.z; width = b.size.x; height = b.max.y;
                BuildProfile();
            }
            inst.mats.TryGetValue("HeadLight", out headLightMat);
            foreach (var kv in inst.parts)
            {
                if (!kv.Key.StartsWith("Wheel_")) continue;
                var w = kv.Value;
                if (kv.Key.Contains("F"))
                {
                    // przednie koła skręcają: osobny punkt obrotu
                    var pivot = new GameObject(kv.Key + "_Steer").transform;
                    pivot.SetParent(body, false);
                    pivot.localPosition = w.localPosition;
                    w.SetParent(pivot, true);
                    steerPivots.Add(pivot);
                }
                wheels.Add(w);
            }
            float ex = Mathf.Min(0.45f, width * 0.23f);
            exhaustPoints.Add(new Vector3(-ex, 0.32f, -length * 0.5f + 0.02f));
            exhaustPoints.Add(new Vector3(ex, 0.32f, -length * 0.5f + 0.02f));
            tuningRoot = new GameObject("Tuning").transform;
            tuningRoot.SetParent(body, false);
            if (withFx) BuildFx();
        }

        void BuildProfile()
        {
            heightProfile = new float[ProfileBins];
            var part = inst.model.parts.Find(p => p.name == "Body");
            if (part == null) return;
            var verts = part.mesh.vertices;
            float zMin = -length * 0.5f;
            foreach (var v in verts)
            {
                if (Mathf.Abs(v.x) > width * 0.22f) continue;
                int bin = Mathf.Clamp((int)((v.z - zMin) / length * ProfileBins), 0, ProfileBins - 1);
                heightProfile[bin] = Mathf.Max(heightProfile[bin], v.y);
            }
            for (int i = 0; i < ProfileBins; i++) if (heightProfile[i] <= 0) heightProfile[i] = height * 0.6f;
        }

        /// <summary>Wysokość nadwozia w danym miejscu wzdłuż auta (z w lokalnych współrzędnych).</summary>
        public float HeightAt(float z)
        {
            if (heightProfile == null) return height * 0.7f;
            float f = (z + length * 0.5f) / length * ProfileBins;
            int i = Mathf.Clamp((int)f, 0, ProfileBins - 1);
            return heightProfile[i];
        }

        void BuildFx()
        {
            flames = Fx.ExhaustFlames(body, exhaustPoints);
            smokeL = Fx.TireSmoke(body, new Vector3(-width * 0.4f, 0.1f, -length * 0.3f));
            smokeR = Fx.TireSmoke(body, new Vector3(width * 0.4f, 0.1f, -length * 0.3f));
        }

        // ---------------- Tuning ----------------
        public void ApplyTuning()
        {
            for (int i = tuningRoot.childCount - 1; i >= 0; i--) Destroy(tuningRoot.GetChild(i).gameObject);
            hasF1Light = false;
            underglow = null;
            var paint = Catalog.Find("paint", Save.Equipped("paint"));
            if (inst.mats.TryGetValue("Paint", out var pm) && paint != null)
            {
                Color c = paint.id == "stock" ? DefaultPaint() : paint.color;
                pm.SetColor(Mats.BaseColor, c);
                pm.SetFloat(Mats.Metallic, paint.metallic);
                pm.SetFloat(Mats.Smoothness, paint.smooth);
            }
            var rims = Catalog.Find("rims", Save.Equipped("rims"));
            if (rims != null) SetRims(rims);
            BuildFront(Save.Equipped("front"));
            BuildHood(Save.Equipped("hood"));
            BuildRear(Save.Equipped("rear"));
            BuildSpoiler(Save.Equipped("spoiler"));
            BuildDecal(Catalog.Find("decal", Save.Equipped("decal")));
            BuildLights(Catalog.Find("lights", Save.Equipped("lights")));
            exhaustId = Save.Equipped("exhaust");
            BuildExhaust(exhaustId);
        }

        Color DefaultPaint()
        {
            var part = inst.model?.parts.Find(p => p.name == "Body");
            if (part != null) foreach (var m in part.mats) if (m.name == "Paint") return m.color;
            return new Color(0.18f, 0.8f, 0.1f);
        }

        void SetRims(TuneItem rims)
        {
            if (!inst.mats.TryGetValue("Rim", out var rm)) return;
            Material nm;
            if (rims.id == "neon") nm = Mats.Emissive(rims.color * 0.5f, rims.color * 2.5f, 0.8f, true);
            else nm = Mats.Lit(rims.color, rims.metallic, rims.smooth, true);
            foreach (var r in inst.renderers)
            {
                var arr = r.sharedMaterials;
                bool changed = false;
                for (int i = 0; i < arr.Length; i++)
                    if (arr[i] == rm) { arr[i] = nm; changed = true; }
                if (changed) r.sharedMaterials = arr;
            }
            inst.mats["Rim"] = nm;
        }

        Material Carbon() => Mats.Shared("carbon_part", () => Mats.Lit(new Color(0.045f, 0.045f, 0.05f), 0.5f, 0.85f));
        Material BlackPlastic() => Mats.Shared("black_plastic", () => Mats.Lit(new Color(0.03f, 0.03f, 0.035f), 0.1f, 0.45f));

        GameObject Part(string name, Mesh mesh, Material mat, Vector3 pos, Quaternion? rot = null)
        {
            return Proc.Obj(name, mesh, mat, tuningRoot, pos, rot);
        }

        void BuildFront(string id)
        {
            if (id == "stock") return;
            float z = length * 0.5f - 0.18f;
            var mb = new MeshBuilder();
            mb.Box(new Vector3(0, 0.13f, z), new Vector3(width * 0.94f, 0.035f, 0.42f));
            if (id == "carbon" || id == "race")
            {
                mb.Box(new Vector3(-width * 0.42f, 0.2f, z - 0.05f), new Vector3(0.05f, 0.14f, 0.35f));
                mb.Box(new Vector3(width * 0.42f, 0.2f, z - 0.05f), new Vector3(0.05f, 0.14f, 0.35f));
            }
            if (id == "race")
            {
                for (int s = -1; s <= 1; s += 2)
                {
                    mb.Box(new Vector3(s * width * 0.47f, 0.42f, z - 0.15f), new Vector3(0.22f, 0.02f, 0.16f), Quaternion.Euler(0, 0, s * 14f));
                    mb.Box(new Vector3(s * width * 0.47f, 0.32f, z - 0.2f), new Vector3(0.2f, 0.02f, 0.14f), Quaternion.Euler(0, 0, s * 10f));
                }
            }
            Part("Front", mb.ToMesh("front"), id == "splitter" ? BlackPlastic() : Carbon(), Vector3.zero);
        }

        void BuildHood(string id)
        {
            if (id == "stock") return;
            float zStart = length * 0.18f, zEnd = length * 0.42f;
            if (id == "carbon")
            {
                var m = SurfaceOverlay(v => v.z > zStart && v.z < zEnd && Mathf.Abs(v.x) < width * 0.38f, 0.008f, Vector3.up, 0.6f);
                if (m != null) Part("HoodCarbon", m, Carbon(), Vector3.zero);
                return;
            }
            var mb = new MeshBuilder();
            float zc = (zStart + zEnd) * 0.5f;
            if (id == "vents")
            {
                for (int s = -1; s <= 1; s += 2)
                    for (int k = 0; k < 4; k++)
                    {
                        float z = zc - 0.25f + k * 0.12f;
                        mb.Box(new Vector3(s * width * 0.16f, HeightAt(z) + 0.012f, z), new Vector3(0.36f, 0.02f, 0.04f));
                    }
                Part("HoodVents", mb.ToMesh("vents"), BlackPlastic(), Vector3.zero);
            }
            else if (id == "scoop")
            {
                float y = HeightAt(zc);
                mb.Box(new Vector3(0, y + 0.07f, zc - 0.05f), new Vector3(0.62f, 0.12f, 0.6f));
                mb.Box(new Vector3(0, y + 0.07f, zc + 0.26f), new Vector3(0.5f, 0.09f, 0.03f));
                Part("HoodScoop", mb.ToMesh("scoop"), Carbon(), Vector3.zero);
                var dark = Mats.Shared("intake_black", () => Mats.Lit(Color.black, 0, 0.1f));
                Proc.Obj("ScoopHole", Proc.BoxMesh(new Vector3(0.46f, 0.07f, 0.02f)), dark, tuningRoot, new Vector3(0, y + 0.07f, zc + 0.28f));
            }
        }

        void BuildRear(string id)
        {
            if (id == "stock") return;
            float z = -length * 0.5f + 0.12f;
            var mb = new MeshBuilder();
            mb.Box(new Vector3(0, 0.14f, z), new Vector3(width * 0.8f, 0.04f, 0.4f));
            int fins = id == "diffuser" ? 4 : 6;
            for (int i = 0; i < fins; i++)
            {
                float x = Mathf.Lerp(-width * 0.33f, width * 0.33f, i / (float)(fins - 1));
                mb.Box(new Vector3(x, 0.21f, z - 0.05f), new Vector3(0.025f, 0.14f, 0.36f));
            }
            Part("Diffuser", mb.ToMesh("diffuser"), id == "diffuser" ? BlackPlastic() : Carbon(), Vector3.zero);
            if (id == "race")
            {
                f1LightMat = Mats.Emissive(new Color(0.4f, 0, 0), new Color(3f, 0.05f, 0.02f), 0.8f);
                Proc.Obj("F1Light", Proc.BoxMesh(new Vector3(0.14f, 0.1f, 0.03f)), f1LightMat, tuningRoot, new Vector3(0, 0.25f, z - 0.24f), null, false);
                hasF1Light = true;
            }
        }

        void BuildSpoiler(string id)
        {
            if (id == "stock") return;
            float z = -length * 0.5f + 0.32f;
            float deck = HeightAt(z);
            var mb = new MeshBuilder();
            switch (id)
            {
                case "lip":
                    mb.Box(new Vector3(0, deck + 0.025f, z - 0.05f), new Vector3(width * 0.78f, 0.03f, 0.16f), Quaternion.Euler(-12f, 0, 0));
                    break;
                case "ducktail":
                    mb.Box(new Vector3(0, deck + 0.05f, z - 0.02f), new Vector3(width * 0.86f, 0.05f, 0.34f), Quaternion.Euler(-16f, 0, 0));
                    mb.Box(new Vector3(0, deck + 0.02f, z + 0.12f), new Vector3(width * 0.86f, 0.04f, 0.2f));
                    break;
                case "gt":
                    {
                        float h = 0.38f;
                        mb.Box(new Vector3(0, deck + h, z - 0.1f), new Vector3(width * 0.98f, 0.035f, 0.34f), Quaternion.Euler(-8f, 0, 0));
                        for (int s = -1; s <= 1; s += 2)
                        {
                            mb.Box(new Vector3(s * width * 0.3f, deck + h * 0.5f, z - 0.02f), new Vector3(0.035f, h, 0.16f));
                            mb.Box(new Vector3(s * width * 0.49f, deck + h + 0.06f, z - 0.1f), new Vector3(0.02f, 0.18f, 0.4f));
                        }
                        break;
                    }
                case "swan":
                    {
                        float h = 0.55f;
                        mb.Box(new Vector3(0, deck + h, z - 0.2f), new Vector3(width * 1.05f, 0.04f, 0.42f), Quaternion.Euler(-10f, 0, 0));
                        mb.Box(new Vector3(0, deck + h + 0.1f, z - 0.42f), new Vector3(width * 1.05f, 0.02f, 0.14f), Quaternion.Euler(-30f, 0, 0));
                        for (int s = -1; s <= 1; s += 2)
                        {
                            // "łabędzie szyje" mocowane od góry skrzydła
                            mb.Box(new Vector3(s * width * 0.22f, deck + h * 0.55f, z), new Vector3(0.04f, h * 0.9f, 0.12f), Quaternion.Euler(-25f, 0, 0));
                            mb.Box(new Vector3(s * width * 0.53f, deck + h + 0.08f, z - 0.2f), new Vector3(0.02f, 0.24f, 0.5f));
                        }
                        break;
                    }
            }
            Part("Spoiler", mb.ToMesh("spoiler"), id == "lip" || id == "ducktail" ? (inst.mats.TryGetValue("Paint", out var pm) ? pm : Carbon()) : Carbon(), Vector3.zero);
        }

        void BuildDecal(TuneItem d)
        {
            if (d == null || d.id == "none") return;
            var tex = Proc.Decal(d.id, d.color, d.color2);
            var mat = Mats.Shared("decal_" + d.id, () =>
            {
                var m = Mats.Glass(Color.white, 0.8f);
                m.SetTexture(Mats.BaseMap, tex);
                m.SetColor(Mats.BaseColor, Color.white);
                return m;
            });
            if (d.id == "stripes")
            {
                // pasy przez całe auto, rzut z góry
                var m = SurfaceOverlay(v => Mathf.Abs(v.x) < width * 0.3f, 0.006f, Vector3.up, 0.45f,
                    v => new Vector2((v.z / length) + 0.5f, v.x / (width * 0.6f) + 0.5f));
                if (m != null) Part("Decal", m, mat, Vector3.zero);
            }
            else if (d.id == "number" || d.id == "bitcoin")
            {
                // na masce i na drzwiach
                float zc = length * 0.3f;
                var top = SurfaceOverlay(v => v.z > zc - 0.45f && v.z < zc + 0.45f && Mathf.Abs(v.x) < 0.45f, 0.006f, Vector3.up, 0.5f,
                    v => new Vector2((v.z - zc) / 0.9f + 0.5f, v.x / 0.9f * 0.5f + 0.5f));
                if (top != null) Part("DecalHood", top, mat, Vector3.zero);
                SideDecal(mat, 0.0f, 1.0f, 0.55f);
            }
            else
            {
                SideDecal(mat, length * 0.05f, length * 0.75f, 0.42f);
            }
        }

        void SideDecal(Material mat, float zCenter, float len, float yCenter)
        {
            float h = len * 0.5f;
            var m = SurfaceOverlay(v => Mathf.Abs(v.z - zCenter) < len * 0.5f && Mathf.Abs(v.y - yCenter) < h * 0.5f, 0.006f, Vector3.right, 0.55f,
                v => new Vector2((v.z - zCenter) / len + 0.5f, (v.y - yCenter) / h + 0.5f), true);
            if (m != null) Part("DecalSide", m, mat, Vector3.zero);
        }

        /// <summary>
        /// Kopiuje fragment powierzchni lakieru (trójkąty spełniające warunek i zwrócone w kierunku dir),
        /// odsuwa go minimalnie od karoserii. Służy do karbonowej maski i naklejek idealnie leżących na aucie.
        /// </summary>
        Mesh SurfaceOverlay(System.Func<Vector3, bool> inside, float offset, Vector3 dir, float minDot,
            System.Func<Vector3, Vector2> uvFn = null, bool bothSides = false)
        {
            var part = inst.model?.parts.Find(p => p.name == "Body");
            if (part == null) return null;
            int paintIdx = System.Array.FindIndex(part.mats, m => m.name == "Paint");
            if (paintIdx < 0) return null;
            var verts = part.mesh.vertices;
            var nrms = part.mesh.normals;
            var tris = part.mesh.GetTriangles(paintIdx);
            var b = new MeshBuilder();
            var map = new Dictionary<int, int>();
            for (int i = 0; i < tris.Length; i += 3)
            {
                bool ok = true;
                for (int k = 0; k < 3 && ok; k++)
                {
                    var v = verts[tris[i + k]];
                    var nn = nrms[tris[i + k]];
                    float d = Vector3.Dot(nn, dir);
                    if (bothSides) d = Mathf.Abs(d);
                    ok = inside(v) && d > minDot;
                }
                if (!ok) continue;
                for (int k = 0; k < 3; k++)
                {
                    int src = tris[i + k];
                    if (!map.TryGetValue(src, out int dst))
                    {
                        dst = b.v.Count;
                        map[src] = dst;
                        var v = verts[src];
                        b.v.Add(v + nrms[src] * offset);
                        b.n.Add(nrms[src]);
                        b.uv.Add(uvFn != null ? uvFn(v) : new Vector2(v.x, v.z));
                        b.col.Add(Color.white);
                    }
                    b.t.Add(dst);
                }
            }
            if (b.t.Count == 0) return null;
            return b.ToMesh("overlay");
        }

        void BuildLights(TuneItem l)
        {
            if (l == null) return;
            bool neon = l.id.StartsWith("neon");
            headColor = neon ? new Color(1f, 0.97f, 0.9f) : l.color;
            if (headLightMat != null) Mats.SetEmission(headLightMat, headColor * 2.2f);
            if (neon)
            {
                underglowMat = Mats.UnlitTransparent(new Color(l.color.r, l.color.g, l.color.b, 0.9f), Proc.SoftDot());
                underglow = Proc.Obj("Underglow", Proc.QuadMesh(), underglowMat, tuningRoot, new Vector3(0, 0.03f, 0), Quaternion.Euler(90, 0, 0), false);
                underglow.transform.localScale = new Vector3(width * 1.9f, length * 1.35f, 1);
            }
        }

        void BuildExhaust(string id)
        {
            if (id == "stock") return;
            var chrome = Mats.Shared("chrome_tip", () => Mats.Lit(new Color(0.85f, 0.86f, 0.9f), 1f, 0.92f));
            var titan = Mats.Shared("titan_tip", () => Mats.Lit(new Color(0.35f, 0.38f, 0.75f), 1f, 0.9f));
            float r = id == "sport" ? 0.05f : 0.065f;
            foreach (var p in exhaustPoints)
            {
                var mesh = Proc.CylMesh(r, 0.22f, 14);
                Proc.Obj("Tip", mesh, id == "titan" ? titan : chrome, tuningRoot, p + new Vector3(0, 0, 0.05f), Quaternion.Euler(0, 90, 0));
                if (id == "race" || id == "titan")
                    Proc.Obj("Tip2", mesh, id == "titan" ? titan : chrome, tuningRoot, p + new Vector3(p.x > 0 ? 0.14f : -0.14f, 0, 0.05f), Quaternion.Euler(0, 90, 0));
            }
            if (flames != null)
            {
                var main = flames.main;
                main.startColor = id == "titan" ? new ParticleSystem.MinMaxGradient(new Color(0.3f, 0.5f, 1f), new Color(0.7f, 0.9f, 1f))
                    : new ParticleSystem.MinMaxGradient(new Color(1f, 0.45f, 0.05f), new Color(1f, 0.85f, 0.3f));
            }
        }

        /// <summary>Strzał z wydechu (płomień) – w garażu przy gazie i w grze przy zmianie biegu.</summary>
        public void Backfire(int count = 14)
        {
            if (flames == null) return;
            if (exhaustId == "stock") return;
            Fx.Flame(flames, exhaustId == "sport" ? Mathf.Max(1, count / 4) : count / 2);
        }

        public bool CanFlame => exhaustId == "race" || exhaustId == "titan" || exhaustId == "sport";

        // ---------------- Animacja ----------------
        /// <summary>speed w m/s, steer -1..1, roll/pitch/yaw w stopniach.</summary>
        public void Animate(float speed, float steer, float roll, float pitch, float yaw, float dt)
        {
            wheelAngle += speed * dt / 0.34f * Mathf.Rad2Deg;
            foreach (var w in wheels) w.localRotation = Quaternion.Euler(wheelAngle, 0, 0);
            foreach (var s in steerPivots) s.localRotation = Quaternion.Euler(0, steer * 22f, 0);
            body.localRotation = Quaternion.Euler(pitch, yaw, roll);
            if (hasF1Light && f1LightMat != null)
            {
                f1Blink += dt;
                Mats.SetEmission(f1LightMat, (Mathf.Repeat(f1Blink, 0.5f) < 0.25f ? 3f : 0.3f) * new Color(1f, 0.02f, 0.01f));
            }
            if (underglow != null && underglowMat != null)
            {
                var c = underglowMat.GetColor(Mats.BaseColor);
                c.a = 0.75f + 0.2f * Mathf.Sin(Time.time * 4f);
                underglowMat.SetColor(Mats.BaseColor, c);
            }
        }

        /// <summary>Koła ustawione poziomo jak w latającym aucie (Tesla).</summary>
        public void HoverWheels()
        {
            foreach (var w in wheels)
            {
                float side = body.InverseTransformPoint(w.position).x;
                w.localRotation = Quaternion.Euler(0, 0, side < 0 ? -90f : 90f);
            }
        }

        public void SetPaint(Color c, float metallic, float smooth)
        {
            if (inst.mats.TryGetValue("Paint", out var pm))
            {
                pm.SetColor(Mats.BaseColor, c);
                pm.SetFloat(Mats.Metallic, metallic);
                pm.SetFloat(Mats.Smoothness, smooth);
            }
        }

        public void SetSmoke(bool on, float rate = 40f)
        {
            foreach (var ps in new[] { smokeL, smokeR })
            {
                if (ps == null) continue;
                var em = ps.emission;
                em.rateOverTime = on ? rate : 0f;
            }
        }

        public void SetHeadlights(float intensity)
        {
            if (headLightMat != null) Mats.SetEmission(headLightMat, headColor * intensity);
        }
    }
}
