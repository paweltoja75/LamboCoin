using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace LamboCoin
{
    /// <summary>
    /// Punkt startowy gry: buduje kamerę, światło, post-processing, świat, garaż i interfejs,
    /// a potem przełącza stany: garaż (ekran startowy) → jazda → koniec przejazdu.
    /// </summary>
    public class Game : MonoBehaviour
    {
        public static Game I;
        World world;
        Traffic traffic;
        Run run;
        Garage garage;
        GarageUI garageUI;
        HUD hud;
        GameOverUI gameOver;
        Camera cam;
        float crashTimer = -1f;
        bool finalized = true;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Boot()
        {
            if (FindAnyObjectByType<Game>() == null) new GameObject("LamboCoin").AddComponent<Game>();
        }

        void Awake()
        {
            I = this;
            Application.targetFrameRate = 60;
            QualitySettings.vSyncCount = 0;
            Screen.sleepTimeout = SleepTimeout.NeverSleep;
            Screen.orientation = ScreenOrientation.Portrait;
            Save.Load();
            UIKit.LoadFonts();
            UIKit.EnsureEventSystem();

            gameObject.AddComponent<Sfx>();
            BuildCamera();
            var sun = BuildSun();
            BuildPostFx();

            world = new GameObject("World").AddComponent<World>();
            world.transform.SetParent(transform, false);
            world.SetupLighting(sun);
            world.Build();

            traffic = new GameObject("Traffic").AddComponent<Traffic>();
            traffic.transform.SetParent(transform, false);

            Fx.Init(transform);
            Fx.SpeedLines(cam.transform);

            run = new GameObject("Run").AddComponent<Run>();
            run.transform.SetParent(transform, false);
            run.world = world;
            run.traffic = traffic;
            run.Init();
            run.car = CarVisual.Build(Save.D.car, transform);
            run.teslaCar = CarVisual.Build("sedan_rs", transform, false);
            run.teslaCar.SetPaint(new Color(0.95f, 0.96f, 0.98f), 0.35f, 0.92f);
            run.teslaCar.gameObject.SetActive(false);
            run.car.gameObject.SetActive(false);
            run.OnPopup += (t, c, s) => hud.Popup(t, c, s);
            run.OnCrash += OnCrash;

            garage = new GameObject("Garage").AddComponent<Garage>();
            garage.transform.SetParent(transform, false);
            garage.Build();

            garageUI = gameObject.AddComponent<GarageUI>();
            garageUI.Build();
            garageUI.OnPlay = StartRun;

            hud = gameObject.AddComponent<HUD>();
            hud.Build();
            hud.OnGarage = () => { FinishRun(); ToGarage(); };

            gameOver = gameObject.AddComponent<GameOverUI>();
            gameOver.Build();
            gameOver.OnAgain = () => { FinishRun(); gameOver.Hide(); StartRun(); };
            gameOver.OnGarage = () => { FinishRun(); gameOver.Hide(); ToGarage(); };
            gameOver.OnContinue = Continue;

            ToGarage();
        }

        void BuildCamera()
        {
            var go = new GameObject("Camera");
            go.tag = "MainCamera";
            go.transform.SetParent(transform, false);
            cam = go.AddComponent<Camera>();
            cam.nearClipPlane = 0.2f;
            cam.farClipPlane = 700f;
            cam.fieldOfView = 60f;
            cam.clearFlags = CameraClearFlags.Skybox;
            go.AddComponent<AudioListener>();
            var data = cam.GetUniversalAdditionalCameraData();
            if (data != null)
            {
                data.renderPostProcessing = true;
                data.antialiasing = AntialiasingMode.None;
                data.renderShadows = true;
            }
            var rig = go.AddComponent<CameraRig>();
            rig.cam = cam;
        }

        Light BuildSun()
        {
            var go = new GameObject("Sun");
            go.transform.SetParent(transform, false);
            var l = go.AddComponent<Light>();
            l.type = LightType.Directional;
            l.shadows = LightShadows.Soft;
            l.shadowStrength = 0.85f;
            l.intensity = 1.2f;
            go.transform.rotation = Quaternion.Euler(30, 215, 0);
            RenderSettings.sun = l;
            return l;
        }

        void BuildPostFx()
        {
            var go = new GameObject("PostFX");
            go.transform.SetParent(transform, false);
            var vol = go.AddComponent<Volume>();
            vol.isGlobal = true;
            vol.priority = 10;
            var profile = ScriptableObject.CreateInstance<VolumeProfile>();
            var bloom = profile.Add<Bloom>(true);
            bloom.threshold.Override(0.95f);
            bloom.intensity.Override(0.9f);
            bloom.scatter.Override(0.72f);
            var tone = profile.Add<Tonemapping>(true);
            tone.mode.Override(TonemappingMode.ACES);
            var color = profile.Add<ColorAdjustments>(true);
            color.postExposure.Override(0.25f);
            color.contrast.Override(14f);
            color.saturation.Override(18f);
            var vig = profile.Add<Vignette>(true);
            vig.intensity.Override(0.28f);
            vig.smoothness.Override(0.45f);
            vol.sharedProfile = profile;
        }

        // ---------------- stany ----------------
        void ToGarage()
        {
            Time.timeScale = 1f;
            AudioListener.pause = false;
            run.EndRunCleanup();
            run.car.gameObject.SetActive(false);
            hud.Show(false);
            garage.SetActive(true);
            CameraRig.I.mode = CameraRig.Mode.Garage;
            garageUI.Show();
            garage.FocusCategory(null);
            CameraRig.I.SnapGarage();
            Sfx.I.Music("music_menu");
        }

        void StartRun()
        {
            Time.timeScale = 1f;
            AudioListener.pause = false;
            garageUI.Hide();
            garage.SetActive(false);
            // auto w grze = aktualnie wybrane auto gracza
            if (run.car.carId != Save.D.car)
            {
                Destroy(run.car.gameObject);
                run.car = CarVisual.Build(Save.D.car, transform);
            }
            CameraRig.I.SnapRun();
            hud.Show(true);
            finalized = false;
            crashTimer = -1f;
            run.Begin();
        }

        void OnCrash()
        {
            crashTimer = 1.3f;
            Time.timeScale = 0.35f;
            CameraRig.I.mode = CameraRig.Mode.Crash;
        }

        int ContinueCost()
        {
            if (run.revives >= 2) return -1;
            if (run.revives == 0 && Save.D.playSeconds < 3600f) return 0;
            return run.revives == 0 ? 300 : 800;
        }

        void Continue()
        {
            int cost = ContinueCost();
            if (cost < 0) return;
            if (cost > 0)
            {
                if (run.coinsF >= cost) run.coinsF -= cost;
                else if (Save.D.coins + (long)run.coinsF >= cost) { Save.D.coins -= cost - (long)run.coinsF; run.coinsF = 0; }
                else return;
            }
            gameOver.Hide();
            hud.Show(true);
            CameraRig.I.mode = CameraRig.Mode.Run;
            run.Revive();
        }

        /// <summary>Zapisuje wynik przejazdu: monety, rekordy, doświadczenie i poziomy (z nagrodą).</summary>
        void FinishRun()
        {
            if (finalized) return;
            finalized = true;
            var d = Save.D;
            long score = (long)(world.dist + run.style);
            d.coins += run.Coins;
            d.totalCoins += run.Coins;
            d.runs++;
            d.bestScore = System.Math.Max(d.bestScore, score);
            d.bestDistance = Mathf.Max(d.bestDistance, world.dist);
            d.bestAir = Mathf.Max(d.bestAir, run.bestAirRun);
            d.bestStyleMult = Mathf.Max(d.bestStyleMult, run.maxStyleMult);
            d.xp += Mathf.RoundToInt(world.dist / 6f + run.style / 12f);
            int gained = 0;
            while (d.xp >= Save.XpForLevel(d.level))
            {
                d.xp -= Save.XpForLevel(d.level);
                d.level++;
                gained++;
                d.coins += 250;
            }
            Save.Write();
            if (gained > 0) Sfx.I.Play("mult_up", 1f, 1.1f);
        }

        void Update()
        {
            if (crashTimer > 0)
            {
                crashTimer -= Time.unscaledDeltaTime;
                if (crashTimer <= 0)
                {
                    Time.timeScale = 1f;
                    hud.Show(false);
                    int cost = ContinueCost();
                    gameOver.Show(run, cost >= 0, Mathf.Max(0, cost));
                    Sfx.I.Music("music_menu");
                }
            }
            if (Input.GetKeyDown(KeyCode.Escape))
            {
                if (garageUI.Visible) return;
            }
        }

        void OnApplicationPause(bool paused)
        {
            if (paused && Save.D != null) Save.Write();
        }

        void OnApplicationQuit()
        {
            if (Save.D != null) Save.Write();
        }
    }
}
