using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    public class TuneItem
    {
        public string cat, id, name, desc;
        public int price;
        public Color color = Color.white;
        public Color color2 = Color.black;
        public float metallic = 0.55f, smooth = 0.86f;
        public int level;        // poziom gracza wymagany do zakupu (0 = od razu)
    }

    public class CarDef
    {
        public string id, name, cls;
        public int price;
        public int keysLevel;     // wymagany poziom gracza
        public float coinBonus;   // premia do monet (prestiż auta)
        public float topSpeed;    // km/h na liczniku (dla klimatu)
    }

    public class UpgradeDef
    {
        public string id, name, desc;
        public int[] prices;
    }

    /// <summary>
    /// Katalog tuningu, aut i ulepszeń. Ceny ułożone tak, żeby w pierwszej godzinie
    /// co przejazd dało się coś kupić (z bonusem x3), a potem cele były coraz większe.
    /// </summary>
    public static class Catalog
    {
        public static readonly string[] Categories = { "paint", "rims", "front", "hood", "rear", "exhaust", "lights", "spoiler", "decal", "upgrades" };

        public static readonly Dictionary<string, string> CatNames = new Dictionary<string, string>
        {
            { "paint", "LAKIER" }, { "rims", "FELGI" }, { "front", "PRZÓD" }, { "hood", "MASKA" },
            { "rear", "TYŁ" }, { "exhaust", "WYDECH" }, { "lights", "LAMPY" }, { "spoiler", "SPOILER" },
            { "decal", "NAKLEJKI" }, { "upgrades", "ULEPSZENIA" }
        };

        public static readonly List<TuneItem> Items = new List<TuneItem>();
        public static readonly List<CarDef> Cars = new List<CarDef>();
        public static readonly List<UpgradeDef> Upgrades = new List<UpgradeDef>();

        static void Add(string cat, string id, string name, int price, Color c, string desc = "", int level = 0, Color? c2 = null, float metallic = 0.55f, float smooth = 0.86f)
        {
            Items.Add(new TuneItem { cat = cat, id = id, name = name, price = price, color = c, color2 = c2 ?? Color.black, desc = desc, level = level, metallic = metallic, smooth = smooth });
        }

        static Catalog()
        {
            // ---- Lakier ----
            Add("paint", "stock", "Fabryczny", 0, new Color(0.18f, 0.80f, 0.10f), "Kolor z salonu");
            Add("paint", "verde", "Verde Mantis", 120, new Color(0.45f, 0.95f, 0.05f));
            Add("paint", "giallo", "Giallo Orion", 150, new Color(1.0f, 0.78f, 0.02f));
            Add("paint", "arancio", "Arancio Borealis", 200, new Color(1.0f, 0.38f, 0.02f));
            Add("paint", "rosso", "Rosso Mars", 250, new Color(0.82f, 0.02f, 0.03f));
            Add("paint", "blu", "Blu Cepheus", 300, new Color(0.03f, 0.20f, 0.85f));
            Add("paint", "bianco", "Bianco Monocerus", 350, new Color(0.93f, 0.93f, 0.95f));
            Add("paint", "nero", "Nero Noctis", 400, new Color(0.02f, 0.02f, 0.025f), "Głęboka czerń", 0, null, 0.4f, 0.95f);
            Add("paint", "viola", "Viola Parsifae", 600, new Color(0.40f, 0.05f, 0.75f), "", 2);
            Add("paint", "rosa", "Rosa Clara", 700, new Color(1.0f, 0.25f, 0.6f), "", 2);
            Add("paint", "matte", "Grigio Mat", 900, new Color(0.25f, 0.26f, 0.28f), "Mat jak myśliwiec", 3, null, 0.1f, 0.25f);
            Add("paint", "matte_green", "Verde Mat", 1100, new Color(0.10f, 0.35f, 0.08f), "Matowa zieleń", 3, null, 0.1f, 0.25f);
            Add("paint", "gold", "Złoto 24K", 4000, new Color(1.0f, 0.72f, 0.2f), "Lusterkowe złoto", 6, null, 1f, 0.95f);
            Add("paint", "chrome", "Chrom", 6500, new Color(0.9f, 0.92f, 0.95f), "Lustro na kołach", 8, null, 1f, 0.98f);
            Add("paint", "btc", "Bitcoin Orange", 2500, new Color(0.97f, 0.58f, 0.10f), "Kolor krypto", 5, null, 0.7f, 0.9f);

            // ---- Felgi ----
            Add("rims", "stock", "Fabryczne", 0, new Color(0.55f, 0.56f, 0.6f));
            Add("rims", "silver", "Srebrne Sport", 150, new Color(0.85f, 0.86f, 0.9f), "Polerowane", 0, null, 1f, 0.9f);
            Add("rims", "black", "Czarne Mat", 250, new Color(0.04f, 0.04f, 0.05f), "", 0, null, 0.3f, 0.35f);
            Add("rims", "bronze", "Brąz Racing", 450, new Color(0.55f, 0.36f, 0.16f), "", 1, null, 1f, 0.75f);
            Add("rims", "gold", "Złote", 1200, new Color(1f, 0.75f, 0.25f), "", 3, null, 1f, 0.92f);
            Add("rims", "red", "Czerwone", 700, new Color(0.85f, 0.05f, 0.05f), "", 2);
            Add("rims", "carbon", "Karbon", 2500, new Color(0.08f, 0.08f, 0.09f), "Lekkie jak piórko", 5, null, 0.5f, 0.85f);
            Add("rims", "neon", "Neonowe", 4500, new Color(0.1f, 1f, 0.9f), "Świecą w nocy", 7);

            // ---- Przód ----
            Add("front", "stock", "Fabryczny", 0, Color.black);
            Add("front", "splitter", "Splitter", 300, new Color(0.05f, 0.05f, 0.06f), "Niski docisk z przodu");
            Add("front", "carbon", "Karbonowa warga", 900, new Color(0.06f, 0.06f, 0.07f), "", 2);
            Add("front", "race", "Race + canardy", 2200, new Color(0.06f, 0.06f, 0.07f), "Jak z toru", 4);

            // ---- Maska ----
            Add("hood", "stock", "Fabryczna", 0, Color.black);
            Add("hood", "vents", "Z wlotami", 350, new Color(0.03f, 0.03f, 0.035f), "Chłodzenie silnika");
            Add("hood", "carbon", "Karbonowa", 1100, new Color(0.05f, 0.05f, 0.06f), "", 2);
            Add("hood", "scoop", "Z wlotem powietrza", 1800, new Color(0.05f, 0.05f, 0.06f), "Agresywny wygląd", 4);

            // ---- Tył ----
            Add("rear", "stock", "Fabryczny", 0, Color.black);
            Add("rear", "diffuser", "Dyfuzor", 300, new Color(0.05f, 0.05f, 0.06f));
            Add("rear", "carbon", "Karbonowy dyfuzor", 1000, new Color(0.06f, 0.06f, 0.07f), "", 2);
            Add("rear", "race", "Race + światło F1", 2600, new Color(0.06f, 0.06f, 0.07f), "Migające światło jak w F1", 5);

            // ---- Wydech: dźwięk i płomienie ----
            Add("exhaust", "stock", "Fabryczny", 0, new Color(0.7f, 0.7f, 0.72f), "Spokojny pomruk");
            Add("exhaust", "sport", "Sportowy", 400, new Color(0.8f, 0.8f, 0.85f), "Głośniejszy + strzały");
            Add("exhaust", "race", "Wyścigowy", 1500, new Color(0.25f, 0.25f, 0.3f), "Ryk + płomienie z rur", 2);
            Add("exhaust", "titan", "Tytan V12", 5000, new Color(0.35f, 0.4f, 0.9f), "V12 + niebieski ogień", 6);

            // ---- Lampy ----
            Add("lights", "stock", "Fabryczne", 0, new Color(1f, 0.97f, 0.9f));
            Add("lights", "xenon", "Xenon", 200, new Color(0.75f, 0.85f, 1.2f), "Chłodne białe światło");
            Add("lights", "yellow", "Żółte", 300, new Color(1.2f, 0.85f, 0.2f), "Styl rajdowy");
            Add("lights", "neon_blue", "Neon pod autem", 800, new Color(0.1f, 0.5f, 1.4f), "Podświetlenie podwozia", 2);
            Add("lights", "neon_pink", "Neon różowy", 1000, new Color(1.4f, 0.1f, 0.7f), "", 3);
            Add("lights", "neon_green", "Neon zielony", 1000, new Color(0.2f, 1.4f, 0.2f), "", 3);

            // ---- Spoiler ----
            Add("spoiler", "stock", "Fabryczny", 0, Color.black);
            Add("spoiler", "lip", "Lotka", 200, new Color(0.05f, 0.05f, 0.06f));
            Add("spoiler", "ducktail", "Kaczy kuper", 500, new Color(0.05f, 0.05f, 0.06f), "", 1);
            Add("spoiler", "gt", "Skrzydło GT", 1400, new Color(0.05f, 0.05f, 0.06f), "Docisk jak w GT3", 3);
            Add("spoiler", "swan", "Łabędzia szyja", 3200, new Color(0.06f, 0.06f, 0.07f), "Największe skrzydło", 6);

            // ---- Naklejki ----
            Add("decal", "none", "Brak", 0, Color.white);
            Add("decal", "stripes", "Pasy rajdowe", 250, Color.white, "", 0, new Color(0.05f, 0.05f, 0.05f));
            Add("decal", "number", "Numer startowy", 350, new Color(0.05f, 0.05f, 0.05f), "", 0, Color.white);
            Add("decal", "flames", "Płomienie", 800, new Color(1f, 0.85f, 0.1f), "", 2, new Color(0.9f, 0.1f, 0.0f));
            Add("decal", "tribal", "Tribal", 900, new Color(0.05f, 0.05f, 0.05f), "", 3);
            Add("decal", "camo", "Moro", 1200, new Color(0.15f, 0.2f, 0.1f), "", 4, new Color(0.3f, 0.35f, 0.2f));
            Add("decal", "bitcoin", "Bitcoin", 2000, Color.white, "Dla prawdziwych HODL-erów", 5, new Color(0.97f, 0.58f, 0.1f));

            // ---- Auta (fikcyjne marki inspirowane prawdziwymi) ----
            Cars.Add(new CarDef { id = "toro_verde", name = "Toro Verde", cls = "S", price = 0, coinBonus = 0f, topSpeed = 325 });
            Cars.Add(new CarDef { id = "pchelka", name = "Pchełka", cls = "D", price = 500, coinBonus = 0.02f, topSpeed = 140 });
            Cars.Add(new CarDef { id = "iskra_gti", name = "Iskra GTi", cls = "C", price = 3000, keysLevel = 3, coinBonus = 0.05f, topSpeed = 235 });
            Cars.Add(new CarDef { id = "sedan_rs", name = "Sedan RS", cls = "B", price = 6000, keysLevel = 4, coinBonus = 0.08f, topSpeed = 280 });
            Cars.Add(new CarDef { id = "kaze_r", name = "Kaze R", cls = "B", price = 10000, keysLevel = 5, coinBonus = 0.10f, topSpeed = 300 });
            Cars.Add(new CarDef { id = "stallion_v8", name = "Stallion V8", cls = "A", price = 15000, keysLevel = 6, coinBonus = 0.13f, topSpeed = 310 });
            Cars.Add(new CarDef { id = "stuttgart_9", name = "Stuttgart 9", cls = "A", price = 22000, keysLevel = 7, coinBonus = 0.16f, topSpeed = 320 });
            Cars.Add(new CarDef { id = "cavallo_rosso", name = "Cavallo Rosso", cls = "S", price = 35000, keysLevel = 9, coinBonus = 0.20f, topSpeed = 340 });
            Cars.Add(new CarDef { id = "woking_sport", name = "Woking Sport", cls = "S", price = 50000, keysLevel = 11, coinBonus = 0.25f, topSpeed = 345 });
            Cars.Add(new CarDef { id = "spektr", name = "Spektr", cls = "S+", price = 70000, keysLevel = 13, coinBonus = 0.30f, topSpeed = 400 });
            Cars.Add(new CarDef { id = "vento", name = "Vento", cls = "S+", price = 95000, keysLevel = 15, coinBonus = 0.40f, topSpeed = 420 });
            Cars.Add(new CarDef { id = "molsheim_16", name = "Molsheim 16", cls = "S+", price = 130000, keysLevel = 18, coinBonus = 0.50f, topSpeed = 440 });

            // ---- Ulepszenia (rozgrywka) ----
            Upgrades.Add(new UpgradeDef { id = "magnet", name = "Magnes", desc = "Dłużej przyciąga monety", prices = new[] { 200, 600, 1500, 3500, 8000 } });
            Upgrades.Add(new UpgradeDef { id = "tesla", name = "Latająca Tesla", desc = "Dłuższy lot", prices = new[] { 300, 800, 2000, 4500, 10000 } });
            Upgrades.Add(new UpgradeDef { id = "shield", name = "Tarcza", desc = "Dłuższa ochrona", prices = new[] { 250, 700, 1800, 4000, 9000 } });
            Upgrades.Add(new UpgradeDef { id = "style", name = "Styl", desc = "Szybciej rośnie mnożnik stylu", prices = new[] { 400, 1200, 3000, 7000, 15000 } });
            Upgrades.Add(new UpgradeDef { id = "coins", name = "Wartość monet", desc = "+10% monet za poziom", prices = new[] { 500, 1500, 4000, 9000, 20000 } });
        }

        public static string DefaultItem(string cat) => cat == "decal" ? "none" : "stock";

        public static TuneItem Find(string cat, string id)
        {
            foreach (var it in Items) if (it.cat == cat && it.id == id) return it;
            return null;
        }

        public static List<TuneItem> InCat(string cat)
        {
            var l = new List<TuneItem>();
            foreach (var it in Items) if (it.cat == cat) l.Add(it);
            return l;
        }

        public static CarDef Car(string id)
        {
            foreach (var c in Cars) if (c.id == id) return c;
            return Cars[0];
        }

        public static UpgradeDef Upgrade(string id)
        {
            foreach (var u in Upgrades) if (u.id == id) return u;
            return null;
        }

        /// <summary>Najtańsza rzecz, której gracz jeszcze nie ma (do zachęty po przejeździe).</summary>
        public static TuneItem CheapestNotOwned()
        {
            TuneItem best = null;
            foreach (var it in Items)
            {
                if (it.price == 0 || Save.Owns(it.cat, it.id) || it.level > Save.D.level) continue;
                if (best == null || it.price < best.price) best = it;
            }
            return best;
        }

        public static string ExhaustSound(string id) => id == "titan" ? "v12" : id == "race" ? "race" : id == "sport" ? "sport" : "stock";
    }
}
