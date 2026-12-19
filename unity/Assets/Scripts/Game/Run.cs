using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    /// <summary>
    /// Jeden przejazd: gracz, reżyser odcinków (ruch, konwoje tirów z lawetami, korki, zakręty z driftem,
    /// latająca Tesla), monety, power-upy, czas w powietrzu z mnożnikiem i mnożnik stylu dla monet.
    /// </summary>
    public class Run : MonoBehaviour
    {
        public static Run I;
        public World world;
        public Traffic traffic;
        public CarVisual car;
        public CarVisual teslaCar;

        // ---- stan ----
        public bool running, paused, crashed;
        public float runTime;
        public float V;                         // prędkość gracza [m/s]
        public int lane = 1, targetLane = 1;
        public float x, y, vy;
        Vehicle onVeh;
        public const float G = 22f, PlayerLen = 4.5f, PlayerHalfW = 0.95f, LaneSpeed = 22f, FlightH = 9f;
        public float PlayerS => world.dist;
        public bool OnRoad => y <= 0.001f && onVeh == null && teslaT <= 0;

        // ---- wynik ----
        public float coinsF;
        public long Coins => (long)coinsF;
        public float style;
        public int StyleMult { get; private set; } = 1;
        public float airTime, airPoints, bestAirRun;
        public int maxStyleMult = 1;
        public float driftAmount, driftTime;
        public int nearCombo;
        float comboTimer;
        public int revives;

        public static readonly float[] StyleSteps = { 0, 150, 500, 1200, 3000, 7000, 15000 };
        public static readonly int[] StyleMults = { 1, 2, 3, 5, 10, 20, 30 };
        public static readonly int[] AirTiers = { 1, 2, 3, 5, 10, 20, 30 };   // co 5 s w powietrzu

        public static int AirTier(float t) => AirTiers[Mathf.Clamp((int)(t / 5f), 0, AirTiers.Length - 1)];

        public float NextStyleStep
        {
            get
            {
                for (int i = 0; i < StyleSteps.Length; i++) if (style < StyleSteps[i]) return StyleSteps[i];
                return StyleSteps[StyleSteps.Length - 1];
            }
        }
        public float PrevStyleStep
        {
            get
            {
                float p = 0;
                for (int i = 0; i < StyleSteps.Length; i++) if (style >= StyleSteps[i]) p = StyleSteps[i];
                return p;
            }
        }

        // ---- power-upy ----
        public float shieldT, magnetT, doubleT, teslaT, teslaMax, graceT;

        // ---- zdarzenia dla UI ----
        public System.Action<string, Color, float> OnPopup;
        public System.Action OnCrash;

        // ---- monety, znajdźki, latające przeszkody ----
        class CoinObj { public Transform t; public float s, x, y; public Vehicle attach; public float offset; public bool magnet; }
        class Pickup { public Transform t; public string type; public float s, x, y; }
        class Flyer { public Transform t; public bool bird; public float s, x, y, speed, phase; public Transform[] anim; public bool hit; }
        readonly List<CoinObj> coins = new List<CoinObj>();
        readonly Stack<Transform> coinPool = new Stack<Transform>();
        readonly List<Pickup> pickups = new List<Pickup>();
        readonly List<Flyer> flyers = new List<Flyer>();
        Mesh coinMesh;
        Material coinMat;
        Transform objRoot;

        // ---- reżyser ----
        enum Sec { Intro, Traffic, Convoy, Jam, Curve, Tesla }
        Sec sec;
        float secEnd, nextRowS, nextFlyerS;
        int secIndex;
        int jamSide;
        float tutorialStep;
        ParticleSystem hover;

        void Awake() { I = this; }

        public void Init()
        {
            objRoot = new GameObject("RunObjects").transform;
            objRoot.SetParent(transform, false);
            coinMesh = new MeshBuilder().Cylinder(Vector3.zero, 0.42f, 0.09f, 24, Vector3.forward).ToMesh("coin");
            coinMat = Mats.Emissive(new Color(1f, 0.74f, 0.18f), new Color(0.45f, 0.28f, 0.02f), 0.92f);
            coinMat.SetFloat(Mats.Metallic, 1f);
        }

        // ================= start / koniec =================
        public void Begin()
        {
            Clear();
            world.Reset();
            traffic.Clear();
            running = true; paused = false; crashed = false;
            runTime = 0; V = 24f;
            lane = targetLane = 1; x = 0; y = 0; vy = 0; onVeh = null;
            coinsF = 0; style = 0; StyleMult = 1; maxStyleMult = 1;
            airTime = airPoints = bestAirRun = 0;
            driftAmount = driftTime = 0; nearCombo = 0; revives = 0;
            shieldT = magnetT = doubleT = teslaT = 0; graceT = 1.5f;
            sec = Sec.Intro; secEnd = 380f; secIndex = 0;
            nextRowS = 140f; nextFlyerS = 0;
            tutorialStep = Save.D.tutorialDone ? 99 : 0;
            car.gameObject.SetActive(true);
            car.ApplyTuning();
            if (teslaCar != null) teslaCar.gameObject.SetActive(false);
            Sfx.I.EngineSound(Catalog.ExhaustSound(car.exhaustId));
            Sfx.I.EngineOn(true, 0.45f);
            Sfx.I.Music("music_run");
            world.active = true;
        }

        void Clear()
        {
            foreach (var c in coins) ReleaseCoin(c.t);
            coins.Clear();
            foreach (var p in pickups) Destroy(p.t.gameObject);
            pickups.Clear();
            foreach (var f in flyers) Destroy(f.t.gameObject);
            flyers.Clear();
        }

        public void Revive()
        {
            crashed = false;
            running = true;
            revives++;
            shieldT = Mathf.Max(shieldT, 3f);
            graceT = 1.5f;
            y = 0; vy = 0; onVeh = null;
            // usuwamy pojazdy tuż przed graczem
            for (int i = traffic.list.Count - 1; i >= 0; i--)
            {
                var v = traffic.list[i];
                if (v.s > PlayerS - 15f && v.s < PlayerS + 70f) { v.s = PlayerS - 100f; }
            }
            Time.timeScale = 1f;
            Sfx.I.EngineOn(true, 0.45f);
            Popup("DRUGA SZANSA!", new Color(0.4f, 1f, 0.6f), 1.2f);
        }

        void Popup(string text, Color c, float size = 1f) => OnPopup?.Invoke(text, c, size);

        // ================= główna pętla =================
        void Update()
        {
            if (!running || paused) return;
            float dt = Mathf.Min(Time.deltaTime, 0.05f);
            if (crashed) return;
            runTime += dt;
            Save.D.playSeconds += dt;

            HandleInput();

            float baseV = 24f + 46f * (1f - Mathf.Exp(-runTime / 150f));
            float targetV = baseV * (teslaT > 0 ? 1.15f : 1f);
            V = Mathf.MoveTowards(V, targetV, dt * 6f);

            world.Advance(V * dt, dt);
            Direct();
            traffic.Tick(dt, PlayerS, LaneChangeRate(), targetLane);
            PlayerPhysics(dt);
            Collisions();
            UpdateCoins(dt);
            UpdatePickups(dt);
            UpdateFlyers(dt);
            UpdateTimers(dt);
            UpdateDrift(dt);
            UpdateAir(dt);
            UpdateStyleMult();
            Tutorial();
            UpdateVisuals(dt);
        }

        float LaneChangeRate()
        {
            if (sec == Sec.Jam || sec == Sec.Curve) return 0.02f;
            return Mathf.Lerp(0.03f, 0.12f, Mathf.Clamp01(runTime / 180f));
        }

        void HandleInput()
        {
            var sw = Swipe.Read();
            switch (sw)
            {
                case SwipeDir.Left:
                    if (targetLane > 0) { targetLane--; Sfx.I.Play("whoosh", 0.25f, 1.4f); if (driftAmount > 0.3f) DriftSwing(); }
                    break;
                case SwipeDir.Right:
                    if (targetLane < 2) { targetLane++; Sfx.I.Play("whoosh", 0.25f, 1.4f); if (driftAmount > 0.3f) DriftSwing(); }
                    break;
                case SwipeDir.Up:
                    if (teslaT <= 0 && (OnRoad || (onVeh != null && onVeh.kind != VKind.Carrier)))
                    {
                        // skok: wystarczy, żeby wskoczyć na dach tira prosto z drogi
                        onVeh = null;
                        vy = 10.2f;
                        Sfx.I.Play("whoosh", 0.5f, 0.9f);
                    }
                    break;
                case SwipeDir.Down:
                    if (teslaT <= 0 && !OnRoad && onVeh == null) vy = Mathf.Min(vy, -18f);
                    break;
            }
        }

        void DriftSwing()
        {
            AddStyle(50, "DRIFT SWING +50", new Color(1f, 0.5f, 0.9f));
        }

        // ================= fizyka gracza =================
        void PlayerPhysics(float dt)
        {
            float prevY = y;
            float tx = World.LaneX(targetLane);
            x = Mathf.MoveTowards(x, tx, LaneSpeed * dt);
            if (Mathf.Abs(x - tx) < 0.01f) lane = targetLane;

            if (teslaT > 0)
            {
                y = Mathf.Lerp(y, FlightH + Mathf.Sin(runTime * 2f) * 0.3f, dt * 2.2f);
                vy = 0; onVeh = null;
                return;
            }

            if (onVeh != null)
            {
                var v = onVeh;
                float rear = v.s - v.len * 0.5f;
                float relFront = PlayerS + PlayerLen * 0.5f - rear;
                float relCenter = PlayerS - rear;
                if (Mathf.Abs(x - v.x) > v.halfW + 0.7f)
                {
                    onVeh = null; vy = 0;             // zjechał bokiem z dachu
                }
                else if (v.kind == VKind.Carrier && relFront < Traffic.RampLen)
                {
                    y = Mathf.Clamp01(relFront / Traffic.RampLen) * Traffic.DeckH;
                    vy = Traffic.DeckH / Traffic.RampLen * Mathf.Max(5f, V - v.speed);
                }
                else if (relCenter < v.len)
                {
                    y = v.roofH; vy = 0;
                }
                else
                {
                    // koniec lawety / dachu: wybicie. Im szybciej jedziesz, tym dalej lecisz.
                    onVeh = null;
                    y = v.roofH;
                    vy = v.kind == VKind.Carrier ? 6f + 0.12f * V : 4.2f + 0.06f * V;
                    Sfx.I.Play("whoosh", 0.7f, 0.8f);
                    if (v.kind == VKind.Carrier) { Popup("W GÓRĘ!", new Color(0.5f, 0.9f, 1f), 1.1f); car.Backfire(10); }
                }
            }
            else
            {
                vy -= G * dt;
                y += vy * dt;
                // lądowanie na dachach
                if (vy <= 0)
                {
                    foreach (var v in traffic.list)
                    {
                        if (!Overlap(v, 0.1f)) continue;
                        if (prevY >= v.roofH - 0.3f && y <= v.roofH)
                        {
                            if (v.kind == VKind.Car)
                            {
                                y = v.roofH; vy = 9.5f;
                                AddStyle(40, "SKOK PO DACHU +40", new Color(1f, 0.85f, 0.3f));
                                Sfx.I.Play("land", 0.6f, 1.3f);
                                Fx.Sparks(world.WorldPos(x, y, 0), 10);
                            }
                            else
                            {
                                onVeh = v; y = v.roofH; vy = 0;
                                Sfx.I.Play("land", 0.7f, 1.1f);
                                if (!v.landedOn) { v.landedOn = true; AddStyle(30, "DACH TIRA +30", new Color(0.6f, 1f, 0.6f)); }
                            }
                            break;
                        }
                    }
                }
                if (y <= 0f && onVeh == null)
                {
                    bool wasAir = prevY > 0.05f;
                    y = 0; vy = 0;
                    if (wasAir)
                    {
                        Sfx.I.Play("land", 0.9f);
                        Fx.Dust(world.WorldPos(x, 0.2f, -1f), 10);
                        CameraRig.Shake(0.25f);
                    }
                }
            }
        }

        bool Overlap(Vehicle v, float margin)
        {
            float ds = Mathf.Abs(v.s - PlayerS);
            float dx = Mathf.Abs(v.x - x);
            return ds < (v.len + PlayerLen) * 0.5f - margin && dx < v.halfW + PlayerHalfW - 0.25f - margin;
        }

        void Collisions()
        {
            if (teslaT > 0) return;
            foreach (var v in traffic.list)
            {
                // mijanka na styk = styl
                if (!v.passed && v.s + v.len * 0.5f < PlayerS - PlayerLen * 0.5f)
                {
                    v.passed = true;
                    float dx = Mathf.Abs(v.x - x);
                    if (y < 1f && dx > 1.8f && dx < 4.4f && V - v.speed > 6f)
                    {
                        nearCombo++;
                        comboTimer = 2.5f;
                        int pts = 20 * Mathf.Min(nearCombo, 10);
                        AddStyle(pts, nearCombo > 1 ? $"NA STYK x{nearCombo} +{pts}" : $"NA STYK +{pts}", new Color(0.4f, 0.9f, 1f));
                        Sfx.I.Play("whoosh", 0.6f, Random.Range(0.9f, 1.1f));
                    }
                }
                if (v == onVeh || !Overlap(v, 0.15f)) continue;
                if (y >= v.roofH - 0.3f) continue;   // nad pojazdem albo na nim
                if (v.kind == VKind.Carrier && y < Traffic.DeckH - 0.3f && v.s > PlayerS)
                {
                    // na lawetę zawsze da się wjechać, z każdą prędkością
                    float relFront = PlayerS + PlayerLen * 0.5f - (v.s - v.len * 0.5f);
                    if (relFront < Traffic.RampLen + 1.5f)
                    {
                        onVeh = v;
                        Sfx.I.Play("ramp", 0.9f);
                        CameraRig.Shake(0.15f);
                        continue;
                    }
                }
                Hit(v);
                if (crashed) return;
            }
        }

        void Hit(Vehicle v)
        {
            if (graceT > 0) return;
            if (shieldT > 0)
            {
                Fx.Boom(world.WorldPos(v.x, 1f, v.s - PlayerS));
                Sfx.I.Play("shield", 0.9f);
                v.s = PlayerS - 200f; // znika z drogi
                AddStyle(60, "TARCZA! +60", new Color(0.4f, 0.9f, 1f));
                graceT = 0.4f;
                return;
            }
            crashed = true;
            Fx.Boom(world.WorldPos(x, 0.8f, 1.5f));
            Sfx.I.Play("crash", 1f);
            Sfx.I.EngineOn(false);
            Sfx.I.StopLoops();
            Sfx.Haptic();
            CameraRig.Shake(0.8f);
            if (airTime > 0.5f) EndAir(false);
            OnCrash?.Invoke();
        }

        // ================= powietrze i styl =================
        void UpdateAir(float dt)
        {
            bool inAir = !OnRoad;
            if (inAir)
            {
                float before = airTime;
                airTime += dt;
                int tier = AirTier(airTime);
                airPoints += 20f * tier * dt * StyleUpgradeMul();
                if (AirTier(before) != tier)
                {
                    Popup($"POWIETRZE x{tier}!", new Color(0.6f, 0.85f, 1f), 1.3f);
                    Sfx.I.Play("mult_up", 0.8f, 1f + tier * 0.02f);
                }
            }
            else if (airTime > 0f)
            {
                EndAir(true);
            }
        }

        void EndAir(bool landed)
        {
            if (airTime > 0.6f && landed)
            {
                int pts = Mathf.RoundToInt(airPoints);
                style += pts;
                Popup($"{airTime:0.0} s W POWIETRZU  +{pts}", new Color(0.55f, 0.85f, 1f), 1.15f);
            }
            bestAirRun = Mathf.Max(bestAirRun, airTime);
            airTime = 0; airPoints = 0;
        }

        float StyleUpgradeMul() => 1f + 0.15f * Save.Upgrade("style");

        public void AddStyle(float pts, string label, Color c)
        {
            pts *= StyleUpgradeMul();
            style += pts;
            if (label != null) Popup(label, c, 0.9f);
        }

        void UpdateStyleMult()
        {
            int m = 1;
            for (int i = 0; i < StyleSteps.Length; i++) if (style >= StyleSteps[i]) m = StyleMults[i];
            if (m > StyleMult)
            {
                Popup($"MNOŻNIK STYLU x{m}", new Color(1f, 0.4f, 0.85f), 1.5f);
                Sfx.I.Play("mult_up", 1f);
                Fx.Confetti(world.WorldPos(x, 2f, 6f), 40);
            }
            StyleMult = m;
            maxStyleMult = Mathf.Max(maxStyleMult, m);
        }

        void UpdateDrift(float dt)
        {
            float target = Mathf.Clamp01(Mathf.Abs(world.curve) / 0.0016f);
            if (teslaT > 0 || y > 0.3f) target = 0;
            driftAmount = Mathf.MoveTowards(driftAmount, target, dt * 1.5f);
            if (driftAmount > 0.35f)
            {
                driftTime += dt;
                style += 30f * driftAmount * dt * StyleUpgradeMul();
                if (Mathf.FloorToInt(driftTime) != Mathf.FloorToInt(driftTime - dt) && Mathf.FloorToInt(driftTime) % 3 == 0)
                    Popup($"DRIFT {Mathf.FloorToInt(driftTime)} s", new Color(1f, 0.45f, 0.85f), 0.9f);
            }
            else driftTime = 0;
            car.SetSmoke(driftAmount > 0.35f && y < 0.2f, 45f * driftAmount);
            Sfx.I.SetLoop("screech", driftAmount > 0.35f && y < 0.2f ? 0.35f * driftAmount : 0f, 0.9f + driftAmount * 0.2f);
        }

        void UpdateTimers(float dt)
        {
            if (comboTimer > 0) { comboTimer -= dt; if (comboTimer <= 0) nearCombo = 0; }
            graceT = Mathf.Max(0, graceT - dt);
            shieldT = Mathf.Max(0, shieldT - dt);
            magnetT = Mathf.Max(0, magnetT - dt);
            doubleT = Mathf.Max(0, doubleT - dt);
            if (teslaT > 0)
            {
                teslaT -= dt;
                if (teslaT <= 0) EndTesla();
            }
        }

        // ================= Tesla =================
        void StartTesla()
        {
            teslaMax = 12f + 2.5f * Save.Upgrade("tesla");
            teslaT = teslaMax;
            onVeh = null;
            car.gameObject.SetActive(false);
            if (teslaCar != null) teslaCar.gameObject.SetActive(true);
            if (hover == null && teslaCar != null) hover = Fx.HoverSmoke(teslaCar.body);
            if (hover != null) { var em = hover.emission; em.rateOverTime = 60; }
            Sfx.I.Play("powerup", 1f);
            Sfx.I.Play("nitro", 0.8f);
            Popup("LATAJĄCA TESLA!", new Color(0.7f, 0.9f, 1f), 1.6f);
            nextFlyerS = PlayerS + 120f;
            // monety w powietrzu na start lotu
            for (int i = 0; i < 12; i++) AddCoin(PlayerS + 60f + i * 7f, World.LaneX(targetLane), FlightH + 0.4f);
        }

        void EndTesla()
        {
            teslaT = 0;
            if (hover != null) { var em = hover.emission; em.rateOverTime = 0; }
            if (teslaCar != null) teslaCar.gameObject.SetActive(false);
            car.gameObject.SetActive(true);
            vy = 0;
            shieldT = Mathf.Max(shieldT, 2.5f);   // bezpieczne lądowanie
            Sfx.I.SetLoop("tesla", 0f);
            Sfx.I.SetLoop("drone", 0f);
        }

        // ================= reżyser =================
        void Direct()
        {
            if (PlayerS > secEnd) NextSection();
            while (nextRowS < PlayerS + 300f)
            {
                float s = nextRowS;
                float rowT = Mathf.Lerp(1.45f, 0.85f, Mathf.Clamp01(runTime / 200f));
                switch (sec)
                {
                    case Sec.Intro:
                        TrafficRow(s, 1, 16f, 0.9f);
                        nextRowS += V * 1.8f;
                        break;
                    case Sec.Traffic:
                        TrafficRow(s, Random.value < 0.45f ? 2 : 1, Random.Range(13f, 22f), 0.55f);
                        nextRowS += V * rowT;
                        break;
                    case Sec.Convoy:
                        nextRowS += Convoy(s) + V * 0.9f;
                        break;
                    case Sec.Jam:
                        JamRow(s);
                        nextRowS += 8.5f;
                        break;
                    case Sec.Curve:
                        TrafficRow(s, 1, 15f, 0.8f, true);
                        nextRowS += V * 1.7f;
                        break;
                    case Sec.Tesla:
                        TrafficRow(s, 1, 17f, 0.5f);
                        nextRowS += V * 1.4f;
                        break;
                }
            }
        }

        void NextSection()
        {
            secIndex++;
            if (sec == Sec.Curve) world.curveTarget = 0;
            // kolejność: dużo różnorodności, konwój często (to najbardziej widowiskowe)
            Sec[] cycle = { Sec.Convoy, Sec.Traffic, Sec.Curve, Sec.Convoy, Sec.Jam, Sec.Traffic, Sec.Tesla, Sec.Convoy, Sec.Curve, Sec.Jam };
            sec = cycle[(secIndex - 1) % cycle.Length];
            float len = 500f;
            switch (sec)
            {
                case Sec.Traffic: len = 650f; break;
                case Sec.Convoy: len = 520f + V * 4f; break;
                case Sec.Jam: len = 420f; jamSide = Random.value < 0.5f ? 0 : 2; Popup(jamSide == 0 ? "KOREK PO LEWEJ!" : "KOREK PO PRAWEJ!", new Color(1f, 0.7f, 0.3f), 1f); break;
                case Sec.Curve:
                    len = 750f;
                    world.curveTarget = (Random.value < 0.5f ? -1f : 1f) * Random.Range(0.0013f, 0.0019f);
                    Popup("ZAKRĘTY – DRIFT!", new Color(1f, 0.45f, 0.85f), 1.1f);
                    break;
                case Sec.Tesla: len = 380f; break;
            }
            secEnd = PlayerS + 300f + len;  // odcinek zaczyna się tam, gdzie właśnie spawnujemy
            if (sec == Sec.Tesla)
            {
                int l = Random.Range(0, 3);
                AddPickup("tesla", PlayerS + 300f, World.LaneX(l));
            }
        }

        /// <summary>Rząd aut: zawsze zostaje co najmniej jeden wolny pas; w wolnym pasie monety.</summary>
        void TrafficRow(float s, int cars, float speed, float coinChance, bool weave = false)
        {
            int free = Random.Range(0, 3);
            int placed = 0;
            var lanes = new List<int> { 0, 1, 2 };
            lanes.Remove(free);
            Shuffle(lanes);
            foreach (int l in lanes)
            {
                if (placed >= cars) break;
                if (!traffic.LaneFree(l, s - 14f, s + 14f)) continue;
                traffic.Spawn(VKind.Car, l, s + Random.Range(-3f, 3f), speed * Random.Range(0.92f, 1.08f));
                placed++;
            }
            float boost = Save.D.playSeconds < 3600f ? 0.15f : 0f;
            if (Random.value < coinChance + boost)
            {
                int n = Random.Range(5, 9);
                for (int i = 0; i < n; i++)
                {
                    int cl = weave ? Mathf.Clamp(free + Mathf.RoundToInt(Mathf.Sin(i * 0.7f)), 0, 2) : free;
                    if (weave && !traffic.LaneFree(cl, s - 20f + i * 4.5f - 3f, s - 20f + i * 4.5f + 3f)) cl = free;
                    AddCoin(s - 20f + i * 4.5f, World.LaneX(cl), 0.9f);
                }
            }
            if (Random.value < 0.07f)
            {
                string[] types = { "magnet", "shield", "x2", "magnet", "shield" };
                AddPickup(types[Random.Range(0, types.Length)], s + 10f, World.LaneX(free));
            }
        }

        void JamRow(float s)
        {
            // jeden boczny pas stoi w korku, środek i druga strona – szybki ruch od czasu do czasu
            if (traffic.LaneFree(jamSide, s - 5f, s + 5f))
            {
                var v = traffic.Spawn(VKind.Car, jamSide, s, Random.Range(3f, 6f));
                v.jam = true;
            }
            if (Random.value < 0.3f)
            {
                int other = jamSide == 0 ? 1 : 1;
                if (Random.value < 0.4f) other = jamSide == 0 ? 2 : 0;
                if (Random.value < 0.25f && traffic.LaneFree(other, s - 30f, s + 30f))
                {
                    if (Random.value < 0.35f)
                    {
                        // tir w korku: okazja do wskoczenia na dach (skok z drogi)
                        traffic.Spawn(VKind.Truck, other, s, Random.Range(6f, 9f));
                    }
                    else traffic.Spawn(VKind.Car, other, s, Random.Range(9f, 14f));
                }
            }
            if (Random.value < 0.25f) AddCoin(s, World.LaneX(1), 0.9f);
        }

        /// <summary>
        /// Konwój: laweta (rampa) i za nią tiry w odległościach dobranych do prędkości – im szybciej,
        /// tym dalszy skok, więc tiry są rozstawione szerzej. Nad trasą lotu łuk monet.
        /// Zwraca długość zajętą przez konwój.
        /// </summary>
        float Convoy(float s)
        {
            int l = Random.Range(0, 3);
            float vt = Random.Range(15f, 19f);
            float rel = Mathf.Max(8f, V - vt);
            var carrier = traffic.Spawn(VKind.Carrier, l, s + Traffic.CarrierLen * 0.5f, vt);
            // monety na rampie i pokładzie
            for (int i = 0; i < 5; i++) AddCoinOn(carrier, -Traffic.CarrierLen * 0.5f + 2f + i * 3f, 0f);
            float cursorFront = Traffic.CarrierLen * 0.5f;      // przód poprzedniego pojazdu (względem lawety)
            float vy0 = 6f + 0.12f * V;
            int trucks = Random.Range(2, 5) + (V > 45f ? 1 : 0);
            int curLane = l;
            Vehicle prev = carrier;
            for (int k = 0; k < trucks; k++)
            {
                float tAir = 2f * vy0 / G;
                float jump = rel * tAir;
                int nextLane = curLane;
                if (k > 0 && Random.value < 0.35f) nextLane = Mathf.Clamp(curLane + (Random.value < 0.5f ? -1 : 1), 0, 2);
                // łuk monet po trajektorii lotu (prowadzi też na sąsiedni pas, jeśli następny tir jest obok)
                for (int i = 1; i <= 6; i++)
                {
                    float t = tAir * i / 7f;
                    float dy = vy0 * t - 0.5f * G * t * t;
                    float lx = Mathf.Lerp(World.LaneX(curLane), World.LaneX(nextLane), Mathf.Clamp01(i / 4f));
                    AddCoinOn(carrier, cursorFront + rel * t, Traffic.DeckH + dy + 0.6f, lx - World.LaneX(l));
                }
                float rearOffset = cursorFront + jump * Random.Range(0.55f, 0.75f);
                float centerOffset = rearOffset + Traffic.TruckLen * 0.5f;
                bool carrierAgain = k == trucks - 1 && Random.value < 0.3f;
                var t2 = traffic.Spawn(carrierAgain ? VKind.Carrier : VKind.Truck, nextLane, carrier.s + centerOffset + (carrierAgain ? (Traffic.CarrierLen - Traffic.TruckLen) * 0.5f : 0f), vt);
                for (int i = 0; i < 3; i++) AddCoinOn(t2, -2.5f + i * 2.5f, t2.roofH + 0.6f);
                cursorFront = (t2.s - carrier.s) + t2.len * 0.5f;
                vy0 = carrierAgain ? 6f + 0.12f * V : 4.2f + 0.06f * V;
                curLane = nextLane;
                prev = t2;
            }
            // auta na pozostałych pasach (rzadko), żeby było co omijać
            for (int other = 0; other < 3; other++)
            {
                if (other == l || Random.value < 0.6f) continue;
                if (traffic.LaneFree(other, s - 10f, s + 10f)) traffic.Spawn(VKind.Car, other, s + Random.Range(-5f, 5f), vt * 0.9f);
            }
            return cursorFront + 20f;
        }

        static void Shuffle(List<int> l)
        {
            for (int i = l.Count - 1; i > 0; i--) { int j = Random.Range(0, i + 1); (l[i], l[j]) = (l[j], l[i]); }
        }

        // ================= monety =================
        Transform GetCoin()
        {
            Transform t = coinPool.Count > 0 ? coinPool.Pop() : null;
            if (t == null)
            {
                t = Proc.Obj("Coin", coinMesh, coinMat, objRoot, Vector3.zero, null, false).transform;
            }
            t.gameObject.SetActive(true);
            return t;
        }

        void ReleaseCoin(Transform t)
        {
            t.gameObject.SetActive(false);
            coinPool.Push(t);
        }

        void AddCoin(float s, float x, float y)
        {
            coins.Add(new CoinObj { t = GetCoin(), s = s, x = x, y = y });
        }

        void AddCoinOn(Vehicle v, float offset, float yAbs, float dx = 0f)
        {
            coins.Add(new CoinObj { t = GetCoin(), attach = v, offset = offset, s = v.s + offset, x = v.x + dx, y = yAbs > 0 ? yAbs : 0.9f });
            if (yAbs <= 0f)
            {
                // na rampie: wysokość zależna od pozycji na rampie
                float r = offset + Traffic.CarrierLen * 0.5f;
                coins[coins.Count - 1].y = (r < Traffic.RampLen ? r / Traffic.RampLen * Traffic.DeckH : Traffic.DeckH) + 0.8f;
            }
        }

        void UpdateCoins(float dt)
        {
            float magnetR = magnetT > 0 ? 14f : 0f;
            float py = y + 0.6f;
            for (int i = coins.Count - 1; i >= 0; i--)
            {
                var c = coins[i];
                if (c.attach != null && !c.magnet)
                {
                    if (!traffic.list.Contains(c.attach)) c.attach = null;
                    else { c.s = c.attach.s + c.offset; }
                }
                float ds = c.s - PlayerS;
                if (magnetR > 0 && ds < magnetR && ds > -2f) c.magnet = true;
                if (c.magnet)
                {
                    c.attach = null;
                    c.s = Mathf.MoveTowards(c.s, PlayerS, (V + 25f) * dt);
                    c.x = Mathf.MoveTowards(c.x, x, 25f * dt);
                    c.y = Mathf.MoveTowards(c.y, py, 25f * dt);
                    ds = c.s - PlayerS;
                }
                if (Mathf.Abs(ds) < 1.7f && Mathf.Abs(c.x - x) < 1.5f && Mathf.Abs(c.y - py) < 1.7f)
                {
                    CollectCoin(c);
                    coins.RemoveAt(i);
                    continue;
                }
                if (ds < -10f || ds > 600f)
                {
                    ReleaseCoin(c.t);
                    coins.RemoveAt(i);
                    continue;
                }
            }
        }

        public float CoinValue()
        {
            var cd = Catalog.Car(Save.D.car);
            float v = StyleMult * Save.EarlyBoost * (1f + 0.1f * Save.Upgrade("coins") + cd.coinBonus);
            if (doubleT > 0) v *= 2f;
            return v;
        }

        void CollectCoin(CoinObj c)
        {
            coinsF += CoinValue();
            Fx.Coin(c.t.position);
            Sfx.I.Play("coin", 0.55f, 1f + Mathf.Repeat(Time.time * 3f, 0.2f));
            ReleaseCoin(c.t);
        }

        // ================= znajdźki =================
        void AddPickup(string type, float s, float x)
        {
            var root = new GameObject("Pickup_" + type).transform;
            root.SetParent(objRoot, false);
            Color c = type == "magnet" ? new Color(1f, 0.25f, 0.3f) : type == "shield" ? new Color(0.3f, 0.85f, 1f) : type == "x2" ? new Color(1f, 0.85f, 0.2f) : new Color(0.85f, 0.95f, 1f);
            var orb = Proc.Obj("Orb", Proc.SphereMesh(), Mats.Emissive(c * 0.6f, c * 2.2f, 0.9f), root, Vector3.zero, null, false);
            orb.transform.localScale = Vector3.one * 0.7f;
            var ring = Proc.Obj("Ring", new MeshBuilder().Cylinder(Vector3.zero, 0.85f, 0.08f, 28, Vector3.forward, false).ToMesh("ring"), Mats.Emissive(c, c * 3f, 0.9f, true), root, Vector3.zero, null, false);
            var glow = Proc.Obj("Glow", Proc.QuadMesh(), Mats.UnlitTransparent(new Color(c.r, c.g, c.b, 0.55f), Proc.SoftDot()), root, Vector3.zero, null, false);
            glow.transform.localScale = Vector3.one * 3.2f;
            if (type == "tesla")
            {
                // mini Tesla w środku kuli
                var mini = ModelLib.Spawn("sedan_rs", root, sm => sm.name == "Paint" ? Mats.Shared("tesla_white", () => Mats.Lit(new Color(0.95f, 0.96f, 0.98f), 0.4f, 0.9f, true)) : null, false);
                mini.root.transform.localScale = Vector3.one * 0.32f;
                mini.root.transform.localPosition = new Vector3(0, -0.2f, 0);
                orb.transform.localScale = Vector3.one * 1.1f;
                orb.GetComponent<MeshRenderer>().sharedMaterial = Mats.Glass(new Color(0.7f, 0.85f, 1f, 0.35f));
            }
            pickups.Add(new Pickup { t = root, type = type, s = s, x = x, y = 1.3f });
        }

        void UpdatePickups(float dt)
        {
            for (int i = pickups.Count - 1; i >= 0; i--)
            {
                var p = pickups[i];
                float ds = p.s - PlayerS;
                if (Mathf.Abs(ds) < 2f && Mathf.Abs(p.x - x) < 1.6f && Mathf.Abs(p.y - (y + 0.6f)) < 2.2f)
                {
                    Collect(p.type);
                    Destroy(p.t.gameObject);
                    pickups.RemoveAt(i);
                    continue;
                }
                if (ds < -10f) { Destroy(p.t.gameObject); pickups.RemoveAt(i); }
            }
        }

        void Collect(string type)
        {
            Sfx.I.Play("powerup", 0.9f);
            Fx.Confetti(world.WorldPos(x, 1.5f, 2f), 25);
            switch (type)
            {
                case "magnet": magnetT = 10f + 3f * Save.Upgrade("magnet"); Popup("MAGNES!", new Color(1f, 0.35f, 0.4f), 1.2f); break;
                case "shield": shieldT = 10f + 3f * Save.Upgrade("shield"); Popup("TARCZA!", new Color(0.4f, 0.9f, 1f), 1.2f); Sfx.I.Play("shield", 0.8f); break;
                case "x2": doubleT = 15f; Popup("MONETY x2!", new Color(1f, 0.85f, 0.2f), 1.2f); break;
                case "tesla": StartTesla(); break;
            }
        }

        // ================= drony i ptaki (lot Teslą) =================
        void UpdateFlyers(float dt)
        {
            if (teslaT > 1.5f && PlayerS + 170f > nextFlyerS)
            {
                int free = Random.Range(0, 3);
                int n = Random.value < 0.5f ? 1 : 2;
                var lanes = new List<int> { 0, 1, 2 };
                lanes.Remove(free);
                Shuffle(lanes);
                for (int i = 0; i < n; i++) SpawnFlyer(lanes[i], nextFlyerS, Random.value < 0.5f);
                for (int i = 0; i < 4; i++) AddCoin(nextFlyerS - 6f + i * 4f, World.LaneX(free), FlightH + 0.3f);
                nextFlyerS += Mathf.Max(28f, V * 0.75f);
            }
            float nearest = 999f;
            for (int i = flyers.Count - 1; i >= 0; i--)
            {
                var f = flyers[i];
                f.s += f.speed * dt;
                f.phase += dt;
                if (f.bird)
                {
                    float flap = Mathf.Sin(f.phase * 14f) * 40f;
                    if (f.anim.Length >= 2) { f.anim[0].localRotation = Quaternion.Euler(0, 0, flap); f.anim[1].localRotation = Quaternion.Euler(0, 0, -flap); }
                }
                else
                {
                    foreach (var r in f.anim) r.localRotation = Quaternion.Euler(0, f.phase * 2000f, 0);
                    f.y = FlightH + Mathf.Sin(f.phase * 2.5f) * 0.4f;
                }
                float ds = f.s - PlayerS;
                if (ds > 0) nearest = Mathf.Min(nearest, ds);
                if (!f.hit && teslaT > 0 && Mathf.Abs(ds) < 2.4f && Mathf.Abs(f.x - x) < 1.7f && Mathf.Abs(f.y - y) < 1.6f)
                {
                    f.hit = true;
                    Fx.Boom(f.t.position);
                    Sfx.I.Play(f.bird ? "bird" : "crash", 0.8f, f.bird ? 1f : 1.4f);
                    if (shieldT > 0) { Popup("TARCZA!", new Color(0.4f, 0.9f, 1f), 1f); Destroy(f.t.gameObject); flyers.RemoveAt(i); continue; }
                    Popup(f.bird ? "PTAK! KONIEC LOTU" : "DRON! KONIEC LOTU", new Color(1f, 0.5f, 0.3f), 1.2f);
                    EndTesla();
                    Destroy(f.t.gameObject); flyers.RemoveAt(i);
                    continue;
                }
                if (ds < -15f || teslaT <= 0)
                {
                    Destroy(f.t.gameObject); flyers.RemoveAt(i);
                }
            }
            Sfx.I.SetLoop("drone", teslaT > 0 && nearest < 60f ? 0.4f * (1f - nearest / 60f) : 0f);
            Sfx.I.SetLoop("tesla", teslaT > 0 ? 0.35f : 0f, 0.9f + V / 200f);
        }

        void SpawnFlyer(int lane, float s, bool bird)
        {
            var root = new GameObject(bird ? "Bird" : "Drone").transform;
            root.SetParent(objRoot, false);
            var anim = new List<Transform>();
            if (bird)
            {
                var bodyMat = Mats.Shared("bird", () => Mats.Lit(new Color(0.12f, 0.12f, 0.14f), 0, 0.3f));
                var b = Proc.Obj("B", Proc.SphereMesh(), bodyMat, root, Vector3.zero, null);
                b.transform.localScale = new Vector3(0.35f, 0.3f, 0.8f);
                var head = Proc.Obj("H", Proc.SphereMesh(), bodyMat, root, new Vector3(0, 0.1f, -0.45f), null);
                head.transform.localScale = Vector3.one * 0.22f;
                var beak = Proc.Obj("K", Proc.BoxMesh(new Vector3(0.06f, 0.06f, 0.2f)), Mats.Shared("beak", () => Mats.Lit(new Color(1f, 0.6f, 0.1f), 0, 0.4f)), root, new Vector3(0, 0.08f, -0.62f));
                for (int sd = -1; sd <= 1; sd += 2)
                {
                    var pivot = new GameObject("Wing").transform;
                    pivot.SetParent(root, false);
                    Proc.Obj("W", Proc.BoxMesh(new Vector3(1.1f, 0.04f, 0.45f)), bodyMat, pivot, new Vector3(sd * 0.6f, 0, 0));
                    anim.Add(pivot);
                }
                root.localScale = Vector3.one * 1.6f;
            }
            else
            {
                var dark = Mats.Shared("drone_body", () => Mats.Lit(new Color(0.15f, 0.15f, 0.17f), 0.6f, 0.7f));
                var led = Mats.Shared("drone_led", () => Mats.Emissive(Color.red, new Color(3f, 0.1f, 0.1f), 0.5f));
                Proc.Obj("Body", Proc.BoxMesh(new Vector3(0.7f, 0.22f, 0.7f)), dark, root, Vector3.zero);
                Proc.Obj("Led", Proc.BoxMesh(new Vector3(0.18f, 0.08f, 0.05f)), led, root, new Vector3(0, 0, -0.37f), null, false);
                for (int i = 0; i < 4; i++)
                {
                    var arm = new Vector3((i % 2 == 0 ? -1 : 1) * 0.65f, 0.05f, (i < 2 ? -1 : 1) * 0.65f);
                    Proc.Obj("Arm", Proc.BoxMesh(new Vector3(0.08f, 0.06f, 0.08f)), dark, root, arm * 0.5f, Quaternion.LookRotation(arm));
                    var rot = new GameObject("Rotor").transform;
                    rot.SetParent(root, false);
                    rot.localPosition = arm + Vector3.up * 0.1f;
                    Proc.Obj("Blade", Proc.BoxMesh(new Vector3(0.9f, 0.02f, 0.07f)), dark, rot, Vector3.zero, null, false);
                    anim.Add(rot);
                }
                root.localScale = Vector3.one * 1.7f;
            }
            flyers.Add(new Flyer { t = root, bird = bird, s = s, x = World.LaneX(lane), y = FlightH + (bird ? Random.Range(-0.3f, 0.5f) : 0f), speed = bird ? -14f : Random.Range(-2f, 4f), anim = anim.ToArray() });
        }

        // ================= samouczek =================
        void Tutorial()
        {
            if (tutorialStep >= 99) return;
            if (tutorialStep < 1 && runTime > 1.2f) { Popup("PRZESUŃ W LEWO / PRAWO = ZMIANA PASA", Color.white, 0.85f); tutorialStep = 1; }
            else if (tutorialStep < 2 && runTime > 6f) { Popup("PRZESUŃ W GÓRĘ = SKOK (NA DACH TIRA!)", Color.white, 0.85f); tutorialStep = 2; }
            else if (tutorialStep < 3 && sec == Sec.Convoy) { Popup("WJEDŹ NA LAWETĘ I LEĆ!", new Color(0.5f, 0.9f, 1f), 1f); tutorialStep = 3; }
            else if (tutorialStep < 4 && airTime > 1.5f) { Popup("IM DŁUŻEJ W POWIETRZU, TYM WIĘKSZY MNOŻNIK", new Color(0.6f, 0.85f, 1f), 0.85f); tutorialStep = 4; Save.D.tutorialDone = true; }
        }

        // ================= wygląd =================
        void UpdateVisuals(float dt)
        {
            traffic.Render(world);
            float steer = (World.LaneX(targetLane) - x) / World.LaneW;
            float roll = -steer * 5f;
            float pitch = onVeh != null && onVeh.kind == VKind.Carrier && y < Traffic.DeckH - 0.05f ? -12f : Mathf.Clamp(-vy * 0.8f, -10f, 10f);
            float yaw = steer * 9f + Mathf.Sign(world.curve) * driftAmount * 20f;
            var active = teslaT > 0 && teslaCar != null ? teslaCar : car;
            active.transform.position = world.WorldPos(x, y, 0);
            active.transform.rotation = Quaternion.identity;
            active.Animate(teslaT > 0 ? 0 : V, Mathf.Clamp(steer * 2f, -1, 1), roll, teslaT > 0 ? Mathf.Sin(runTime * 3f) * 2f : pitch, yaw, dt);
            if (teslaT > 0 && teslaCar != null)
            {
                // koła ustawione poziomo jak w latającym aucie
                teslaCar.HoverWheels();
            }
            bool shifted = Sfx.I.EngineTick(V, 1f, dt);
            if (shifted && runTime > 1f && car.CanFlame)
            {
                car.Backfire(12);
                Sfx.I.Play("backfire", 0.7f);
            }
            Fx.SetSpeedLines((V - 32f) / 30f + (teslaT > 0 ? 0.8f : 0f));
            car.SetHeadlights(Mathf.Lerp(1.2f, 3f, world.night));
            foreach (var c in coins)
            {
                float z = c.s - PlayerS;
                c.t.position = world.WorldPos(c.x, c.y, z);
                c.t.rotation = Quaternion.Euler(0, Time.time * 220f + c.s * 10f, 0);
            }
            foreach (var p in pickups)
            {
                p.t.position = world.WorldPos(p.x, p.y + Mathf.Sin(Time.time * 3f + p.s) * 0.2f, p.s - PlayerS);
                p.t.rotation = Quaternion.Euler(0, Time.time * 90f, 0);
                var glow = p.t.Find("Glow");
                if (glow != null && Camera.main != null) glow.rotation = Camera.main.transform.rotation;
            }
            foreach (var f in flyers)
            {
                world.Place(f.t, f.x, f.y, f.s - PlayerS, 0);
            }
        }

        public void EndRunCleanup()
        {
            running = false;
            Sfx.I.EngineOn(false);
            Sfx.I.StopLoops();
            Fx.SetSpeedLines(0);
            car.SetSmoke(false);
            if (teslaT > 0) EndTesla();
            Clear();
            traffic.Clear();
            world.curveTarget = 0; world.curve = 0;
        }
    }
}
