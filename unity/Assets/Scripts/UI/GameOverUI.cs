using UnityEngine;
using UnityEngine.UI;

namespace LamboCoin
{
    /// <summary>Koniec przejazdu: wynik, monety, rekordy, poziom, druga szansa i zachęta do tuningu.</summary>
    public class GameOverUI : MonoBehaviour
    {
        Canvas canvas;
        Text title, stats, coinsBig, record, nudge, levelText;
        Button cont, again, garage;
        Image contBar;
        float contTimer;
        int contCost;
        public System.Action OnAgain, OnGarage, OnContinue;

        public void Build()
        {
            canvas = UIKit.MakeCanvas("GameOver", 30);
            var root = canvas.transform;
            var dim = UIKit.Panel(root, "Dim", Color.white, Proc.Gradient(new Color(0.02f, 0.02f, 0.05f, 0.55f), new Color(0.02f, 0.02f, 0.05f, 0.95f)));
            dim.type = Image.Type.Simple;
            dim.rectTransform.Place(0, 0, 1, 1);
            title = UIKit.Label(root, "WYPADEK!", 110, new Color(1f, 0.35f, 0.3f));
            title.rectTransform.At(0.5f, 1, 1000, 160, 0, -260);
            title.gameObject.AddComponent<Outline>().effectColor = new Color(0, 0, 0, 0.8f);
            record = UIKit.Label(root, "", 48, UIKit.Gold);
            record.rectTransform.At(0.5f, 1, 1000, 70, 0, -360);
            record.gameObject.AddComponent<Pulse>().amount = 0.05f;

            var card = UIKit.Panel(root, "Card", new Color(0.07f, 0.08f, 0.13f, 0.95f));
            card.rectTransform.At(0.5f, 0.5f, 940, 760, 0, 160);
            coinsBig = UIKit.Label(card.transform, "", 92, UIKit.Gold);
            coinsBig.rectTransform.Place(0, 0.78f, 1, 0.98f);
            stats = UIKit.Label(card.transform, "", 38, Color.white, TextAnchor.UpperLeft, false);
            stats.rectTransform.Place(0.08f, 0.2f, 0.92f, 0.78f);
            levelText = UIKit.Label(card.transform, "", 36, UIKit.Accent, TextAnchor.MiddleCenter, false);
            levelText.rectTransform.Place(0.05f, 0.03f, 0.95f, 0.2f);

            nudge = UIKit.Label(root, "", 36, new Color(0.85f, 0.95f, 1f), TextAnchor.MiddleCenter, false);
            nudge.rectTransform.At(0.5f, 0.5f, 980, 110, 0, -290);

            cont = UIKit.Button(root, "KONTYNUUJ", new Color(1f, 0.6f, 0.05f), Color.white, 50, () => OnContinue?.Invoke(), "Continue");
            ((RectTransform)cont.transform).At(0.5f, 0, 860, 150, 0, 560);
            var cb = UIKit.Panel(cont.transform, "Bar", new Color(1, 1, 1, 0.35f), null, false);
            cb.rectTransform.Place(0.04f, 0.06f, 0.96f, 0.14f);
            contBar = cb;
            again = UIKit.Button(root, "JESZCZE RAZ!", new Color(0.25f, 0.85f, 0.2f), Color.white, 60, () => OnAgain?.Invoke(), "Again");
            ((RectTransform)again.transform).At(0.5f, 0, 860, 170, 0, 370);
            garage = UIKit.Button(root, "GARAŻ I TUNING", new Color(0.2f, 0.5f, 1f), Color.white, 48, () => OnGarage?.Invoke(), "Garage");
            ((RectTransform)garage.transform).At(0.5f, 0, 860, 140, 0, 200);
            canvas.gameObject.SetActive(false);
        }

        public void Show(Run run, bool canContinue, int cost)
        {
            canvas.gameObject.SetActive(true);
            contCost = cost;
            contTimer = 6f;
            cont.gameObject.SetActive(canContinue);
            UIKit.SetText(cont, cost == 0 ? "DRUGA SZANSA – ZA DARMO!" : $"KONTYNUUJ ZA {UIKit.Fmt(cost)} B");
            cont.interactable = cost == 0 || Save.D.coins + run.Coins >= cost;
            Fill(run, false, 0);
        }

        public void Fill(Run run, bool final, int levelsGained)
        {
            var d = Save.D;
            long score = (long)(run.world.dist + run.style);
            bool newBest = score > d.bestScore;
            record.text = newBest ? "NOWY REKORD!" : $"Rekord: {UIKit.Fmt(d.bestScore)}";
            coinsBig.text = $"+{UIKit.Fmt(run.Coins)} B";
            stats.text =
                $"Wynik: <color=#FFFFFF>{UIKit.Fmt(score)}</color>\n" +
                $"Dystans: {run.world.dist:0} m\n" +
                $"Punkty stylu: {run.style:0}\n" +
                $"Najwyższy mnożnik stylu: <color=#FF77DD>x{run.maxStyleMult}</color>\n" +
                $"Najdłuższy lot: <color=#66CCFF>{run.bestAirRun:0.0} s</color>" + (run.bestAirRun > d.bestAir ? "  <color=#FFC933>REKORD!</color>" : "") + "\n" +
                (Save.EarlyBoost > 1.05f ? $"<color=#FFA033>Bonus startowy x{Save.EarlyBoost:0.0} wliczony</color>" : "");
            levelText.text = levelsGained > 0 ? $"AWANS! POZIOM {d.level}  (+{levelsGained * 250} B nagrody)" : $"Poziom {d.level} – {d.xp}/{Save.XpForLevel(d.level)} XP";
            var cheap = Catalog.CheapestNotOwned();
            long total = d.coins + (final ? 0 : run.Coins);
            if (cheap != null)
                nudge.text = total >= cheap.price ? $"Stać cię na: <color=#FFC933>{cheap.name}</color> ({Catalog.CatNames[cheap.cat]}) – wpadnij do garażu!"
                    : $"Do <color=#FFC933>{cheap.name}</color> brakuje {UIKit.Fmt(cheap.price - total)} B";
            else nudge.text = "";
        }

        public void Hide() { canvas.gameObject.SetActive(false); }

        void Update()
        {
            if (!canvas.gameObject.activeSelf || !cont.gameObject.activeSelf) return;
            contTimer -= Time.unscaledDeltaTime;
            contBar.rectTransform.anchorMax = new Vector2(Mathf.Lerp(0.04f, 0.96f, Mathf.Clamp01(contTimer / 6f)), 0.14f);
            if (contTimer <= 0) cont.gameObject.SetActive(false);
        }
    }
}
