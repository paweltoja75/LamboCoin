using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.UI;

namespace LamboCoin
{
    /// <summary>
    /// Ekran startowy = garaż: monety i poziom, wybór auta, kategorie tuningu z kartami części
    /// (przymierzanie na żywo przed zakupem), "GAZ!" z płomieniami, podpowiedzi o mechanikach, JEDŹ!.
    /// </summary>
    public class GarageUI : MonoBehaviour
    {
        Canvas canvas;
        Text coinsText, levelText, carName, carInfo, boostText, tipText, actionHint;
        Image xpFill;
        RectTransform tabsContent, cardsContent, boostBanner, tipCard;
        Button actionBtn, playBtn, prevCar, nextCar;
        string cat = "paint";
        string selected;
        int carIndex;
        readonly List<Button> tabButtons = new List<Button>();
        float tipTimer;
        int tipIndex;
        GameObject dailyPanel, settingsPanel;
        Vector2 lastDrag;
        bool dragging;
        public Action OnPlay;

        static readonly string[] Tips =
        {
            "LAWETY: wjedź na rampę z każdą prędkością – im szybciej jedziesz, tym dalej lecisz!",
            "Z lawety skacz po DACHACH TIRÓW. Dopóki nie dotkniesz asfaltu, licznik lotu rośnie.",
            "Co 5 s w powietrzu mnożnik lotu rośnie: x2, x3, x5, x10, x20 aż do x30!",
            "Punkty stylu podnoszą MNOŻNIK STYLU – mnoży on WSZYSTKIE monety w przejeździe.",
            "ZAKRĘTY: auto samo wchodzi w drift. Zmiana pasa w drifcie = DRIFT SWING.",
            "LATAJĄCA TESLA: łap kulę z Teslą, leć nad korkiem i omijaj drony i ptaki.",
            "Auta zmieniają pasy – patrz na kierunkowskazy! Mijanka na styk daje styl.",
            "Przesuń w górę, żeby wskoczyć prosto z drogi na dach tira.",
            "Wydech wyścigowy i Tytan V12 strzelają ogniem przy każdej zmianie biegu.",
        };

        public void Build()
        {
            canvas = UIKit.MakeCanvas("GarageUI", 10);
            var root = canvas.transform;

            // górny pasek
            var top = UIKit.Panel(root, "TopBar", Color.white, Proc.Gradient(new Color(0, 0, 0, 0.75f), new Color(0, 0, 0, 0f)), false);
            top.type = Image.Type.Simple;
            top.rectTransform.Place(0, 1, 1, 1, 0, -170, 0, 0);

            var coinPill = UIKit.Panel(root, "CoinPill", UIKit.Dark);
            coinPill.rectTransform.At(0, 1, 360, 96, 210, -80);
            var ci = UIKit.CoinIcon(coinPill.transform, 70);
            ci.rectTransform.At(0, 0.5f, 70, 70, 52, 0);
            coinsText = UIKit.Label(coinPill.transform, "0", 50, UIKit.Gold, TextAnchor.MiddleLeft);
            coinsText.rectTransform.Place(0, 0, 1, 1, 100, 0, 16, 0);

            var lvl = UIKit.Panel(root, "Level", UIKit.Dark);
            lvl.rectTransform.At(1, 1, 300, 96, -330, -80);
            levelText = UIKit.Label(lvl.transform, "POZIOM 1", 36, Color.white);
            levelText.rectTransform.Place(0, 0.3f, 1, 1, 0, 0, 0, 4);
            var xpBg = UIKit.Panel(lvl.transform, "XpBg", new Color(1, 1, 1, 0.12f), null, false);
            xpBg.rectTransform.Place(0.08f, 0.14f, 0.92f, 0.3f);
            xpFill = UIKit.Panel(xpBg.transform, "XpFill", UIKit.Accent, null, false);
            xpFill.rectTransform.Place(0, 0, 0.5f, 1);

            var gear = UIKit.Button(root, "•••", UIKit.Dark, Color.white, 60, ToggleSettings, "Settings");
            gear.GetComponentInChildren<Text>().font = UIKit.Body;
            ((RectTransform)gear.transform).At(1, 1, 96, 96, -80, -80);

            // logo
            var logo = UIKit.Label(root, "LAMBO<color=#FFC933>COIN</color>", 104, new Color(0.45f, 1f, 0.35f));
            logo.rectTransform.At(0.5f, 1, 1000, 140, 0, -225);
            var outline = logo.gameObject.AddComponent<Outline>();
            outline.effectColor = new Color(0, 0, 0, 0.8f); outline.effectDistance = new Vector2(4, -4);

            carName = UIKit.Label(root, "", 58, Color.white);
            carName.rectTransform.At(0.5f, 1, 700, 80, 0, -330);
            carInfo = UIKit.Label(root, "", 32, new Color(0.8f, 0.85f, 0.9f), TextAnchor.MiddleCenter, false);
            carInfo.rectTransform.At(0.5f, 1, 800, 50, 0, -385);
            prevCar = UIKit.Button(root, "◀", UIKit.Dark, Color.white, 54, () => SwitchCar(-1), "PrevCar");
            prevCar.GetComponentInChildren<Text>().font = UIKit.Body;
            ((RectTransform)prevCar.transform).At(0, 1, 110, 110, 90, -350);
            nextCar = UIKit.Button(root, "▶", UIKit.Dark, Color.white, 54, () => SwitchCar(1), "NextCar");
            nextCar.GetComponentInChildren<Text>().font = UIKit.Body;
            ((RectTransform)nextCar.transform).At(1, 1, 110, 110, -90, -350);

            // bonus pierwszej godziny
            var bb = UIKit.Panel(root, "Boost", new Color(1f, 0.55f, 0.05f, 0.92f));
            boostBanner = bb.rectTransform;
            boostBanner.At(0.5f, 1, 860, 70, 0, -460);
            boostText = UIKit.Label(bb.transform, "", 34, Color.white);
            boostBanner.gameObject.AddComponent<Pulse>().amount = 0.02f;

            // przycisk GAZ!
            var rev = UIKit.Button(root, "GAZ!", new Color(0.85f, 0.1f, 0.05f, 0.95f), Color.white, 40, () => { Garage.I.Rev(); }, "Rev");
            ((RectTransform)rev.transform).At(1, 0.5f, 170, 170, -110, 120);
            rev.GetComponent<Image>().sprite = Proc.Circle();
            rev.GetComponent<Image>().type = Image.Type.Simple;

            // podpowiedzi (karuzela)
            var tc = UIKit.Panel(root, "Tip", new Color(0.05f, 0.06f, 0.1f, 0.78f));
            tipCard = tc.rectTransform;
            tipCard.At(0.5f, 0, 980, 150, 0, 790);
            var tipBtn = tc.gameObject.AddComponent<Button>();
            tipBtn.onClick.AddListener(() => { tipIndex++; tipTimer = 0; ShowTip(); });
            var tipHead = UIKit.Label(tc.transform, "JAK GRAĆ", 28, UIKit.Cyan, TextAnchor.UpperLeft);
            tipHead.rectTransform.Place(0, 0, 1, 1, 30, 0, 30, 14);
            tipText = UIKit.Label(tc.transform, "", 32, Color.white, TextAnchor.MiddleLeft, false);
            tipText.rectTransform.Place(0, 0, 1, 1, 30, 8, 30, 46);

            // dolny panel
            var bottom = UIKit.Panel(root, "Bottom", new Color(0.03f, 0.035f, 0.06f, 0.94f));
            bottom.rectTransform.Place(0, 0, 1, 0, 0, 0, 0, -700);
            bottom.sprite = Proc.Gradient(new Color(0.03f, 0.035f, 0.06f, 0.96f), new Color(0.01f, 0.01f, 0.02f, 1f));
            bottom.type = Image.Type.Simple;

            tabsContent = UIKit.HScroll(bottom.transform, "Tabs", 14, out _);
            ((RectTransform)tabsContent.parent).Place(0, 1, 1, 1, 0, -118, 0, 18);
            foreach (var c in Catalog.Categories)
            {
                string cc = c;
                var b = UIKit.Button(tabsContent, Catalog.CatNames[c], UIKit.Card, Color.white, 32, () => SelectCategory(cc), "Tab_" + c);
                UIKit.Sized(b, Catalog.CatNames[c].Length * 22 + 70);
                tabButtons.Add(b);
            }

            cardsContent = UIKit.HScroll(bottom.transform, "Cards", 18, out _);
            ((RectTransform)cardsContent.parent).Place(0, 1, 1, 1, 0, -420, 0, 130);

            actionHint = UIKit.Label(bottom.transform, "", 30, new Color(0.8f, 0.85f, 0.9f), TextAnchor.MiddleCenter, false);
            actionHint.rectTransform.Place(0, 1, 1, 1, 30, -470, 30, 422);

            actionBtn = UIKit.Button(bottom.transform, "ZAŁÓŻ", new Color(0.2f, 0.5f, 1f), Color.white, 42, OnAction, "Action");
            ((RectTransform)actionBtn.transform).Place(0, 0, 0.42f, 0, 30, 40, 10, -170);

            var playWrap = UIKit.Rect("PlayWrap", bottom.transform);
            playWrap.Place(0.42f, 0, 1, 0, 10, 30, 30, -180);
            playWrap.gameObject.AddComponent<Pulse>().amount = 0.025f;
            playBtn = UIKit.Button(playWrap, "JEDŹ!", new Color(0.25f, 0.85f, 0.2f), Color.white, 74, () => OnPlay?.Invoke(), "Play");
            ((RectTransform)playBtn.transform).Place(0, 0, 1, 1);
            playBtn.GetComponentInChildren<Text>().gameObject.AddComponent<Outline>().effectColor = new Color(0, 0.2f, 0, 0.6f);

            BuildDaily(root);
            BuildSettings(root);
            canvas.gameObject.SetActive(false);
        }

        // ---------------- otwieranie ----------------
        public void Show()
        {
            canvas.gameObject.SetActive(true);
            Save.Preview.Clear();
            carIndex = Catalog.Cars.FindIndex(c => c.id == Save.D.car);
            if (carIndex < 0) carIndex = 0;
            Garage.I.ShowCar(Save.D.car);
            SelectCategory(cat);
            Refresh();
            ShowTip();
            CheckDaily();
        }

        public void Hide()
        {
            Save.Preview.Clear();
            canvas.gameObject.SetActive(false);
        }

        public bool Visible => canvas != null && canvas.gameObject.activeSelf;

        void Refresh()
        {
            var d = Save.D;
            coinsText.text = UIKit.Fmt(d.coins);
            levelText.text = "POZIOM " + d.level;
            float xp = Mathf.Clamp01(d.xp / (float)Save.XpForLevel(d.level));
            xpFill.rectTransform.anchorMax = new Vector2(Mathf.Max(0.02f, xp), 1);
            var shown = Catalog.Cars[carIndex];
            bool own = d.ownedCars.Contains(shown.id);
            carName.text = shown.name.ToUpper();
            carInfo.text = $"KLASA {shown.cls}  •  {shown.topSpeed:0} km/h" + (shown.coinBonus > 0 ? $"  •  +{shown.coinBonus * 100:0}% monet" : "") + (own ? "" : "  •  <color=#FFC933>NIEKUPIONE</color>");
            float boost = Save.EarlyBoost;
            boostBanner.gameObject.SetActive(boost > 1.05f);
            if (boost > 1.05f)
            {
                int minLeft = Mathf.CeilToInt((3600f - d.playSeconds) / 60f);
                boostText.text = $"BONUS STARTOWY: MONETY x{boost:0.0}  •  jeszcze {minLeft} min";
            }
            for (int i = 0; i < tabButtons.Count; i++)
                tabButtons[i].GetComponent<Image>().color = Catalog.Categories[i] == cat ? new Color(0.25f, 0.85f, 0.2f) : UIKit.Card;
            RefreshAction();
        }

        // ---------------- auta ----------------
        void SwitchCar(int dir)
        {
            carIndex = (carIndex + dir + Catalog.Cars.Count) % Catalog.Cars.Count;
            var c = Catalog.Cars[carIndex];
            Save.Preview.Clear();
            if (Save.D.ownedCars.Contains(c.id)) { Save.D.car = c.id; Save.Write(); }
            Garage.I.ShowCar(c.id);
            Garage.I.FocusCategory(null);
            selected = null;
            BuildCards();
            Refresh();
        }

        // ---------------- kategorie i karty ----------------
        void SelectCategory(string c)
        {
            cat = c;
            selected = null;
            Save.Preview.Clear();
            Garage.I.ShowCar(Catalog.Cars[carIndex].id);
            Garage.I.FocusCategory(c);
            BuildCards();
            Refresh();
        }

        void BuildCards()
        {
            for (int i = cardsContent.childCount - 1; i >= 0; i--) Destroy(cardsContent.GetChild(i).gameObject);
            if (cat == "upgrades")
            {
                foreach (var u in Catalog.Upgrades) UpgradeCard(u);
                return;
            }
            foreach (var it in Catalog.InCat(cat)) ItemCard(it);
        }

        void ItemCard(TuneItem it)
        {
            bool own = Save.Owns(it.cat, it.id);
            bool equipped = Save.EquippedReal(it.cat) == it.id;
            bool locked = it.level > Save.D.level;
            bool sel = selected == it.id;
            var card = UIKit.Button(cardsContent, null, sel ? new Color(0.18f, 0.3f, 0.2f, 0.98f) : UIKit.Card, Color.white, 30, () => SelectItem(it), "Card");
            UIKit.Sized(card, 250);
            var tr = card.transform;
            // podgląd koloru / ikonka
            var sw = UIKit.Panel(tr, "Swatch", it.cat == "paint" || it.cat == "rims" || it.cat == "lights" ? it.color : new Color(0.2f, 0.22f, 0.28f), null, false);
            sw.rectTransform.Place(0.1f, 0.52f, 0.9f, 0.92f);
            if (it.cat == "paint" || it.cat == "rims" || it.cat == "lights") { sw.sprite = Proc.Circle(); sw.type = Image.Type.Simple; sw.preserveAspect = true; }
            else
            {
                var ic = UIKit.Label(sw.transform, Icon(it), 44, new Color(0.85f, 0.9f, 1f));
                ic.font = UIKit.Body;
            }
            var nm = UIKit.Label(tr, it.name, 28, Color.white, TextAnchor.MiddleCenter, false);
            nm.rectTransform.Place(0.04f, 0.26f, 0.96f, 0.52f);
            string status = equipped ? "<color=#66FF66>ZAŁOŻONE</color>" : own ? "<color=#9AD7FF>POSIADANE</color>" : locked ? $"<color=#FF8866>POZIOM {it.level}</color>" : $"<color=#FFC933>{UIKit.Fmt(it.price)} B</color>";
            var st = UIKit.Label(tr, status, 30, Color.white);
            st.rectTransform.Place(0, 0.04f, 1, 0.28f);
            if (sel)
            {
                var o = card.gameObject.AddComponent<Outline>();
                o.effectColor = UIKit.Accent; o.effectDistance = new Vector2(4, -4);
            }
        }

        static string Icon(TuneItem it)
        {
            switch (it.cat)
            {
                case "front": return it.id == "stock" ? "—" : "▼";
                case "hood": return it.id == "stock" ? "—" : "▲";
                case "rear": return it.id == "stock" ? "—" : "|||";
                case "exhaust": return it.id == "stock" ? "o o" : it.id == "titan" ? "V12" : "OO";
                case "spoiler": return it.id == "stock" ? "—" : "▲▲";
                case "decal": return it.id == "none" ? "—" : it.id == "number" ? "7" : it.id == "bitcoin" ? "B" : "≈";
            }
            return "";
        }

        void UpgradeCard(UpgradeDef u)
        {
            int lvl = Save.Upgrade(u.id);
            bool sel = selected == u.id;
            var card = UIKit.Button(cardsContent, null, sel ? new Color(0.18f, 0.3f, 0.2f, 0.98f) : UIKit.Card, Color.white, 30, () => { selected = u.id; BuildCards(); RefreshAction(); }, "Up");
            UIKit.Sized(card, 300);
            var tr = card.transform;
            var nm = UIKit.Label(tr, u.name.ToUpper(), 32, Color.white);
            nm.rectTransform.Place(0.04f, 0.68f, 0.96f, 0.94f);
            var ds = UIKit.Label(tr, u.desc, 24, new Color(0.8f, 0.85f, 0.9f), TextAnchor.MiddleCenter, false);
            ds.rectTransform.Place(0.04f, 0.46f, 0.96f, 0.7f);
            for (int i = 0; i < 5; i++)
            {
                var pip = UIKit.Panel(tr, "Pip", i < lvl ? UIKit.Accent : new Color(1, 1, 1, 0.15f), null, false);
                pip.rectTransform.Place(0.1f + i * 0.165f, 0.3f, 0.1f + i * 0.165f + 0.13f, 0.4f);
            }
            string status = lvl >= 5 ? "<color=#66FF66>MAKS</color>" : $"<color=#FFC933>{UIKit.Fmt(u.prices[lvl])} B</color>";
            var st = UIKit.Label(tr, status, 30, Color.white);
            st.rectTransform.Place(0, 0.04f, 1, 0.28f);
        }

        void SelectItem(TuneItem it)
        {
            selected = it.id;
            Save.Preview.Clear();
            Save.Preview[it.cat] = it.id;
            Garage.I.ShowCar(Catalog.Cars[carIndex].id);
            Sfx.I.Play("ui_equip", 0.5f);
            if (it.cat == "exhaust") Garage.I.Rev();
            BuildCards();
            RefreshAction();
        }

        void RefreshAction()
        {
            var d = Save.D;
            var shown = Catalog.Cars[carIndex];
            bool carOwned = d.ownedCars.Contains(shown.id);
            actionBtn.gameObject.SetActive(true);
            actionBtn.interactable = true;
            playBtn.interactable = true;
            if (!carOwned)
            {
                bool lvlOk = d.level >= shown.keysLevel;
                UIKit.SetText(actionBtn, lvlOk ? $"KUP {UIKit.Fmt(shown.price)}" : $"POZIOM {shown.keysLevel}");
                actionBtn.interactable = lvlOk && d.coins >= shown.price;
                actionHint.text = lvlOk ? (d.coins >= shown.price ? "Kup to auto i jedź nim!" : $"Brakuje {UIKit.Fmt(shown.price - d.coins)} monet") : $"Auto odblokujesz na poziomie {shown.keysLevel}";
                return;
            }
            if (cat == "upgrades")
            {
                var u = selected != null ? Catalog.Upgrade(selected) : null;
                if (u == null) { UIKit.SetText(actionBtn, "WYBIERZ"); actionBtn.interactable = false; actionHint.text = "Ulepszenia działają na każdym aucie"; return; }
                int lvl = Save.Upgrade(u.id);
                if (lvl >= 5) { UIKit.SetText(actionBtn, "MAKS"); actionBtn.interactable = false; actionHint.text = u.name + ": maksymalny poziom"; return; }
                UIKit.SetText(actionBtn, $"ULEPSZ {UIKit.Fmt(u.prices[lvl])}");
                actionBtn.interactable = d.coins >= u.prices[lvl];
                actionHint.text = $"{u.name}: poziom {lvl} → {lvl + 1}";
                return;
            }
            if (selected == null)
            {
                actionBtn.interactable = false;
                UIKit.SetText(actionBtn, "WYBIERZ");
                actionHint.text = "Dotknij części, żeby ją przymierzyć na aucie";
                return;
            }
            var it = Catalog.Find(cat, selected);
            bool own = Save.Owns(cat, selected);
            bool equipped = Save.EquippedReal(cat) == selected;
            if (equipped) { UIKit.SetText(actionBtn, "ZAŁOŻONE"); actionBtn.interactable = false; actionHint.text = it.name + (string.IsNullOrEmpty(it.desc) ? "" : " – " + it.desc); }
            else if (own) { UIKit.SetText(actionBtn, "ZAŁÓŻ"); actionHint.text = it.name + (string.IsNullOrEmpty(it.desc) ? "" : " – " + it.desc); }
            else if (it.level > d.level) { UIKit.SetText(actionBtn, $"POZIOM {it.level}"); actionBtn.interactable = false; actionHint.text = $"Odblokujesz na poziomie {it.level}"; }
            else
            {
                UIKit.SetText(actionBtn, $"KUP {UIKit.Fmt(it.price)}");
                actionBtn.interactable = d.coins >= it.price;
                actionHint.text = d.coins >= it.price ? it.name + (string.IsNullOrEmpty(it.desc) ? "" : " – " + it.desc) : $"Brakuje {UIKit.Fmt(it.price - d.coins)} monet – jedź po więcej!";
            }
        }

        void OnAction()
        {
            var d = Save.D;
            var shown = Catalog.Cars[carIndex];
            if (!d.ownedCars.Contains(shown.id))
            {
                if (d.coins < shown.price || d.level < shown.keysLevel) return;
                d.coins -= shown.price;
                d.ownedCars.Add(shown.id);
                d.car = shown.id;
                Bought();
                return;
            }
            if (cat == "upgrades")
            {
                var u = Catalog.Upgrade(selected);
                if (u == null) return;
                int lvl = Save.Upgrade(u.id);
                if (lvl >= 5 || d.coins < u.prices[lvl]) return;
                d.coins -= u.prices[lvl];
                Save.SetUpgrade(u.id, lvl + 1);
                Bought();
                return;
            }
            if (selected == null) return;
            var it = Catalog.Find(cat, selected);
            if (!Save.Owns(cat, selected))
            {
                if (d.coins < it.price || it.level > d.level) return;
                d.coins -= it.price;
                d.owned.Add(cat + ":" + selected);
            }
            Save.Equip(cat, selected);
            Save.Preview.Clear();
            Bought();
        }

        void Bought()
        {
            Save.Write();
            Sfx.I.Play("ui_buy", 0.9f);
            Fx.Confetti(Garage.I.CarPoint(new Vector3(0, 1.5f, 0)), 70);
            Garage.I.ShowCar(Catalog.Cars[carIndex].id);
            BuildCards();
            Refresh();
        }

        // ---------------- nagroda dnia ----------------
        void BuildDaily(Transform root)
        {
            var dim = UIKit.Panel(root, "Daily", new Color(0, 0, 0, 0.7f));
            dim.rectTransform.Place(0, 0, 1, 1);
            dailyPanel = dim.gameObject;
            var box = UIKit.Panel(dim.transform, "Box", new Color(0.08f, 0.09f, 0.14f, 0.98f));
            box.rectTransform.At(0.5f, 0.5f, 860, 700);
            var t = UIKit.Label(box.transform, "NAGRODA DNIA", 70, UIKit.Gold);
            t.rectTransform.Place(0, 0.75f, 1, 1);
            var info = UIKit.Label(box.transform, "", 40, Color.white, TextAnchor.MiddleCenter, false);
            info.name = "Info";
            info.rectTransform.Place(0.05f, 0.35f, 0.95f, 0.75f);
            var b = UIKit.Button(box.transform, "ODBIERZ!", new Color(0.25f, 0.85f, 0.2f), Color.white, 56, ClaimDaily, "Claim");
            ((RectTransform)b.transform).Place(0.15f, 0.07f, 0.85f, 0.27f);
            dailyPanel.SetActive(false);
        }

        static string Today => DateTime.Now.ToString("yyyy-MM-dd");

        int DailyAmount(int streak) => 150 + Mathf.Min(streak, 7) * 100;

        void CheckDaily()
        {
            var d = Save.D;
            if (d.lastDaily == Today) return;
            string yesterday = DateTime.Now.AddDays(-1).ToString("yyyy-MM-dd");
            int streak = d.lastDaily == yesterday ? d.dailyStreak + 1 : 1;
            var info = dailyPanel.transform.Find("Box/Info").GetComponent<Text>();
            info.text = $"Dzień {streak} z rzędu\n<color=#FFC933><size=72>+{DailyAmount(streak)} B</size></color>\nWracaj codziennie – nagroda rośnie!";
            dailyPanel.SetActive(true);
        }

        void ClaimDaily()
        {
            var d = Save.D;
            string yesterday = DateTime.Now.AddDays(-1).ToString("yyyy-MM-dd");
            d.dailyStreak = d.lastDaily == yesterday ? d.dailyStreak + 1 : 1;
            d.lastDaily = Today;
            d.coins += DailyAmount(d.dailyStreak);
            Save.Write();
            dailyPanel.SetActive(false);
            Sfx.I.Play("coin_big", 1f);
            Fx.Confetti(Garage.I.CarPoint(new Vector3(0, 1.5f, 0)), 90);
            Refresh();
        }

        // ---------------- ustawienia ----------------
        void BuildSettings(Transform root)
        {
            var dim = UIKit.Panel(root, "Settings", new Color(0, 0, 0, 0.7f));
            dim.rectTransform.Place(0, 0, 1, 1);
            settingsPanel = dim.gameObject;
            var box = UIKit.Panel(dim.transform, "Box", new Color(0.08f, 0.09f, 0.14f, 0.98f));
            box.rectTransform.At(0.5f, 0.5f, 820, 760);
            var t = UIKit.Label(box.transform, "USTAWIENIA", 64, Color.white);
            t.rectTransform.Place(0, 0.8f, 1, 1);
            AddToggle(box.transform, 0.62f, "MUZYKA", () => Save.D.music, v => { Save.D.music = v; Sfx.I.RefreshMusic(); });
            AddToggle(box.transform, 0.45f, "DŹWIĘKI", () => Save.D.sfx, v => Save.D.sfx = v);
            AddToggle(box.transform, 0.28f, "WIBRACJE", () => Save.D.haptics, v => Save.D.haptics = v);
            var close = UIKit.Button(box.transform, "ZAMKNIJ", new Color(0.2f, 0.5f, 1f), Color.white, 48, ToggleSettings, "Close");
            ((RectTransform)close.transform).Place(0.2f, 0.05f, 0.8f, 0.2f);
            settingsPanel.SetActive(false);
        }

        void AddToggle(Transform parent, float y, string label, Func<bool> get, Action<bool> set)
        {
            Button b = null;
            b = UIKit.Button(parent, "", UIKit.Card, Color.white, 44, () => { set(!get()); Save.Write(); UIKit.SetText(b, label + ": " + (get() ? "TAK" : "NIE")); }, "Toggle");
            ((RectTransform)b.transform).Place(0.1f, y, 0.9f, y + 0.14f);
            var txt = UIKit.Label(b.transform, label + ": " + (get() ? "TAK" : "NIE"), 44, Color.white);
        }

        void ToggleSettings()
        {
            settingsPanel.SetActive(!settingsPanel.activeSelf);
            Save.Write();
        }

        // ---------------- pętla ----------------
        void ShowTip()
        {
            tipText.text = Tips[tipIndex % Tips.Length];
        }

        void Update()
        {
            if (!Visible) return;
            tipTimer += Time.unscaledDeltaTime;
            if (tipTimer > 6f) { tipTimer = 0; tipIndex++; ShowTip(); }
            // obracanie widoku palcem w środkowej części ekranu
            bool down = Input.touchCount > 0 || Input.GetMouseButton(0);
            Vector2 pos = Input.touchCount > 0 ? Input.GetTouch(0).position : (Vector2)Input.mousePosition;
            float yN = pos.y / Screen.height;
            if (down && yN > 0.4f && yN < 0.82f && !dailyPanel.activeSelf && !settingsPanel.activeSelf)
            {
                if (dragging) CameraRig.I.Drag(pos - lastDrag);
                dragging = true;
                lastDrag = pos;
            }
            else dragging = false;
        }
    }
}
