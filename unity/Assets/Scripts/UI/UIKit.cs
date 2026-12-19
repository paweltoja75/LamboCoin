using System;
using UnityEngine;
using UnityEngine.Events;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace LamboCoin
{
    /// <summary>Pomocnicze budowanie interfejsu uGUI w kodzie (bez prefabów i scen).</summary>
    public static class UIKit
    {
        public static Font Title, Body;
        public static readonly Color Gold = new Color(1f, 0.8f, 0.2f);
        public static readonly Color Accent = new Color(0.35f, 1f, 0.35f);
        public static readonly Color Pink = new Color(1f, 0.3f, 0.75f);
        public static readonly Color Cyan = new Color(0.35f, 0.85f, 1f);
        public static readonly Color Dark = new Color(0.04f, 0.05f, 0.08f, 0.82f);
        public static readonly Color Card = new Color(0.1f, 0.11f, 0.16f, 0.92f);

        public static void LoadFonts()
        {
            Title = Resources.Load<Font>("Fonts/RussoOne");
            Body = Resources.Load<Font>("Fonts/ChakraPetch");
            var fallback = Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");
            if (Title == null) Title = fallback;
            if (Body == null) Body = Title;
        }

        public static Canvas MakeCanvas(string name, int order)
        {
            var go = new GameObject(name);
            var c = go.AddComponent<Canvas>();
            c.renderMode = RenderMode.ScreenSpaceOverlay;
            c.sortingOrder = order;
            var scaler = go.AddComponent<CanvasScaler>();
            scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            scaler.referenceResolution = new Vector2(1080, 1920);
            scaler.matchWidthOrHeight = 0.35f;
            go.AddComponent<GraphicRaycaster>();
            return c;
        }

        public static void EnsureEventSystem()
        {
            if (UnityEngine.Object.FindAnyObjectByType<EventSystem>() != null) return;
            var go = new GameObject("EventSystem");
            go.AddComponent<EventSystem>();
            go.AddComponent<StandaloneInputModule>();
        }

        public static RectTransform Rect(string name, Transform parent)
        {
            var go = new GameObject(name, typeof(RectTransform));
            go.transform.SetParent(parent, false);
            return (RectTransform)go.transform;
        }

        /// <summary>Kotwice: (minX, minY, maxX, maxY) w 0..1, plus marginesy w pikselach referencyjnych.</summary>
        public static RectTransform Place(this RectTransform r, float ax0, float ay0, float ax1, float ay1, float l = 0, float b = 0, float rr = 0, float t = 0)
        {
            r.anchorMin = new Vector2(ax0, ay0);
            r.anchorMax = new Vector2(ax1, ay1);
            r.offsetMin = new Vector2(l, b);
            r.offsetMax = new Vector2(-rr, -t);
            return r;
        }

        /// <summary>Element o stałym rozmiarze zakotwiczony w punkcie (ax, ay).</summary>
        public static RectTransform At(this RectTransform r, float ax, float ay, float w, float h, float px = 0, float py = 0)
        {
            r.anchorMin = r.anchorMax = new Vector2(ax, ay);
            r.pivot = new Vector2(0.5f, 0.5f);
            r.sizeDelta = new Vector2(w, h);
            r.anchoredPosition = new Vector2(px, py);
            return r;
        }

        public static Image Panel(Transform parent, string name, Color c, Sprite sprite = null, bool raycast = true)
        {
            var r = Rect(name, parent);
            var img = r.gameObject.AddComponent<Image>();
            img.color = c;
            img.sprite = sprite ?? Proc.RoundRect(28);
            img.type = Image.Type.Sliced;
            img.raycastTarget = raycast;
            return img;
        }

        public static Text Label(Transform parent, string text, int size, Color c, TextAnchor align = TextAnchor.MiddleCenter, bool title = true, bool shadow = true)
        {
            var r = Rect("Text", parent);
            var t = r.gameObject.AddComponent<Text>();
            t.font = title ? Title : Body;
            t.text = text;
            t.fontSize = size;
            t.color = c;
            t.alignment = align;
            t.raycastTarget = false;
            t.horizontalOverflow = HorizontalWrapMode.Wrap;
            t.verticalOverflow = VerticalWrapMode.Overflow;
            t.supportRichText = true;
            if (shadow)
            {
                var s = r.gameObject.AddComponent<Shadow>();
                s.effectColor = new Color(0, 0, 0, 0.65f);
                s.effectDistance = new Vector2(3, -4);
            }
            r.Place(0, 0, 1, 1);
            return t;
        }

        public static Button Button(Transform parent, string text, Color bg, Color fg, int size, UnityAction onClick, string name = "Button")
        {
            var img = Panel(parent, name, bg);
            var b = img.gameObject.AddComponent<Button>();
            var colors = b.colors;
            colors.highlightedColor = new Color(1.1f, 1.1f, 1.1f, 1f);
            colors.pressedColor = new Color(0.75f, 0.75f, 0.75f, 1f);
            colors.disabledColor = new Color(0.5f, 0.5f, 0.5f, 0.6f);
            colors.fadeDuration = 0.06f;
            b.colors = colors;
            b.targetGraphic = img;
            b.onClick.AddListener(() => { Sfx.I?.Play("ui_click", 0.6f); });
            if (onClick != null) b.onClick.AddListener(onClick);
            if (!string.IsNullOrEmpty(text))
            {
                var l = Label(img.transform, text, size, fg);
                l.rectTransform.Place(0, 0, 1, 1, 10, 4, 10, 4);
            }
            img.gameObject.AddComponent<PressScale>();
            return b;
        }

        public static void SetText(Button b, string text)
        {
            var t = b.GetComponentInChildren<Text>();
            if (t != null) t.text = text;
        }

        /// <summary>Poziomo przewijana lista (karty tuningu, kategorie).</summary>
        public static RectTransform HScroll(Transform parent, string name, float spacing, out ScrollRect scroll)
        {
            var view = Rect(name, parent);
            var mask = view.gameObject.AddComponent<RectMask2D>();
            var bgImg = view.gameObject.AddComponent<Image>();
            bgImg.color = new Color(0, 0, 0, 0.001f);
            scroll = view.gameObject.AddComponent<ScrollRect>();
            scroll.horizontal = true;
            scroll.vertical = false;
            scroll.movementType = ScrollRect.MovementType.Elastic;
            scroll.inertia = true;
            scroll.decelerationRate = 0.12f;
            scroll.scrollSensitivity = 30f;
            var content = Rect("Content", view);
            content.anchorMin = new Vector2(0, 0);
            content.anchorMax = new Vector2(0, 1);
            content.pivot = new Vector2(0, 0.5f);
            content.offsetMin = Vector2.zero; content.offsetMax = Vector2.zero;
            var hl = content.gameObject.AddComponent<HorizontalLayoutGroup>();
            hl.spacing = spacing;
            hl.padding = new RectOffset(24, 24, 6, 6);
            hl.childAlignment = TextAnchor.MiddleLeft;
            hl.childControlWidth = false; hl.childControlHeight = true;
            hl.childForceExpandWidth = false; hl.childForceExpandHeight = true;
            var fit = content.gameObject.AddComponent<ContentSizeFitter>();
            fit.horizontalFit = ContentSizeFitter.FitMode.PreferredSize;
            scroll.content = content;
            scroll.viewport = view;
            return content;
        }

        public static LayoutElement Sized(Component c, float w, float h = -1)
        {
            var le = c.gameObject.GetComponent<LayoutElement>() ?? c.gameObject.AddComponent<LayoutElement>();
            le.preferredWidth = w;
            le.minWidth = w;
            if (h > 0) { le.preferredHeight = h; le.minHeight = h; }
            return le;
        }

        public static Image CoinIcon(Transform parent, float size)
        {
            var r = Rect("Coin", parent);
            var img = r.gameObject.AddComponent<Image>();
            img.sprite = Proc.Circle();
            img.color = Gold;
            img.raycastTarget = false;
            var inner = Rect("In", r);
            var ii = inner.gameObject.AddComponent<Image>();
            ii.sprite = Proc.Circle();
            ii.color = new Color(1f, 0.62f, 0.1f);
            ii.raycastTarget = false;
            inner.Place(0.18f, 0.18f, 0.82f, 0.82f);
            var l = Label(r, "B", Mathf.RoundToInt(size * 0.55f), new Color(1f, 0.95f, 0.75f), TextAnchor.MiddleCenter, true, false);
            r.sizeDelta = new Vector2(size, size);
            return img;
        }

        public static string Fmt(long v)
        {
            if (v >= 1000000) return (v / 1000000f).ToString("0.##") + "M";
            if (v >= 100000) return (v / 1000f).ToString("0") + "k";
            return v.ToString("N0").Replace(",", " ").Replace("\u00a0", " ");
        }
    }

}
