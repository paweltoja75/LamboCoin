using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    /// <summary>Składanie siatek z prostych brył (z możliwością łączenia w jedną siatkę).</summary>
    public class MeshBuilder
    {
        public readonly List<Vector3> v = new List<Vector3>();
        public readonly List<Vector3> n = new List<Vector3>();
        public readonly List<Vector2> uv = new List<Vector2>();
        public readonly List<Color> col = new List<Color>();
        public readonly List<int> t = new List<int>();
        public Color color = Color.white;

        void Quad(Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector3 nrm, Vector2 uvScale)
        {
            int i = v.Count;
            v.Add(a); v.Add(b); v.Add(c); v.Add(d);
            for (int k = 0; k < 4; k++) { n.Add(nrm); col.Add(color); }
            uv.Add(new Vector2(0, 0)); uv.Add(new Vector2(0, uvScale.y)); uv.Add(new Vector2(uvScale.x, uvScale.y)); uv.Add(new Vector2(uvScale.x, 0));
            t.Add(i); t.Add(i + 1); t.Add(i + 2);
            t.Add(i); t.Add(i + 2); t.Add(i + 3);
        }

        /// <summary>Prostopadłościan o środku c i wymiarach s, obrócony o rot.</summary>
        public MeshBuilder Box(Vector3 c, Vector3 s, Quaternion? rotation = null, bool uvWorld = false)
        {
            var r = rotation ?? Quaternion.identity;
            Vector3 h = s * 0.5f;
            Vector3 P(float x, float y, float z) => c + r * new Vector3(x * h.x, y * h.y, z * h.z);
            Vector2 sx = uvWorld ? new Vector2(s.z, s.y) : Vector2.one;
            Vector2 sy = uvWorld ? new Vector2(s.x, s.z) : Vector2.one;
            Vector2 sz = uvWorld ? new Vector2(s.x, s.y) : Vector2.one;
            Quad(P(1, -1, -1), P(1, 1, -1), P(1, 1, 1), P(1, -1, 1), r * Vector3.right, sx);
            Quad(P(-1, -1, 1), P(-1, 1, 1), P(-1, 1, -1), P(-1, -1, -1), r * Vector3.left, sx);
            Quad(P(-1, 1, -1), P(-1, 1, 1), P(1, 1, 1), P(1, 1, -1), r * Vector3.up, sy);
            Quad(P(-1, -1, 1), P(-1, -1, -1), P(1, -1, -1), P(1, -1, 1), r * Vector3.down, sy);
            Quad(P(1, -1, 1), P(1, 1, 1), P(-1, 1, 1), P(-1, -1, 1), r * Vector3.forward, sz);
            Quad(P(-1, -1, -1), P(-1, 1, -1), P(1, 1, -1), P(1, -1, -1), r * Vector3.back, sz);
            return this;
        }

        /// <summary>Walec wzdłuż osi (domyślnie X) – koła, felgi, rury wydechowe, słupy.</summary>
        public MeshBuilder Cylinder(Vector3 c, float radius, float length, int seg, Vector3 axis, bool caps = true, float radius2 = -1f)
        {
            if (radius2 < 0) radius2 = radius;
            var r = Quaternion.FromToRotation(Vector3.right, axis.normalized);
            float hl = length * 0.5f;
            int start = v.Count;
            for (int i = 0; i <= seg; i++)
            {
                float a = i * Mathf.PI * 2f / seg;
                var dir = new Vector3(0, Mathf.Cos(a), Mathf.Sin(a));
                v.Add(c + r * (new Vector3(-hl, 0, 0) + dir * radius)); n.Add(r * dir); uv.Add(new Vector2(i / (float)seg, 0)); col.Add(color);
                v.Add(c + r * (new Vector3(hl, 0, 0) + dir * radius2)); n.Add(r * dir); uv.Add(new Vector2(i / (float)seg, 1)); col.Add(color);
            }
            for (int i = 0; i < seg; i++)
            {
                int a = start + i * 2;
                t.Add(a); t.Add(a + 2); t.Add(a + 1);
                t.Add(a + 1); t.Add(a + 2); t.Add(a + 3);
            }
            if (caps)
            {
                for (int side = -1; side <= 1; side += 2)
                {
                    float rr = side < 0 ? radius : radius2;
                    int ci = v.Count;
                    var nrm = r * new Vector3(side, 0, 0);
                    v.Add(c + r * new Vector3(hl * side, 0, 0)); n.Add(nrm); uv.Add(new Vector2(0.5f, 0.5f)); col.Add(color);
                    for (int i = 0; i <= seg; i++)
                    {
                        float a = i * Mathf.PI * 2f / seg;
                        var dir = new Vector3(0, Mathf.Cos(a), Mathf.Sin(a));
                        v.Add(c + r * (new Vector3(hl * side, 0, 0) + dir * rr)); n.Add(nrm);
                        uv.Add(new Vector2(0.5f + dir.y * 0.5f, 0.5f + dir.z * 0.5f)); col.Add(color);
                    }
                    for (int i = 0; i < seg; i++)
                    {
                        if (side > 0) { t.Add(ci); t.Add(ci + 1 + i); t.Add(ci + 2 + i); }
                        else { t.Add(ci); t.Add(ci + 2 + i); t.Add(ci + 1 + i); }
                    }
                }
            }
            return this;
        }

        /// <summary>Klin (rampa): wznosi się od z0 (wysokość 0) do z1 (wysokość h).</summary>
        public MeshBuilder Wedge(float width, float z0, float z1, float h, float y0 = 0f)
        {
            float x = width * 0.5f;
            var a = new Vector3(-x, y0, z0); var b = new Vector3(x, y0, z0);
            var c = new Vector3(-x, y0 + h, z1); var d = new Vector3(x, y0 + h, z1);
            var e = new Vector3(-x, y0, z1); var f = new Vector3(x, y0, z1);
            var up = Vector3.Cross(c - a, b - a).normalized;
            Quad(a, c, d, b, -up.y < 0 ? up : -up, new Vector2(1, (z1 - z0) / 2f));
            Quad(b, d, f, f, Vector3.right, Vector2.one);
            Quad(a, e, c, c, Vector3.left, Vector2.one);
            Quad(e, f, d, c, Vector3.forward, Vector2.one);
            return this;
        }

        /// <summary>Płaski czworokąt na ziemi (pas, oznakowanie) – leży w XZ, normalna w górę.</summary>
        public MeshBuilder Flat(Vector3 c, float w, float l, float uvL = 1f)
        {
            float x = w * 0.5f, z = l * 0.5f;
            Quad(c + new Vector3(-x, 0, -z), c + new Vector3(-x, 0, z), c + new Vector3(x, 0, z), c + new Vector3(x, 0, -z), Vector3.up, new Vector2(1, uvL));
            return this;
        }

        /// <summary>Pionowy czworokąt zwrócony w stronę -Z (np. tablica, billboard).</summary>
        public MeshBuilder Panel(Vector3 c, float w, float h, Vector3 normal)
        {
            var rot = Quaternion.LookRotation(-normal, Vector3.up);
            float x = w * 0.5f, y = h * 0.5f;
            Quad(c + rot * new Vector3(x, -y, 0), c + rot * new Vector3(x, y, 0), c + rot * new Vector3(-x, y, 0), c + rot * new Vector3(-x, -y, 0), normal, Vector2.one);
            return this;
        }

        public Mesh ToMesh(string name = "mesh")
        {
            var m = new Mesh { name = name };
            if (v.Count > 65000) m.indexFormat = UnityEngine.Rendering.IndexFormat.UInt32;
            m.SetVertices(v);
            m.SetNormals(n);
            m.SetUVs(0, uv);
            m.SetColors(col);
            m.SetTriangles(t, 0);
            m.RecalculateBounds();
            return m;
        }
    }

    public static class Proc
    {
        static readonly Dictionary<string, Mesh> meshCache = new Dictionary<string, Mesh>();
        static readonly Dictionary<string, Texture2D> texCache = new Dictionary<string, Texture2D>();

        public static Mesh CachedMesh(string key, System.Func<Mesh> make)
        {
            if (!meshCache.TryGetValue(key, out var m) || m == null) { m = make(); meshCache[key] = m; }
            return m;
        }

        public static Mesh BoxMesh(Vector3 size) => CachedMesh("box" + size, () => new MeshBuilder().Box(Vector3.zero, size).ToMesh("box"));
        public static Mesh CylMesh(float r, float l, int seg) => CachedMesh($"cyl{r}_{l}_{seg}", () => new MeshBuilder().Cylinder(Vector3.zero, r, l, seg, Vector3.right).ToMesh("cyl"));
        public static Mesh SphereMesh() => CachedMesh("sphere", () => SphereBuild(1f, 16, 10));
        public static Mesh QuadMesh() => CachedMesh("quad", () => new MeshBuilder().Panel(Vector3.zero, 1, 1, Vector3.back).ToMesh("quad"));

        static Mesh SphereBuild(float r, int seg, int rings)
        {
            var b = new MeshBuilder();
            for (int y = 0; y <= rings; y++)
            {
                float va = Mathf.PI * y / rings;
                for (int x = 0; x <= seg; x++)
                {
                    float ha = Mathf.PI * 2 * x / seg;
                    var d = new Vector3(Mathf.Sin(va) * Mathf.Cos(ha), Mathf.Cos(va), Mathf.Sin(va) * Mathf.Sin(ha));
                    b.v.Add(d * r); b.n.Add(d); b.uv.Add(new Vector2(x / (float)seg, y / (float)rings)); b.col.Add(Color.white);
                }
            }
            for (int y = 0; y < rings; y++)
                for (int x = 0; x < seg; x++)
                {
                    int a = y * (seg + 1) + x, c = a + seg + 1;
                    b.t.Add(a); b.t.Add(a + 1); b.t.Add(c);
                    b.t.Add(a + 1); b.t.Add(c + 1); b.t.Add(c);
                }
            return b.ToMesh("sphere");
        }

        public static GameObject Obj(string name, Mesh mesh, Material mat, Transform parent, Vector3 pos, Quaternion? rot = null, bool shadows = true)
        {
            var go = new GameObject(name);
            go.transform.SetParent(parent, false);
            go.transform.localPosition = pos;
            go.transform.localRotation = rot ?? Quaternion.identity;
            go.AddComponent<MeshFilter>().sharedMesh = mesh;
            var mr = go.AddComponent<MeshRenderer>();
            mr.sharedMaterial = mat;
            mr.shadowCastingMode = shadows ? UnityEngine.Rendering.ShadowCastingMode.On : UnityEngine.Rendering.ShadowCastingMode.Off;
            mr.receiveShadows = true;
            return go;
        }

        // ---------------- Tekstury ----------------
        static Texture2D NewTex(int w, int h, bool mip = true, TextureWrapMode wrap = TextureWrapMode.Repeat)
        {
            var t = new Texture2D(w, h, TextureFormat.RGBA32, mip) { wrapMode = wrap, filterMode = FilterMode.Trilinear, anisoLevel = 4 };
            return t;
        }

        static float Hash(int x, int y, int s)
        {
            unchecked
            {
                int h = x * 374761393 + y * 668265263 + s * 982451653;
                h = (h ^ (h >> 13)) * 1274126177;
                return ((h ^ (h >> 16)) & 0xffff) / 65535f;
            }
        }

        static float ValueNoise(float x, float y, int period, int seed)
        {
            int x0 = Mathf.FloorToInt(x), y0 = Mathf.FloorToInt(y);
            float fx = x - x0, fy = y - y0;
            fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
            int X0 = ((x0 % period) + period) % period, Y0 = ((y0 % period) + period) % period;
            int X1 = (X0 + 1) % period, Y1 = (Y0 + 1) % period;
            float a = Hash(X0, Y0, seed), b = Hash(X1, Y0, seed), c = Hash(X0, Y1, seed), d = Hash(X1, Y1, seed);
            return Mathf.Lerp(Mathf.Lerp(a, b, fx), Mathf.Lerp(c, d, fx), fy);
        }

        static float Fbm(float x, float y, int basePeriod, int seed, int oct = 4)
        {
            float s = 0, amp = 0.5f, norm = 0;
            int p = basePeriod;
            for (int i = 0; i < oct; i++)
            {
                s += ValueNoise(x * p, y * p, p, seed + i) * amp;
                norm += amp; amp *= 0.5f; p *= 2;
            }
            return s / norm;
        }

        /// <summary>Asfalt: ziarnisty, z ciemniejszymi koleinami tam, gdzie jeżdżą koła.</summary>
        public static Texture2D Asphalt()
        {
            if (texCache.TryGetValue("asphalt", out var c)) return c;
            const int W = 256, H = 256;
            var t = NewTex(W, H);
            var px = new Color32[W * H];
            for (int y = 0; y < H; y++)
                for (int x = 0; x < W; x++)
                {
                    float u = x / (float)W, v = y / (float)H;
                    float n = Fbm(u, v, 8, 3, 4);
                    float grain = Hash(x, y, 11);
                    float g = 0.20f + n * 0.10f + (grain - 0.5f) * 0.08f;
                    if (grain > 0.985f) g += 0.18f; // jasne kamyczki
                    // koleiny: dwa ciemniejsze pasy na każdym pasie ruchu (tekstura = 1 pas)
                    float tyre = Mathf.Exp(-Mathf.Pow((u - 0.28f) / 0.07f, 2)) + Mathf.Exp(-Mathf.Pow((u - 0.72f) / 0.07f, 2));
                    g -= tyre * 0.035f;
                    byte b = (byte)(Mathf.Clamp01(g) * 255);
                    px[y * W + x] = new Color32(b, b, (byte)Mathf.Min(255, b + 3), 255);
                }
            t.SetPixels32(px); t.Apply(true);
            texCache["asphalt"] = t;
            return t;
        }

        public static Texture2D Grass()
        {
            if (texCache.TryGetValue("grass", out var c)) return c;
            const int W = 128;
            var t = NewTex(W, W);
            var px = new Color32[W * W];
            for (int y = 0; y < W; y++)
                for (int x = 0; x < W; x++)
                {
                    float n = Fbm(x / (float)W, y / (float)W, 4, 7, 4);
                    float g = Hash(x, y, 5);
                    var col = Color.Lerp(new Color(0.20f, 0.34f, 0.10f), new Color(0.36f, 0.50f, 0.16f), n) * (0.9f + g * 0.2f);
                    px[y * W + x] = col;
                }
            t.SetPixels32(px); t.Apply(true);
            texCache["grass"] = t;
            return t;
        }

        /// <summary>Miękkie koło do cząsteczek (dym, blask, iskry).</summary>
        public static Texture2D SoftDot()
        {
            if (texCache.TryGetValue("dot", out var c)) return c;
            const int W = 64;
            var t = NewTex(W, W, false, TextureWrapMode.Clamp);
            var px = new Color32[W * W];
            for (int y = 0; y < W; y++)
                for (int x = 0; x < W; x++)
                {
                    float dx = (x + 0.5f) / W * 2 - 1, dy = (y + 0.5f) / W * 2 - 1;
                    float d = Mathf.Sqrt(dx * dx + dy * dy);
                    float a = Mathf.Clamp01(1 - d);
                    a = a * a * (3 - 2 * a);
                    px[y * W + x] = new Color(1, 1, 1, a);
                }
            t.SetPixels32(px); t.Apply(false);
            texCache["dot"] = t;
            return t;
        }

        /// <summary>Kłąb dymu: miękkie koło z szumem.</summary>
        public static Texture2D Smoke()
        {
            if (texCache.TryGetValue("smoke", out var c)) return c;
            const int W = 64;
            var t = NewTex(W, W, false, TextureWrapMode.Clamp);
            var px = new Color32[W * W];
            for (int y = 0; y < W; y++)
                for (int x = 0; x < W; x++)
                {
                    float dx = (x + 0.5f) / W * 2 - 1, dy = (y + 0.5f) / W * 2 - 1;
                    float d = Mathf.Sqrt(dx * dx + dy * dy);
                    float n = Fbm(x / (float)W, y / (float)W, 4, 21, 3);
                    float a = Mathf.Clamp01(1 - d * (1.1f - n * 0.5f));
                    a = a * a;
                    px[y * W + x] = new Color(1, 1, 1, a);
                }
            t.SetPixels32(px); t.Apply(false);
            texCache["smoke"] = t;
            return t;
        }

        /// <summary>Okna budynków nocą: siatka losowo zapalonych okien (emisja).</summary>
        public static Texture2D Windows(int seed)
        {
            string key = "win" + seed;
            if (texCache.TryGetValue(key, out var c)) return c;
            const int W = 64, H = 128;
            var t = NewTex(W, H);
            t.filterMode = FilterMode.Bilinear;
            var px = new Color32[W * H];
            for (int y = 0; y < H; y++)
                for (int x = 0; x < W; x++)
                {
                    int cx = x / 8, cy = y / 8;
                    bool frame = (x % 8) < 2 || (y % 8) < 2;
                    float on = Hash(cx, cy, seed);
                    Color col = frame ? new Color(0.02f, 0.02f, 0.03f) : on > 0.55f ? Color.Lerp(new Color(1f, 0.8f, 0.5f), new Color(0.7f, 0.85f, 1f), Hash(cx, cy, seed + 1)) * (0.6f + on * 0.4f) : new Color(0.05f, 0.06f, 0.08f);
                    px[y * W + x] = col;
                }
            t.SetPixels32(px); t.Apply(true);
            texCache[key] = t;
            return t;
        }

        /// <summary>Promienisty gradient (np. podłoga garażu, blask pod autem).</summary>
        public static Texture2D Radial(Color inner, Color outer, int size = 128)
        {
            string key = "rad" + inner + outer;
            if (texCache.TryGetValue(key, out var c)) return c;
            var t = NewTex(size, size, true, TextureWrapMode.Clamp);
            var px = new Color32[size * size];
            for (int y = 0; y < size; y++)
                for (int x = 0; x < size; x++)
                {
                    float dx = (x + 0.5f) / size * 2 - 1, dy = (y + 0.5f) / size * 2 - 1;
                    float d = Mathf.Clamp01(Mathf.Sqrt(dx * dx + dy * dy));
                    px[y * size + x] = Color.Lerp(inner, outer, d * d * (3 - 2 * d));
                }
            t.SetPixels32(px); t.Apply(true);
            texCache[key] = t;
            return t;
        }

        /// <summary>Tekstura zaokrąglonego prostokąta do UI (9-slice).</summary>
        public static Sprite RoundRect(int radius = 24, bool outline = false)
        {
            string key = "rr" + radius + outline;
            if (spriteCache.TryGetValue(key, out var s)) return s;
            int size = radius * 2 + 4;
            var t = NewTex(size, size, false, TextureWrapMode.Clamp);
            t.filterMode = FilterMode.Bilinear;
            var px = new Color32[size * size];
            for (int y = 0; y < size; y++)
                for (int x = 0; x < size; x++)
                {
                    float cx = Mathf.Clamp(x + 0.5f, radius, size - radius), cy = Mathf.Clamp(y + 0.5f, radius, size - radius);
                    float d = Vector2.Distance(new Vector2(x + 0.5f, y + 0.5f), new Vector2(cx, cy));
                    float a = Mathf.Clamp01(radius - d + 0.5f);
                    if (outline) a *= Mathf.Clamp01(d - (radius - 4f) + 0.5f);
                    px[y * size + x] = new Color(1, 1, 1, a);
                }
            t.SetPixels32(px); t.Apply(false);
            float b = radius + 1;
            s = Sprite.Create(t, new Rect(0, 0, size, size), new Vector2(0.5f, 0.5f), 100f, 0, SpriteMeshType.FullRect, new Vector4(b, b, b, b));
            spriteCache[key] = s;
            return s;
        }

        /// <summary>Pionowy gradient do teł UI.</summary>
        public static Sprite Gradient(Color top, Color bottom)
        {
            string key = "grad" + top + bottom;
            if (spriteCache.TryGetValue(key, out var s)) return s;
            var t = NewTex(4, 128, false, TextureWrapMode.Clamp);
            t.filterMode = FilterMode.Bilinear;
            var px = new Color32[4 * 128];
            for (int y = 0; y < 128; y++)
                for (int x = 0; x < 4; x++)
                    px[y * 4 + x] = Color.Lerp(bottom, top, y / 127f);
            t.SetPixels32(px); t.Apply(false);
            s = Sprite.Create(t, new Rect(0, 0, 4, 128), new Vector2(0.5f, 0.5f));
            spriteCache[key] = s;
            return s;
        }

        public static Sprite Circle()
        {
            if (spriteCache.TryGetValue("circle", out var s)) return s;
            var t = SoftDotHard();
            s = Sprite.Create(t, new Rect(0, 0, t.width, t.height), new Vector2(0.5f, 0.5f));
            spriteCache["circle"] = s;
            return s;
        }

        static Texture2D SoftDotHard()
        {
            const int W = 64;
            var t = NewTex(W, W, false, TextureWrapMode.Clamp);
            var px = new Color32[W * W];
            for (int y = 0; y < W; y++)
                for (int x = 0; x < W; x++)
                {
                    float dx = (x + 0.5f) - W / 2f, dy = (y + 0.5f) - W / 2f;
                    float d = Mathf.Sqrt(dx * dx + dy * dy);
                    px[y * W + x] = new Color(1, 1, 1, Mathf.Clamp01(W / 2f - 1 - d + 0.5f));
                }
            t.SetPixels32(px); t.Apply(false);
            return t;
        }

        static readonly Dictionary<string, Sprite> spriteCache = new Dictionary<string, Sprite>();

        /// <summary>Kalkomanie na auto: rysowane w teksturze z przezroczystością.</summary>
        public static Texture2D Decal(string kind, Color a, Color b)
        {
            string key = "decal" + kind + a + b;
            if (texCache.TryGetValue(key, out var c)) return c;
            const int W = 256, H = 128;
            var t = NewTex(W, H, true, TextureWrapMode.Clamp);
            var px = new Color32[W * H];
            for (int y = 0; y < H; y++)
                for (int x = 0; x < W; x++)
                {
                    float u = x / (float)W, v = y / (float)H;
                    Color col = new Color(0, 0, 0, 0);
                    switch (kind)
                    {
                        case "flames":
                            {
                                // języki ognia wychodzące od przodu (u=1) do tyłu
                                float wave = 0.5f + 0.32f * Mathf.Sin(u * 22f + Mathf.Sin(u * 7f) * 2f) * (1 - u * 0.6f);
                                float edge = Mathf.Abs(v - 0.5f) * 2f;
                                float len = u * 1.15f;
                                if (edge < wave * len)
                                {
                                    float k = edge / Mathf.Max(0.001f, wave * len);
                                    col = Color.Lerp(b, a, k);
                                    col.a = 1;
                                }
                                break;
                            }
                        case "stripes":
                            {
                                float d = Mathf.Abs(v - 0.5f);
                                if ((d > 0.08f && d < 0.22f) || d < 0.03f) col = d < 0.03f ? b : a;
                                break;
                            }
                        case "number":
                            {
                                float dx = u - 0.5f, dy = v - 0.5f;
                                float r = Mathf.Sqrt(dx * dx * 4 + dy * dy * 4) * 2f;
                                if (r < 0.95f) col = a;
                                if (r < 0.82f) col = b;
                                // cyfra "7" z prostych kresek
                                bool top = v > 0.62f && v < 0.72f && u > 0.42f && u < 0.58f;
                                float diag = (u - 0.42f) - (v - 0.28f) * 0.36f;
                                bool slash = v > 0.28f && v < 0.72f && diag > 0.08f && diag < 0.13f;
                                if (top || slash) col = a;
                                break;
                            }
                        case "tribal":
                            {
                                float s = Mathf.Sin(u * 18f) * 0.25f * (1 - u) + 0.5f;
                                float s2 = Mathf.Sin(u * 18f + 1.5f) * 0.18f * (1 - u) + 0.5f;
                                if (Mathf.Abs(v - s) < 0.05f + 0.07f * u || Mathf.Abs(v - s2) < 0.03f + 0.04f * u) { col = a; }
                                break;
                            }
                        case "camo":
                            {
                                float n = Fbm(u * 2f, v, 4, 77, 3);
                                col = n > 0.62f ? a : n > 0.48f ? b : new Color(0, 0, 0, 0);
                                break;
                            }
                        case "bitcoin":
                            {
                                float dx = (u - 0.5f) * 2f, dy = v - 0.5f;
                                float r = Mathf.Sqrt(dx * dx + dy * dy) * 2f;
                                if (r < 0.9f) col = a;
                                if (r < 0.72f) col = b;
                                bool bar = Mathf.Abs(dx) < 0.07f && Mathf.Abs(dy) < 0.28f;
                                float bx = dx - 0.02f;
                                bool bowl = (Mathf.Abs(Mathf.Sqrt(bx * bx * 2.2f + (dy - 0.11f) * (dy - 0.11f)) - 0.13f) < 0.04f || Mathf.Abs(Mathf.Sqrt(bx * bx * 2.2f + (dy + 0.11f) * (dy + 0.11f)) - 0.14f) < 0.04f) && dx > -0.03f;
                                if (bar || bowl) col = a;
                                break;
                            }
                    }
                    px[y * W + x] = col;
                }
            t.SetPixels32(px); t.Apply(true);
            texCache[key] = t;
            return t;
        }

        /// <summary>Strzałka/ikonka w teksturze (używane na znakach drogowych).</summary>
        public static Texture2D SignTexture(string text, Color bg)
        {
            string key = "sign" + text + bg;
            if (texCache.TryGetValue(key, out var c)) return c;
            const int W = 128, H = 64;
            var t = NewTex(W, H, true, TextureWrapMode.Clamp);
            var px = new Color32[W * H];
            for (int y = 0; y < H; y++)
                for (int x = 0; x < W; x++)
                {
                    bool border = x < 3 || y < 3 || x >= W - 3 || y >= H - 3;
                    bool inner = x >= 6 && y >= 6 && x < W - 6 && y < H - 6 && !(x >= 9 && y >= 9 && x < W - 9 && y < H - 9);
                    Color col = border ? new Color(0.9f, 0.9f, 0.9f) : inner ? new Color(0.95f, 0.95f, 0.95f) : bg;
                    // poziome "linie tekstu"
                    if (!border && !inner && ((y > 36 && y < 44 && x > 20 && x < 108) || (y > 20 && y < 26 && x > 30 && x < 98))) col = Color.white;
                    px[y * W + x] = col;
                }
            t.SetPixels32(px); t.Apply(true);
            texCache[key] = t;
            return t;
        }
    }
}
