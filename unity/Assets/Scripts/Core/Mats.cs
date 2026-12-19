using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    /// <summary>
    /// Fabryka materiałów URP. Bazowe materiały (z odpowiednimi słowami kluczowymi shaderów)
    /// tworzy skrypt edytora w Assets/Resources/Generated, a gra tylko je klonuje i zmienia kolory,
    /// więc warianty shaderów nie są wycinane z builda.
    /// </summary>
    public static class Mats
    {
        static readonly Dictionary<string, Material> baseCache = new Dictionary<string, Material>();
        static readonly Dictionary<string, Material> shared = new Dictionary<string, Material>();

        public static readonly int BaseColor = Shader.PropertyToID("_BaseColor");
        public static readonly int BaseMap = Shader.PropertyToID("_BaseMap");
        public static readonly int EmissionColor = Shader.PropertyToID("_EmissionColor");
        public static readonly int Smoothness = Shader.PropertyToID("_Smoothness");
        public static readonly int Metallic = Shader.PropertyToID("_Metallic");
        public static readonly int Cull = Shader.PropertyToID("_Cull");

        static Material Base(string name)
        {
            if (baseCache.TryGetValue(name, out var m) && m != null) return m;
            m = Resources.Load<Material>("Generated/" + name);
            if (m == null)
            {
                // Awaryjnie (np. pierwszy start w edytorze przed wygenerowaniem materiałów)
                string shader = name.StartsWith("Unlit") ? "Universal Render Pipeline/Unlit"
                    : name.StartsWith("Particle") ? "Universal Render Pipeline/Particles/Unlit"
                    : "Universal Render Pipeline/Lit";
                var sh = Shader.Find(shader) ?? Shader.Find("Standard");
                m = new Material(sh);
                if (name.Contains("Emissive")) m.EnableKeyword("_EMISSION");
            }
            baseCache[name] = m;
            return m;
        }

        /// <summary>Lakier / plastik / metal: kolor, metaliczność, gładkość.</summary>
        public static Material Lit(Color c, float metallic = 0f, float smooth = 0.5f, bool twoSided = false)
        {
            var m = new Material(Base("Lit"));
            m.SetColor(BaseColor, c);
            m.SetFloat(Metallic, metallic);
            m.SetFloat(Smoothness, smooth);
            if (twoSided) m.SetFloat(Cull, 0f);
            return m;
        }

        public static Material LitTex(Texture tex, Color tint, float metallic = 0f, float smooth = 0.3f, Vector2? tiling = null)
        {
            var m = Lit(tint, metallic, smooth);
            m.SetTexture(BaseMap, tex);
            if (tiling.HasValue) m.SetTextureScale(BaseMap, tiling.Value);
            return m;
        }

        /// <summary>Świecące elementy: lampy, neony, okna nocą (bloom).</summary>
        public static Material Emissive(Color baseC, Color emission, float smooth = 0.6f, bool twoSided = false)
        {
            var m = new Material(Base("LitEmissive"));
            m.SetColor(BaseColor, baseC);
            m.SetColor(EmissionColor, emission);
            m.SetFloat(Smoothness, smooth);
            m.SetFloat(Metallic, 0f);
            if (twoSided) m.SetFloat(Cull, 0f);
            return m;
        }

        public static Material Glass(Color c, float smooth = 0.95f)
        {
            var m = new Material(Base("LitTransparent"));
            m.SetColor(BaseColor, c);
            m.SetFloat(Smoothness, smooth);
            m.SetFloat(Metallic, 0.1f);
            return m;
        }

        public static Material Unlit(Color c, Texture tex = null)
        {
            var m = new Material(Base("Unlit"));
            m.SetColor(BaseColor, c);
            if (tex != null) m.SetTexture(BaseMap, tex);
            return m;
        }

        public static Material UnlitTransparent(Color c, Texture tex = null)
        {
            var m = new Material(Base("UnlitTransparent"));
            m.SetColor(BaseColor, c);
            if (tex != null) m.SetTexture(BaseMap, tex);
            return m;
        }

        /// <summary>Cząsteczki: additive (ogień, iskry, blask) albo alpha (dym).</summary>
        public static Material Particle(bool additive, Texture tex)
        {
            var m = new Material(Base(additive ? "ParticleAdd" : "ParticleAlpha"));
            if (tex != null) m.SetTexture(BaseMap, tex);
            m.SetColor(BaseColor, Color.white);
            return m;
        }

        /// <summary>Współdzielony materiał po kluczu (mniej draw calli dzięki SRP Batcher).</summary>
        public static Material Shared(string key, System.Func<Material> make)
        {
            if (!shared.TryGetValue(key, out var m) || m == null)
            {
                m = make();
                m.name = key;
                shared[key] = m;
            }
            return m;
        }

        public static void SetEmission(Material m, Color c)
        {
            if (m != null && m.HasProperty(EmissionColor)) m.SetColor(EmissionColor, c);
        }

        public static Color Hex(string hex)
        {
            ColorUtility.TryParseHtmlString(hex.StartsWith("#") ? hex : "#" + hex, out var c);
            return c;
        }
    }
}
