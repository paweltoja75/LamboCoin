using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    /// <summary>
    /// Autostrada i otoczenie. Logika gry działa w prostym układzie (x = pas, s = odległość),
    /// a zakręty są tylko wizualne: wszystko przed graczem przesuwa się w bok o B(z) = k·z²/2.
    /// Gracz stoi w z = 0, świat przesuwa się w jego stronę.
    /// </summary>
    public class World : MonoBehaviour
    {
        public static World I;
        public const float LaneW = 3.6f;
        public const float RoadHalf = LaneW * 1.5f + 1.2f;    // pasy + pobocze
        public static float LaneX(int lane) => (lane - 1) * LaneW;

        public float dist;              // przejechana odległość gracza [m]
        public float curve;             // aktualna krzywizna (1/m), + = w prawo
        public float curveTarget;
        public float timeOfDay = 0.62f; // 0..1 (0.5 = południe, 0.75 = zachód, 0 = północ)
        public float dayLength = 260f;  // sekund na pełną dobę w trakcie jazdy
        public int zone;                // 0 miasto, 1 stare miasto, 2 neo/pustynia

        const float SegLen = 8f;
        const float ViewBack = 30f, ViewAhead = 330f;
        readonly List<Transform> segments = new List<Transform>();
        readonly List<float> segS = new List<float>();

        class Prop { public Transform t; public float s, x, y, yaw; public bool bend = true; }
        readonly List<Prop> props = new List<Prop>();
        float nextPropS, nextBuildingS, nextPoleS, nextGantryS, nextTreeS;

        Transform ground;
        Material groundMat;
        public Light sun;
        Material skyMat;
        readonly List<Material> nightEmissive = new List<Material>();
        readonly List<Color> nightEmissiveBase = new List<Color>();
        Material lampMat, windowMatA, windowMatB;
        public float night;             // 0 dzień .. 1 noc
        public bool active;
        System.Random rng = new System.Random(7);

        static readonly string[][] ZoneBuildings =
        {
            new[] { "office_a", "office_b", "glass_tower", "residential" },
            new[] { "tenement", "tenement_flat", "residential", "office_b" },
            new[] { "neo_tower", "desert_tower", "glass_tower", "office_a" },
        };

        public static float Bend(float z, float k) => 0.5f * k * z * Mathf.Abs(z) * (z < 0 ? 0.3f : 1f);

        /// <summary>Pozycja w świecie dla punktu (x, y) leżącego z metrów przed graczem.</summary>
        public Vector3 WorldPos(float x, float y, float z) => new Vector3(x + Bend(z, curve), y, z);
        public float YawAt(float z) => Mathf.Atan(curve * z * (z < 0 ? 0.3f : 1f)) * Mathf.Rad2Deg;

        public void Place(Transform t, float x, float y, float z, float yaw = 0f)
        {
            t.position = WorldPos(x, y, z);
            t.rotation = Quaternion.Euler(0, YawAt(z) + yaw, 0);
        }

        void Awake() { I = this; }

        public void Build()
        {
            BuildRoad();
            BuildGround();
            Reset();
        }

        public void Reset()
        {
            dist = 0;
            curve = curveTarget = 0;
            foreach (var p in props) Destroy(p.t.gameObject);
            props.Clear();
            nextPropS = nextBuildingS = nextPoleS = nextTreeS = -40f;
            nextGantryS = 220f;
            for (int i = 0; i < segments.Count; i++) segS[i] = -ViewBack + i * SegLen;
            zone = 0;
            UpdateScenery(true);
            LateUpdateVisuals();
        }

        // ---------------- Droga ----------------
        void BuildRoad()
        {
            var asphalt = Mats.LitTex(Proc.Asphalt(), Color.white, 0f, 0.35f, new Vector2(1, 2));
            var lineMat = Mats.Emissive(new Color(0.95f, 0.95f, 0.92f), new Color(0.25f, 0.25f, 0.24f), 0.4f);
            var yellowMat = Mats.Emissive(new Color(1f, 0.78f, 0.1f), new Color(0.3f, 0.2f, 0.0f), 0.4f);
            var railMat = Mats.Lit(new Color(0.7f, 0.72f, 0.75f), 0.9f, 0.7f);
            var postMat = Mats.Lit(new Color(0.35f, 0.36f, 0.38f), 0.6f, 0.4f);
            var curbMat = Mats.Lit(new Color(0.55f, 0.55f, 0.55f), 0f, 0.2f);
            var reflectorMat = Mats.Emissive(new Color(0.8f, 0.4f, 0f), new Color(1.2f, 0.5f, 0f), 0.5f);
            nightEmissive.Add(reflectorMat); nightEmissiveBase.Add(new Color(1.2f, 0.5f, 0f));

            // jedna siatka na segment (asfalt) + osobne na linie i bariery (różne materiały)
            var roadMesh = new MeshBuilder().Flat(Vector3.zero, LaneW, SegLen + 0.15f, 2f);
            var mbLines = new MeshBuilder();
            for (int i = 1; i <= 2; i++)
            {
                float x = -LaneW * 1.5f + i * LaneW;
                mbLines.Flat(new Vector3(x, 0.012f, -SegLen * 0.25f), 0.16f, SegLen * 0.45f);
            }
            mbLines.Flat(new Vector3(-LaneW * 1.5f - 0.1f, 0.012f, 0), 0.18f, SegLen + 0.1f);
            var mbYellow = new MeshBuilder().Flat(new Vector3(LaneW * 1.5f + 0.1f, 0.012f, 0), 0.18f, SegLen + 0.1f);
            var mbRail = new MeshBuilder();
            var mbPost = new MeshBuilder();
            var mbShoulder = new MeshBuilder();
            for (int s = -1; s <= 1; s += 2)
            {
                float x = s * (RoadHalf + 0.2f);
                mbRail.Box(new Vector3(x, 0.62f, 0), new Vector3(0.08f, 0.32f, SegLen + 0.05f));
                mbPost.Box(new Vector3(x + s * 0.12f, 0.38f, 0), new Vector3(0.12f, 0.76f, 0.12f));
                mbShoulder.Flat(new Vector3(s * (LaneW * 1.5f + 0.6f), 0.004f, 0), 1.2f, SegLen + 0.15f, 2f);
                mbShoulder.Box(new Vector3(s * (RoadHalf + 0.6f), 0.08f, 0), new Vector3(0.6f, 0.16f, SegLen + 0.05f));
            }
            var mbRefl = new MeshBuilder();
            for (int s = -1; s <= 1; s += 2) mbRefl.Box(new Vector3(s * (RoadHalf + 0.15f), 0.62f, SegLen * 0.5f - 0.2f), new Vector3(0.03f, 0.12f, 0.12f));

            var rMesh = roadMesh.ToMesh("lane");
            var lMesh = mbLines.ToMesh("lines");
            var yMesh = mbYellow.ToMesh("yline");
            var railMesh = mbRail.ToMesh("rail");
            var postMesh = mbPost.ToMesh("post");
            var shMesh = mbShoulder.ToMesh("shoulder");
            var reMesh = mbRefl.ToMesh("refl");
            var shoulderMat = Mats.LitTex(Proc.Asphalt(), new Color(0.75f, 0.75f, 0.75f), 0f, 0.2f, new Vector2(0.4f, 2));

            int count = Mathf.CeilToInt((ViewAhead + ViewBack) / SegLen) + 1;
            for (int i = 0; i < count; i++)
            {
                var seg = new GameObject("RoadSeg").transform;
                seg.SetParent(transform, false);
                for (int lane = 0; lane < 3; lane++)
                    Proc.Obj("Lane", rMesh, asphalt, seg, new Vector3(LaneX(lane), 0, 0), null, false);
                Proc.Obj("Lines", lMesh, lineMat, seg, Vector3.zero, null, false);
                Proc.Obj("YLine", yMesh, yellowMat, seg, Vector3.zero, null, false);
                Proc.Obj("Shoulder", shMesh, curbMat == null ? shoulderMat : shoulderMat, seg, Vector3.zero, null, false);
                Proc.Obj("Rail", railMesh, railMat, seg, Vector3.zero);
                Proc.Obj("Posts", postMesh, postMat, seg, Vector3.zero);
                Proc.Obj("Refl", reMesh, reflectorMat, seg, Vector3.zero, null, false);
                segments.Add(seg);
                segS.Add(0);
            }
        }

        void BuildGround()
        {
            groundMat = Mats.LitTex(Proc.Grass(), Color.white, 0f, 0.1f, new Vector2(60, 60));
            var g = Proc.Obj("Ground", new MeshBuilder().Flat(Vector3.zero, 900, 900).ToMesh("ground"), groundMat, transform, new Vector3(0, -0.03f, 300), null, false);
            ground = g.transform;
        }

        // ---------------- Otoczenie ----------------
        T Pick<T>(T[] arr) => arr[rng.Next(arr.Length)];
        float Rand(float a, float b) => a + (float)rng.NextDouble() * (b - a);

        Prop AddProp(Transform t, float s, float x, float y, float yaw = 0f)
        {
            var p = new Prop { t = t, s = s, x = x, y = y, yaw = yaw };
            props.Add(p);
            return p;
        }

        void UpdateScenery(bool initial = false)
        {
            float horizon = dist + ViewAhead;
            int z = Mathf.FloorToInt(dist / 1800f) % 3;
            zone = z;
            while (nextBuildingS < horizon)
            {
                for (int side = -1; side <= 1; side += 2)
                {
                    if (rng.NextDouble() < 0.18) continue;
                    var name = Pick(ZoneBuildings[zone]);
                    var inst = ModelLib.Spawn(name, transform, sm => BuildingMat(name, sm));
                    float x = side * Rand(RoadHalf + 14f, RoadHalf + 30f);
                    float yaw = side < 0 ? 90f : -90f;
                    inst.root.transform.localScale = Vector3.one * Rand(0.9f, 1.25f);
                    AddProp(inst.root.transform, nextBuildingS + Rand(-4, 4), x, 0, yaw + (rng.Next(4) * 90));
                    // drugi rząd dalej (wyższe wieże, panorama)
                    if (rng.NextDouble() < 0.55)
                    {
                        var n2 = Pick(ZoneBuildings[2 - (zone == 2 ? 1 : 0)]);
                        var i2 = ModelLib.Spawn(n2, transform, sm => BuildingMat(n2, sm), false);
                        i2.root.transform.localScale = Vector3.one * Rand(1.1f, 1.6f);
                        AddProp(i2.root.transform, nextBuildingS + Rand(-10, 10), side * Rand(RoadHalf + 45f, RoadHalf + 80f), 0, rng.Next(4) * 90);
                    }
                }
                nextBuildingS += Rand(24f, 34f);
            }
            while (nextTreeS < horizon)
            {
                for (int side = -1; side <= 1; side += 2)
                {
                    if (rng.NextDouble() < 0.35) continue;
                    var tree = MakeTree();
                    AddProp(tree, nextTreeS + Rand(-3, 3), side * Rand(RoadHalf + 3f, RoadHalf + 9f), 0, Rand(0, 360));
                }
                nextTreeS += Rand(9f, 16f);
            }
            while (nextPoleS < horizon)
            {
                for (int side = -1; side <= 1; side += 2)
                    AddProp(MakeLamp(side), nextPoleS, side * (RoadHalf + 1.1f), 0);
                nextPoleS += 42f;
            }
            while (nextGantryS < horizon)
            {
                AddProp(MakeGantry(), nextGantryS, 0, 0);
                nextGantryS += Rand(380f, 520f);
            }
            // sprzątanie za graczem
            for (int i = props.Count - 1; i >= 0; i--)
            {
                if (props[i].s < dist - 40f)
                {
                    Destroy(props[i].t.gameObject);
                    props.RemoveAt(i);
                }
            }
        }

        Material BuildingMat(string model, ModelLib.SubMat sm)
        {
            if (sm.name == "Glass")
            {
                bool a = model.GetHashCode() % 2 == 0;
                var key = a ? "winA" : "winB";
                return Mats.Shared(key, () =>
                {
                    var m = Mats.Emissive(new Color(0.12f, 0.16f, 0.22f), Color.black, 0.92f, true);
                    m.SetTexture(Mats.BaseMap, Proc.Windows(a ? 3 : 9));
                    m.SetTexture("_EmissionMap", Proc.Windows(a ? 3 : 9));
                    m.SetTextureScale(Mats.BaseMap, new Vector2(2, 4));
                    if (a) windowMatA = m; else windowMatB = m;
                    nightEmissive.Add(m); nightEmissiveBase.Add(new Color(1.3f, 1.2f, 1.0f));
                    return m;
                });
            }
            if (sm.name == "Sign")
            {
                return Mats.Shared("sign_" + model, () =>
                {
                    var m = Mats.Emissive(sm.color, sm.color * 0.4f, 0.6f, true);
                    nightEmissive.Add(m); nightEmissiveBase.Add(sm.color * 2.2f);
                    return m;
                });
            }
            return ModelLib.DefaultMaterial(model, sm);
        }

        Transform MakeTree()
        {
            var t = new GameObject("Tree").transform;
            t.SetParent(transform, false);
            var trunk = Mats.Shared("trunk", () => Mats.Lit(new Color(0.3f, 0.2f, 0.12f), 0, 0.2f));
            var leaves = Mats.Shared("leaves" + (rng.Next(3)), () => Mats.Lit(Color.Lerp(new Color(0.12f, 0.35f, 0.08f), new Color(0.3f, 0.5f, 0.12f), Rand(0, 1)), 0, 0.25f));
            float h = Rand(3.5f, 6.5f);
            Proc.Obj("Trunk", Proc.CylMesh(0.15f, h * 0.5f, 8), trunk, t, new Vector3(0, h * 0.25f, 0), Quaternion.Euler(0, 0, 90));
            var crown = Proc.Obj("Crown", Proc.SphereMesh(), leaves, t, new Vector3(0, h * 0.62f, 0));
            crown.transform.localScale = new Vector3(h * 0.38f, h * 0.48f, h * 0.38f);
            if (rng.NextDouble() < 0.6)
            {
                var c2 = Proc.Obj("Crown2", Proc.SphereMesh(), leaves, t, new Vector3(Rand(-0.6f, 0.6f), h * 0.82f, Rand(-0.6f, 0.6f)));
                c2.transform.localScale = Vector3.one * h * 0.26f;
            }
            return t;
        }

        Transform MakeLamp(int side)
        {
            var t = new GameObject("Lamp").transform;
            t.SetParent(transform, false);
            var pole = Mats.Shared("pole", () => Mats.Lit(new Color(0.4f, 0.42f, 0.45f), 0.8f, 0.5f));
            if (lampMat == null)
            {
                lampMat = Mats.Emissive(new Color(1f, 0.95f, 0.8f), Color.black, 0.8f);
                nightEmissive.Add(lampMat); nightEmissiveBase.Add(new Color(4f, 3.2f, 2.2f));
            }
            Proc.Obj("Pole", Proc.CylMesh(0.09f, 9f, 8), pole, t, new Vector3(0, 4.5f, 0), Quaternion.Euler(0, 0, 90));
            Proc.Obj("Arm", Proc.BoxMesh(new Vector3(2.4f, 0.1f, 0.12f)), pole, t, new Vector3(-side * 1.1f, 8.95f, 0));
            Proc.Obj("Head", Proc.BoxMesh(new Vector3(0.7f, 0.12f, 0.3f)), lampMat, t, new Vector3(-side * 2.1f, 8.85f, 0), null, false);
            return t;
        }

        Transform MakeGantry()
        {
            var t = new GameObject("Gantry").transform;
            t.SetParent(transform, false);
            var steel = Mats.Shared("gantry", () => Mats.Lit(new Color(0.55f, 0.57f, 0.6f), 0.8f, 0.5f));
            var signMat = Mats.Shared("sign_green", () =>
            {
                var m = Mats.Emissive(Color.white, Color.black, 0.5f);
                m.SetTexture(Mats.BaseMap, Proc.SignTexture("LAMBO", new Color(0.0f, 0.42f, 0.2f)));
                nightEmissive.Add(m); nightEmissiveBase.Add(new Color(0.25f, 0.3f, 0.28f));
                return m;
            });
            float w = RoadHalf * 2 + 1.5f;
            for (int s = -1; s <= 1; s += 2)
                Proc.Obj("Leg", Proc.BoxMesh(new Vector3(0.35f, 7.2f, 0.35f)), steel, t, new Vector3(s * w * 0.5f, 3.6f, 0));
            Proc.Obj("Beam", Proc.BoxMesh(new Vector3(w, 0.5f, 0.5f)), steel, t, new Vector3(0, 7f, 0));
            for (int i = 0; i < 2; i++)
            {
                var p = Proc.Obj("Sign", Proc.QuadMesh(), signMat, t, new Vector3(-LaneW * 0.75f + i * LaneW * 1.6f, 6.1f, -0.3f), Quaternion.identity, false);
                p.transform.localScale = new Vector3(4.2f, 2.1f, 1);
            }
            return t;
        }

        // ---------------- Aktualizacja ----------------
        public void Advance(float ds, float dt)
        {
            dist += ds;
            curve = Mathf.MoveTowards(curve, curveTarget, dt * 0.0012f);
            timeOfDay = Mathf.Repeat(timeOfDay + dt / dayLength, 1f);
            UpdateScenery();
        }

        void LateUpdate()
        {
            LateUpdateVisuals();
            UpdateLighting();
        }

        void LateUpdateVisuals()
        {
            float total = segments.Count * SegLen;
            for (int i = 0; i < segments.Count; i++)
            {
                while (segS[i] < dist - ViewBack) segS[i] += total;
                float z = segS[i] + SegLen * 0.5f - dist;
                Place(segments[i], 0, 0, z);
            }
            foreach (var p in props)
            {
                float z = p.s - dist;
                Place(p.t, p.x, p.y, z, p.yaw);
            }
            if (ground != null)
            {
                ground.position = new Vector3(Bend(150f, curve) * 0.5f, -0.03f, 300f);
                groundMat.SetTextureOffset(Mats.BaseMap, new Vector2(0, dist / 15f));
            }
        }

        // ---------------- Pora dnia ----------------
        public void SetupLighting(Light sunLight)
        {
            sun = sunLight;
            skyMat = RenderSettings.skybox != null ? new Material(RenderSettings.skybox) : null;
            if (skyMat != null) RenderSettings.skybox = skyMat;
            RenderSettings.ambientMode = UnityEngine.Rendering.AmbientMode.Trilight;
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.Linear;
            RenderSettings.fogStartDistance = 60f;
            RenderSettings.fogEndDistance = 330f;
        }

        static readonly Color DaySky = new Color(0.45f, 0.62f, 0.9f), DayEq = new Color(0.72f, 0.76f, 0.8f), DayGround = new Color(0.32f, 0.3f, 0.26f);
        static readonly Color DuskSky = new Color(0.45f, 0.35f, 0.55f), DuskEq = new Color(0.95f, 0.55f, 0.35f), DuskGround = new Color(0.25f, 0.18f, 0.16f);
        static readonly Color NightSky = new Color(0.06f, 0.08f, 0.16f), NightEq = new Color(0.12f, 0.1f, 0.2f), NightGround = new Color(0.04f, 0.04f, 0.05f);

        /// <summary>Słońce, niebo, mgła i światła miasta zależnie od pory dnia.</summary>
        public void UpdateLighting()
        {
            if (sun == null) return;
            float sunAngle = (timeOfDay - 0.25f) * 360f;          // 0.25 = wschód, 0.75 = zachód
            float elev = Mathf.Sin(sunAngle * Mathf.Deg2Rad);       // -1..1
            float day = Mathf.Clamp01(elev * 3f + 0.25f);
            float dusk = Mathf.Clamp01(1f - Mathf.Abs(elev) * 4f) * (elev > -0.3f ? 1f : 0f);
            night = 1f - day;
            // słońce zawsze nisko i z boku: długie cienie i ładne refleksy na lakierze
            float vis = Mathf.Max(8f, Mathf.Abs(elev) * 55f);
            sun.transform.rotation = Quaternion.Euler(vis, 180f + 35f + timeOfDay * 40f, 0);
            Color sunCol = Color.Lerp(new Color(1f, 0.55f, 0.3f), new Color(1f, 0.95f, 0.88f), Mathf.Clamp01(elev * 2.5f));
            sun.color = Color.Lerp(new Color(0.45f, 0.55f, 0.9f), sunCol, day);
            sun.intensity = Mathf.Lerp(0.35f, 1.35f, day);
            Color sky = Color.Lerp(Color.Lerp(NightSky, DaySky, day), DuskSky, dusk * 0.6f);
            Color eq = Color.Lerp(Color.Lerp(NightEq, DayEq, day), DuskEq, dusk * 0.7f);
            Color gr = Color.Lerp(Color.Lerp(NightGround, DayGround, day), DuskGround, dusk * 0.5f);
            RenderSettings.ambientSkyColor = sky;
            RenderSettings.ambientEquatorColor = eq;
            RenderSettings.ambientGroundColor = gr;
            RenderSettings.fogColor = Color.Lerp(Color.Lerp(new Color(0.05f, 0.06f, 0.12f), new Color(0.7f, 0.78f, 0.88f), day), new Color(0.95f, 0.6f, 0.45f), dusk * 0.6f);
            if (skyMat != null)
            {
                if (skyMat.HasProperty("_SkyTint")) skyMat.SetColor("_SkyTint", Color.Lerp(new Color(0.2f, 0.22f, 0.4f), new Color(0.5f, 0.55f, 0.65f), day));
                if (skyMat.HasProperty("_GroundColor")) skyMat.SetColor("_GroundColor", Color.Lerp(new Color(0.05f, 0.05f, 0.08f), new Color(0.42f, 0.4f, 0.38f), day));
                if (skyMat.HasProperty("_Exposure")) skyMat.SetFloat("_Exposure", Mathf.Lerp(0.25f, 1.25f, day));
                if (skyMat.HasProperty("_AtmosphereThickness")) skyMat.SetFloat("_AtmosphereThickness", Mathf.Lerp(0.7f, 1.0f, day) + dusk * 0.6f);
            }
            float n = Mathf.SmoothStep(0, 1, Mathf.Clamp01((night - 0.25f) * 1.6f));
            reflTimer -= Time.unscaledDeltaTime;
            if (reflTimer <= 0f)
            {
                reflTimer = 1.5f;
                UpdateReflections(sky * 1.3f, eq * 1.4f, gr, n);
            }
            for (int i = 0; i < nightEmissive.Count; i++)
                Mats.SetEmission(nightEmissive[i], nightEmissiveBase[i] * n);
        }

        public void SetZoneOverride(int z) => zone = z;

        Cubemap reflCube;
        float reflTimer;

        /// <summary>
        /// Odbicia na lakierze bez wypiekania światła: mała kostka z gradientem nieba, jasnym horyzontem
        /// i pasami "softboxów" – dzięki temu karoseria ma ładne refleksy w dzień i w nocy.
        /// </summary>
        void UpdateReflections(Color sky, Color horizon, Color groundC, float lights)
        {
            const int N = 32;
            if (reflCube == null)
            {
                reflCube = new Cubemap(N, TextureFormat.RGBA32, false);
                RenderSettings.defaultReflectionMode = UnityEngine.Rendering.DefaultReflectionMode.Custom;
            }
            var px = new Color[N * N];
            for (int f = 0; f < 6; f++)
            {
                var face = (CubemapFace)f;
                for (int y = 0; y < N; y++)
                    for (int x = 0; x < N; x++)
                    {
                        float u = (x + 0.5f) / N * 2 - 1, v = (y + 0.5f) / N * 2 - 1;
                        Vector3 d;
                        switch (face)
                        {
                            case CubemapFace.PositiveX: d = new Vector3(1, -v, -u); break;
                            case CubemapFace.NegativeX: d = new Vector3(-1, -v, u); break;
                            case CubemapFace.PositiveY: d = new Vector3(u, 1, v); break;
                            case CubemapFace.NegativeY: d = new Vector3(u, -1, -v); break;
                            case CubemapFace.PositiveZ: d = new Vector3(u, -v, 1); break;
                            default: d = new Vector3(-u, -v, -1); break;
                        }
                        d.Normalize();
                        Color c = d.y > 0 ? Color.Lerp(horizon, sky, Mathf.Pow(d.y, 0.6f)) : Color.Lerp(horizon * 0.6f, groundC, Mathf.Pow(-d.y, 0.4f));
                        // jasne pasy (latarnie / softboxy) tuż nad horyzontem
                        float band = Mathf.Exp(-Mathf.Pow((d.y - 0.18f) / 0.04f, 2)) * (0.6f + 0.4f * Mathf.Sin(Mathf.Atan2(d.x, d.z) * 6f));
                        c += new Color(1f, 0.95f, 0.85f) * band * (0.35f + lights * 0.8f);
                        px[y * N + x] = c;
                    }
                reflCube.SetPixels(px, face);
            }
            reflCube.Apply(false);
            RenderSettings.customReflectionTexture = reflCube;
        }
    }
}
