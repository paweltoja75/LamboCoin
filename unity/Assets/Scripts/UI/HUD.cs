using System.Collections.Generic;
using UnityEngine;
using UnityEngine.UI;

namespace LamboCoin
{
    /// <summary>Licznik w trakcie jazdy: monety, mnożnik stylu, licznik lotu, power-upy, napisy, pauza.</summary>
    public class HUD : MonoBehaviour
    {
        Canvas canvas;
        Text coins, coinValue, distText, speedText, styleMult, airText, airMult, pupText;
        Image styleFill, airRing;
        RectTransform airPanel, popupRoot, styleBadge;
        GameObject pausePanel;
        Button pauseBtn;
        class Pop { public Text t; public float life, max; public RectTransform r; public float y0; }
        readonly List<Pop> pops = new List<Pop>();
        int lastMult = 1;
        float multPunch;
        public System.Action OnGarage;

        public void Build()
        {
            canvas = UIKit.MakeCanvas("HUD", 20);
            var root = canvas.transform;
            var top = UIKit.Panel(root, "Top", Color.white, Proc.Gradient(new Color(0, 0, 0, 0.65f), new Color(0, 0, 0, 0f)), false);
            top.type = Image.Type.Simple;
            top.rectTransform.Place(0, 1, 1, 1, 0, -260, 0, 0);

            var pill = UIKit.Panel(root, "Coins", UIKit.Dark, null, false);
            pill.rectTransform.At(0, 1, 380, 100, 220, -90);
            var ci = UIKit.CoinIcon(pill.transform, 74);
            ci.rectTransform.At(0, 0.5f, 74, 74, 54, 0);
            coins = UIKit.Label(pill.transform, "0", 54, UIKit.Gold, TextAnchor.MiddleLeft);
            coins.rectTransform.Place(0, 0, 1, 1, 104, 0, 10, 0);
            coinValue = UIKit.Label(root, "", 30, new Color(1f, 0.9f, 0.6f), TextAnchor.MiddleLeft, false);
            coinValue.rectTransform.At(0, 1, 400, 44, 230, -165);

            distText = UIKit.Label(root, "0 m", 46, Color.white, TextAnchor.MiddleRight);
            distText.rectTransform.At(1, 1, 380, 64, -300, -72);
            speedText = UIKit.Label(root, "0 km/h", 34, new Color(0.75f, 0.9f, 1f), TextAnchor.MiddleRight, false);
            speedText.rectTransform.At(1, 1, 380, 50, -300, -128);

            pauseBtn = UIKit.Button(root, "II", UIKit.Dark, Color.white, 46, TogglePause, "Pause");
            ((RectTransform)pauseBtn.transform).At(1, 1, 96, 96, -70, -90);

            // mnożnik stylu
            var sb = UIKit.Panel(root, "Style", new Color(0.12f, 0.03f, 0.12f, 0.85f), null, false);
            styleBadge = sb.rectTransform;
            styleBadge.At(0.5f, 1, 330, 120, 0, -260);
            var sl = UIKit.Label(sb.transform, "STYL", 26, new Color(1f, 0.6f, 0.9f));
            sl.rectTransform.Place(0, 0.62f, 1, 1, 0, 0, 0, 6);
            styleMult = UIKit.Label(sb.transform, "x1", 60, Color.white);
            styleMult.rectTransform.Place(0, 0.2f, 1, 0.8f);
            var sfb = UIKit.Panel(sb.transform, "Bar", new Color(1, 1, 1, 0.12f), null, false);
            sfb.rectTransform.Place(0.08f, 0.08f, 0.92f, 0.18f);
            styleFill = UIKit.Panel(sfb.transform, "Fill", UIKit.Pink, null, false);
            styleFill.rectTransform.Place(0, 0, 0.1f, 1);

            // licznik lotu
            var ap = UIKit.Panel(root, "Air", new Color(0.02f, 0.08f, 0.16f, 0.82f), null, false);
            airPanel = ap.rectTransform;
            airPanel.At(0.5f, 0.5f, 560, 170, 0, 420);
            airText = UIKit.Label(ap.transform, "", 44, Color.white);
            airText.rectTransform.Place(0, 0.45f, 0.7f, 1, 20, 0, 0, 8);
            var air2 = UIKit.Label(ap.transform, "", 30, new Color(0.7f, 0.9f, 1f), TextAnchor.MiddleCenter, false);
            air2.name = "AirPts";
            air2.rectTransform.Place(0, 0.05f, 0.7f, 0.45f, 20, 0, 0, 0);
            airMult = UIKit.Label(ap.transform, "x1", 70, UIKit.Cyan);
            airMult.rectTransform.Place(0.68f, 0, 1, 1, 0, 0, 16, 0);
            var ringBg = UIKit.Panel(ap.transform, "RingBg", new Color(1, 1, 1, 0.12f), null, false);
            ringBg.rectTransform.Place(0.04f, 0.0f, 0.96f, 0.06f);
            airRing = UIKit.Panel(ringBg.transform, "Ring", UIKit.Cyan, null, false);
            airRing.rectTransform.Place(0, 0, 0.1f, 1);
            airPanel.gameObject.SetActive(false);

            pupText = UIKit.Label(root, "", 32, Color.white, TextAnchor.LowerLeft, false);
            pupText.rectTransform.At(0, 0, 600, 200, 330, 150);

            popupRoot = UIKit.Rect("Popups", root);
            popupRoot.Place(0, 0, 1, 1);

            // pauza
            var dim = UIKit.Panel(root, "PausePanel", new Color(0, 0, 0, 0.72f));
            dim.rectTransform.Place(0, 0, 1, 1);
            pausePanel = dim.gameObject;
            var t = UIKit.Label(dim.transform, "PAUZA", 100, Color.white);
            t.rectTransform.At(0.5f, 0.68f, 900, 160);
            var resume = UIKit.Button(dim.transform, "JEDŹ DALEJ", new Color(0.25f, 0.85f, 0.2f), Color.white, 54, TogglePause, "Resume");
            ((RectTransform)resume.transform).At(0.5f, 0.5f, 640, 150, 0, 40);
            var gar = UIKit.Button(dim.transform, "GARAŻ", new Color(0.2f, 0.5f, 1f), Color.white, 50, () => { TogglePause(); OnGarage?.Invoke(); }, "Garage");
            ((RectTransform)gar.transform).At(0.5f, 0.5f, 640, 130, 0, -140);
            pausePanel.SetActive(false);
            canvas.gameObject.SetActive(false);
        }

        public void Show(bool on)
        {
            canvas.gameObject.SetActive(on);
            pausePanel.SetActive(false);
            foreach (var p in pops) Destroy(p.t.gameObject);
            pops.Clear();
            lastMult = 1;
        }

        void TogglePause()
        {
            var run = Run.I;
            if (run == null || run.crashed) return;
            run.paused = !run.paused;
            pausePanel.SetActive(run.paused);
            Time.timeScale = run.paused ? 0f : 1f;
            AudioListener.pause = run.paused;
        }

        public void Popup(string text, Color c, float size)
        {
            var t = UIKit.Label(popupRoot, text, Mathf.RoundToInt(52 * size), c);
            var o = t.gameObject.AddComponent<Outline>();
            o.effectColor = new Color(0, 0, 0, 0.7f); o.effectDistance = new Vector2(3, -3);
            float y0 = 150 + pops.Count % 4 * 90;
            t.rectTransform.At(0.5f, 0.5f, 1000, 120, 0, y0);
            pops.Add(new Pop { t = t, life = 0, max = 1.6f, r = t.rectTransform, y0 = y0 });
            if (pops.Count > 6) { Destroy(pops[0].t.gameObject); pops.RemoveAt(0); }
        }

        void Update()
        {
            if (!canvas.gameObject.activeSelf) return;
            var run = Run.I;
            if (run == null) return;
            coins.text = UIKit.Fmt(run.Coins);
            coinValue.text = $"{run.CoinValue():0.#} B za monetę";
            distText.text = $"{run.world.dist:0} m";
            speedText.text = $"{run.V * 3.6f * 1.25f:0} km/h";
            styleMult.text = "x" + run.StyleMult;
            float prev = run.PrevStyleStep, next = run.NextStyleStep;
            float k = next > prev ? Mathf.Clamp01((run.style - prev) / (next - prev)) : 1f;
            styleFill.rectTransform.anchorMax = new Vector2(Mathf.Max(0.02f, k), 1);
            if (run.StyleMult != lastMult) { multPunch = 1f; lastMult = run.StyleMult; }
            multPunch = Mathf.MoveTowards(multPunch, 0, Time.unscaledDeltaTime * 2.5f);
            float sc = 1f + multPunch * 0.35f;
            styleBadge.localScale = new Vector3(sc, sc, 1);

            bool air = run.airTime > 0.25f;
            airPanel.gameObject.SetActive(air);
            if (air)
            {
                int tier = Run.AirTier(run.airTime);
                airText.text = run.teslaT > 0 ? $"LOT  {run.airTime:0.0} s" : $"W POWIETRZU  {run.airTime:0.0} s";
                airPanel.Find("AirPts").GetComponent<Text>().text = $"+{run.airPoints:0} pkt stylu";
                airMult.text = "x" + tier;
                float into = (run.airTime % 5f) / 5f;
                if (tier >= 30) into = 1f;
                airRing.rectTransform.anchorMax = new Vector2(Mathf.Max(0.02f, into), 1);
                float pulse = 1f + Mathf.Sin(Time.time * 10f) * 0.03f * Mathf.Min(tier, 10) / 3f;
                airPanel.localScale = new Vector3(pulse, pulse, 1);
            }

            var sb = new System.Text.StringBuilder();
            if (run.teslaT > 0) sb.AppendLine($"<color=#CFE8FF>TESLA {run.teslaT:0.0} s</color>");
            if (run.shieldT > 0) sb.AppendLine($"<color=#66DDFF>TARCZA {run.shieldT:0.0} s</color>");
            if (run.magnetT > 0) sb.AppendLine($"<color=#FF6677>MAGNES {run.magnetT:0.0} s</color>");
            if (run.doubleT > 0) sb.AppendLine($"<color=#FFD24D>MONETY x2 {run.doubleT:0.0} s</color>");
            if (run.driftAmount > 0.35f) sb.AppendLine($"<color=#FF77DD>DRIFT {run.driftTime:0.0} s</color>");
            pupText.text = sb.ToString();

            for (int i = pops.Count - 1; i >= 0; i--)
            {
                var p = pops[i];
                p.life += Time.unscaledDeltaTime;
                float a = p.life / p.max;
                float s = a < 0.12f ? Mathf.Lerp(0.4f, 1.15f, a / 0.12f) : Mathf.Lerp(1.15f, 1f, Mathf.Clamp01((a - 0.12f) * 4f));
                p.r.localScale = new Vector3(s, s, 1);
                p.r.anchoredPosition = new Vector2(0, p.y0 + a * 120f);
                var c = p.t.color; c.a = a > 0.7f ? Mathf.Lerp(1, 0, (a - 0.7f) / 0.3f) : 1f; p.t.color = c;
                if (p.life >= p.max) { Destroy(p.t.gameObject); pops.RemoveAt(i); }
            }
        }
    }
}
