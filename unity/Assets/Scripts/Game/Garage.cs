using UnityEngine;

namespace LamboCoin
{
    /// <summary>
    /// Garaż (ekran startowy): ciemny showroom z neonami, obrotnicą, reflektorami i autem gracza.
    /// Stoi z dala od autostrady, kamera orbituje wokół auta i przybliża tuningowane części.
    /// </summary>
    public class Garage : MonoBehaviour
    {
        public static Garage I;
        public static readonly Vector3 Origin = new Vector3(0, 0, -3000f);
        public CarVisual car;
        Transform turntable;
        ReflectionProbe probe;
        Light key, rim;
        float revT;
        int revFlames;
        float spin;
        public bool rotateCar = true;

        void Awake() { I = this; }

        public void Build()
        {
            transform.position = Origin;
            var floorMat = Mats.LitTex(Proc.Radial(new Color(0.16f, 0.17f, 0.2f), new Color(0.03f, 0.03f, 0.04f)), Color.white, 0.2f, 0.88f);
            Proc.Obj("Floor", new MeshBuilder().Flat(Vector3.zero, 40, 40).ToMesh("gfloor"), floorMat, transform, Vector3.zero, null, false);

            // obrotnica z podświetlonym pierścieniem
            turntable = new GameObject("Turntable").transform;
            turntable.SetParent(transform, false);
            var discMat = Mats.Lit(new Color(0.09f, 0.09f, 0.11f), 0.8f, 0.8f);
            Proc.Obj("Disc", new MeshBuilder().Cylinder(Vector3.zero, 3.4f, 0.12f, 64, Vector3.up).ToMesh("disc"), discMat, turntable, new Vector3(0, 0.06f, 0), null, false);
            var ringMat = Mats.Emissive(new Color(0.1f, 0.8f, 0.3f), new Color(0.3f, 2.6f, 0.9f), 0.9f, true);
            Proc.Obj("Ring", new MeshBuilder().Cylinder(Vector3.zero, 3.45f, 0.05f, 64, Vector3.up, false).ToMesh("ringg"), ringMat, transform, new Vector3(0, 0.1f, 0), null, false);

            // ściany i neony
            var wallMat = Mats.Lit(new Color(0.06f, 0.065f, 0.08f), 0.2f, 0.5f);
            Proc.Obj("WallBack", Proc.BoxMesh(new Vector3(26, 9, 0.4f)), wallMat, transform, new Vector3(0, 4.5f, 9f), null, false);
            Proc.Obj("WallL", Proc.BoxMesh(new Vector3(0.4f, 9, 26)), wallMat, transform, new Vector3(-12f, 4.5f, 0), null, false);
            Proc.Obj("WallR", Proc.BoxMesh(new Vector3(0.4f, 9, 26)), wallMat, transform, new Vector3(12f, 4.5f, 0), null, false);
            Proc.Obj("WallF", Proc.BoxMesh(new Vector3(26, 9, 0.4f)), wallMat, transform, new Vector3(0, 4.5f, -11f), null, false);
            Proc.Obj("Ceiling", Proc.BoxMesh(new Vector3(26, 0.3f, 26)), wallMat, transform, new Vector3(0, 8.5f, 0), null, false);
            var neonG = Mats.Emissive(new Color(0.2f, 1f, 0.4f), new Color(0.4f, 3.5f, 1.2f), 0.8f);
            var neonP = Mats.Emissive(new Color(1f, 0.2f, 0.7f), new Color(3.2f, 0.4f, 2.0f), 0.8f);
            var neonC = Mats.Emissive(new Color(0.2f, 0.8f, 1f), new Color(0.4f, 2.0f, 3.2f), 0.8f);
            for (int i = 0; i < 3; i++)
            {
                Proc.Obj("NeonBack", Proc.BoxMesh(new Vector3(22, 0.08f, 0.08f)), i == 1 ? neonP : neonG, transform, new Vector3(0, 1.2f + i * 2.4f, 8.75f), null, false);
            }
            for (int s = -1; s <= 1; s += 2)
            {
                for (int i = 0; i < 6; i++)
                    Proc.Obj("NeonSide", Proc.BoxMesh(new Vector3(0.08f, 6f, 0.08f)), s < 0 ? neonC : neonP, transform, new Vector3(s * 11.75f, 3.5f, -8f + i * 3.2f), null, false);
            }
            // pasy świetlne na suficie
            var panel = Mats.Emissive(Color.white, new Color(2.2f, 2.2f, 2.3f), 0.5f);
            for (int i = -1; i <= 1; i++)
                Proc.Obj("CeilLight", Proc.BoxMesh(new Vector3(0.4f, 0.05f, 10f)), panel, transform, new Vector3(i * 2.6f, 8.3f, 0), null, false);
            // znak LAMBOCOIN z liter-bloków (świecące)
            BuildSign(new Vector3(0, 6.2f, 8.7f), neonG);
            // dekoracje: regał z oponami i felgami, skrzynia narzędziowa, beczki
            var tireMat = Mats.Lit(new Color(0.05f, 0.05f, 0.055f), 0, 0.3f);
            var rimMat = Mats.Lit(new Color(0.8f, 0.8f, 0.85f), 1f, 0.85f);
            var shelfMat = Mats.Lit(new Color(0.25f, 0.27f, 0.3f), 0.7f, 0.5f);
            for (int k = 0; k < 2; k++)
            {
                float sx = k == 0 ? -10.4f : 10.4f;
                Proc.Obj("Shelf", Proc.BoxMesh(new Vector3(1.4f, 0.08f, 6f)), shelfMat, transform, new Vector3(sx, 1.5f, 3f), null);
                Proc.Obj("Shelf2", Proc.BoxMesh(new Vector3(1.4f, 0.08f, 6f)), shelfMat, transform, new Vector3(sx, 3.0f, 3f), null);
                for (int i = 0; i < 4; i++)
                {
                    var t = Proc.Obj("Tire", Proc.CylMesh(0.36f, 0.26f, 20), tireMat, transform, new Vector3(sx, 1.9f, 0.8f + i * 1.4f), Quaternion.Euler(0, 0, 0));
                    Proc.Obj("Rim", Proc.CylMesh(0.22f, 0.28f, 16), rimMat, t.transform, Vector3.zero);
                    Proc.Obj("Tire2", Proc.CylMesh(0.36f, 0.26f, 20), tireMat, transform, new Vector3(sx, 3.4f, 0.8f + i * 1.4f));
                }
            }
            var redMat = Mats.Lit(new Color(0.75f, 0.05f, 0.05f), 0.4f, 0.7f);
            Proc.Obj("ToolChest", Proc.BoxMesh(new Vector3(1.8f, 1.1f, 0.7f)), redMat, transform, new Vector3(-7.5f, 0.55f, 7.8f), null);
            for (int i = 0; i < 4; i++)
                Proc.Obj("Drawer", Proc.BoxMesh(new Vector3(1.6f, 0.02f, 0.02f)), rimMat, transform, new Vector3(-7.5f, 0.2f + i * 0.25f, 7.44f), null, false);
            Proc.Obj("Barrel", Proc.CylMesh(0.4f, 1.0f, 18), Mats.Lit(new Color(0.1f, 0.3f, 0.75f), 0.5f, 0.6f), transform, new Vector3(7.8f, 0.5f, 7.8f), Quaternion.Euler(0, 0, 90));
            Proc.Obj("Barrel2", Proc.CylMesh(0.4f, 1.0f, 18), Mats.Lit(new Color(1f, 0.55f, 0.05f), 0.5f, 0.6f), transform, new Vector3(8.8f, 0.5f, 7.4f), Quaternion.Euler(0, 0, 90));

            // światła: reflektor z cieniem + kontra
            key = new GameObject("KeyLight").AddComponent<Light>();
            key.transform.SetParent(transform, false);
            key.type = LightType.Spot;
            key.transform.localPosition = new Vector3(3.5f, 7.5f, -4f);
            key.transform.LookAt(Origin + new Vector3(0, 0.5f, 0));
            key.spotAngle = 70f;
            key.range = 25f;
            key.intensity = 60f;
            key.color = new Color(1f, 0.96f, 0.9f);
            key.shadows = LightShadows.Soft;
            rim = new GameObject("RimLight").AddComponent<Light>();
            rim.transform.SetParent(transform, false);
            rim.type = LightType.Point;
            rim.transform.localPosition = new Vector3(-4f, 3f, 5f);
            rim.range = 14f;
            rim.intensity = 18f;
            rim.color = new Color(1f, 0.3f, 0.8f);

            // odbicia otoczenia na lakierze
            probe = new GameObject("Probe").AddComponent<ReflectionProbe>();
            probe.transform.SetParent(transform, false);
            probe.transform.localPosition = new Vector3(0, 1.5f, 0);
            probe.mode = UnityEngine.Rendering.ReflectionProbeMode.Realtime;
            probe.refreshMode = UnityEngine.Rendering.ReflectionProbeRefreshMode.ViaScripting;
            probe.timeSlicingMode = UnityEngine.Rendering.ReflectionProbeTimeSlicingMode.AllFacesAtOnce;
            probe.resolution = 128;
            probe.size = new Vector3(26, 10, 22);
            probe.boxProjection = true;
            probe.intensity = 1.1f;
        }

        void BuildSign(Vector3 pos, Material mat)
        {
            // prosty "pixel font" 3x5 dla napisu LAMBOCOIN
            string[] glyphs =
            {
                "100100100100111", // L
                "111101111101101", // A
                "101111111101101", // M
                "110101110101110", // B
                "111101101101111", // O
                "111100100100111", // C
                "111101101101111", // O
                "111010010010111", // I
                "101111111111101", // N
            };
            float px = 0.16f;
            float total = glyphs.Length * 4 * px;
            var mb = new MeshBuilder();
            for (int g = 0; g < glyphs.Length; g++)
                for (int i = 0; i < 15; i++)
                {
                    if (glyphs[g][i] != '1') continue;
                    int cx = i % 3, cy = 4 - i / 3;
                    mb.Box(new Vector3(-total * 0.5f + g * 4 * px + cx * px, cy * px, 0), new Vector3(px * 0.9f, px * 0.9f, 0.06f));
                }
            Proc.Obj("Sign", mb.ToMesh("sign"), mat, transform, pos, null, false);
        }

        public void ShowCar(string carId)
        {
            if (car != null && car.carId == carId) { car.ApplyTuning(); RefreshProbe(); return; }
            if (car != null) Destroy(car.gameObject);
            car = CarVisual.Build(carId, turntable);
            car.transform.localPosition = new Vector3(0, 0.12f, 0);
            car.ApplyTuning();
            RefreshProbe();
        }

        public void RefreshProbe()
        {
            if (probe != null) probe.RenderProbe();
        }

        /// <summary>"Gaz!" – obroty silnika i strzały z wydechu.</summary>
        public void Rev()
        {
            if (car == null) return;
            string snd = Catalog.ExhaustSound(Save.Equipped("exhaust"));
            Sfx.I.Play("rev_" + snd, 1f);
            revT = 1.7f;
            revFlames = 0;
            CameraRig.Shake(0.12f);
        }

        void Update()
        {
            if (turntable != null && rotateCar)
            {
                spin += Time.deltaTime * 12f;
                turntable.localRotation = Quaternion.Euler(0, spin, 0);
            }
            if (revT > 0 && car != null)
            {
                revT -= Time.deltaTime;
                car.Animate(0, 0, 0, revT > 0.5f ? -0.8f * Mathf.Sin(revT * 30f) * 0.5f : 0, 0, Time.deltaTime);
                // płomienie przy zrzucie gazu
                if (revT < 0.55f && revFlames < 3 && car.CanFlame)
                {
                    if (Mathf.Repeat(revT, 0.15f) < Time.deltaTime * 1.5f)
                    {
                        car.Backfire(16);
                        Sfx.I.Play("backfire", 0.9f, Random.Range(0.9f, 1.1f));
                        revFlames++;
                    }
                }
            }
            else if (car != null) car.Animate(0, 0, 0, 0, 0, Time.deltaTime);
        }

        public Vector3 CarPoint(Vector3 local)
        {
            if (car == null) return Origin + local;
            return turntable.TransformPoint(car.transform.localPosition + local);
        }

        /// <summary>Kamera pokazuje część auta odpowiadającą kategorii tuningu.</summary>
        public void FocusCategory(string cat)
        {
            var rig = CameraRig.I;
            if (rig == null || car == null) return;
            float L = car.length, W = car.width;
            rotateCar = cat == "paint" || cat == "decal" || cat == "upgrades" || cat == null;
            if (!rotateCar) { spin = 0; turntable.localRotation = Quaternion.identity; }
            switch (cat)
            {
                case "rims": rig.Focus(Origin + new Vector3(W * 0.5f, 0.4f, L * 0.3f), 255f, 8f, 3.2f); break;
                case "front": rig.Focus(Origin + new Vector3(0, 0.4f, L * 0.45f), 180f + 25f, 10f, 4.2f); break;
                case "hood": rig.Focus(Origin + new Vector3(0, 0.9f, L * 0.25f), 180f + 15f, 32f, 4.4f); break;
                case "lights": rig.Focus(Origin + new Vector3(0, 0.6f, L * 0.45f), 180f - 30f, 6f, 4.5f); break;
                case "rear":
                case "exhaust": rig.Focus(Origin + new Vector3(0, 0.45f, -L * 0.45f), 20f, 8f, 4.0f); break;
                case "spoiler": rig.Focus(Origin + new Vector3(0, 1.1f, -L * 0.35f), 30f, 22f, 5.0f); break;
                default: rig.Focus(Origin + new Vector3(0, 0.6f, 0), 215f, 12f, 7.6f); break;
            }
        }

        public void SetActive(bool on)
        {
            gameObject.SetActive(on);
        }
    }
}
