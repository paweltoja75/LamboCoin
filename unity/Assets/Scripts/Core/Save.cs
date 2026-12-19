using System;
using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    [Serializable]
    public class KV
    {
        public string k;
        public string v;
    }

    /// <summary>Zapis gry (PlayerPrefs, JSON).</summary>
    [Serializable]
    public class SaveData
    {
        public int version = 1;
        public long coins = 250;          // na start trochę monet, żeby od razu coś kupić
        public long totalCoins;
        public long bestScore;
        public float bestDistance;
        public float bestAir;
        public int bestStyleMult = 1;
        public int runs;
        public float playSeconds;         // łączny czas gry (pierwsza godzina = bonusy)
        public int xp;
        public int level = 1;
        public string car = "toro_verde";
        public List<string> ownedCars = new List<string> { "toro_verde" };
        public List<string> owned = new List<string>();       // "kategoria:id"
        public List<KV> equipped = new List<KV>();            // kategoria -> id
        public List<KV> upgrades = new List<KV>();            // ulepszenie -> poziom
        public string lastDaily = "";
        public int dailyStreak;
        public bool tutorialDone;
        public bool music = true;
        public bool sfx = true;
        public bool haptics = true;
        public List<string> seenTips = new List<string>();
    }

    public static class Save
    {
        const string Key = "lambocoin_unity_save";
        public static SaveData D { get; private set; }

        public static void Load()
        {
            try
            {
                var json = PlayerPrefs.GetString(Key, "");
                D = string.IsNullOrEmpty(json) ? new SaveData() : JsonUtility.FromJson<SaveData>(json);
            }
            catch (Exception e)
            {
                Debug.LogWarning("LamboCoin: zły zapis, nowy start: " + e.Message);
                D = new SaveData();
            }
            if (D.ownedCars == null || D.ownedCars.Count == 0) D.ownedCars = new List<string> { "toro_verde" };
            if (!D.ownedCars.Contains(D.car)) D.car = D.ownedCars[0];
        }

        public static void Write()
        {
            PlayerPrefs.SetString(Key, JsonUtility.ToJson(D));
            PlayerPrefs.Save();
        }

        public static string Get(List<KV> list, string k, string def = null)
        {
            foreach (var kv in list) if (kv.k == k) return kv.v;
            return def;
        }

        public static void Set(List<KV> list, string k, string v)
        {
            foreach (var kv in list) if (kv.k == k) { kv.v = v; return; }
            list.Add(new KV { k = k, v = v });
        }

        /// <summary>Podgląd w garażu: przymierzanie części przed zakupem.</summary>
        public static readonly Dictionary<string, string> Preview = new Dictionary<string, string>();
        public static string Equipped(string cat) => Preview.TryGetValue(cat, out var p) ? p : Get(D.equipped, D.car + "/" + cat, Catalog.DefaultItem(cat));
        public static string EquippedReal(string cat) => Get(D.equipped, D.car + "/" + cat, Catalog.DefaultItem(cat));
        public static void Equip(string cat, string id) => Set(D.equipped, D.car + "/" + cat, id);
        public static bool Owns(string cat, string id) => Catalog.Find(cat, id)?.price == 0 || D.owned.Contains(cat + ":" + id);
        public static int Upgrade(string id) => int.TryParse(Get(D.upgrades, id, "0"), out var l) ? l : 0;
        public static void SetUpgrade(string id, int lvl) => Set(D.upgrades, id, lvl.ToString());

        /// <summary>Bonus pierwszej godziny: x3 monet na początku, spada do x1 po 60 minutach gry.</summary>
        public static float EarlyBoost => Mathf.Lerp(3f, 1f, Mathf.Clamp01(D.playSeconds / 3600f));

        public static int XpForLevel(int level) => 300 + (level - 1) * 220 + (level - 1) * (level - 1) * 30;
    }
}
