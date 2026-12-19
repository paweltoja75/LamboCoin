using UnityEngine;
using UnityEngine.EventSystems;

namespace LamboCoin
{
    public enum SwipeDir { None, Left, Right, Up, Down, Tap }

    /// <summary>Gesty: przesunięcie palcem (próg zależny od DPI) albo klawiatura/mysz w edytorze.</summary>
    public static class Swipe
    {
        static Vector2 start;
        static bool tracking, fired;
        static float startTime;

        static float Threshold => (Screen.dpi > 0 ? Screen.dpi : 320f) * 0.18f; // ~4.5 mm

        public static SwipeDir Read()
        {
            if (Input.GetKeyDown(KeyCode.LeftArrow) || Input.GetKeyDown(KeyCode.A)) return SwipeDir.Left;
            if (Input.GetKeyDown(KeyCode.RightArrow) || Input.GetKeyDown(KeyCode.D)) return SwipeDir.Right;
            if (Input.GetKeyDown(KeyCode.UpArrow) || Input.GetKeyDown(KeyCode.W) || Input.GetKeyDown(KeyCode.Space)) return SwipeDir.Up;
            if (Input.GetKeyDown(KeyCode.DownArrow) || Input.GetKeyDown(KeyCode.S)) return SwipeDir.Down;

            bool down, held, up;
            Vector2 pos;
            int fingerId = -1;
            if (Input.touchCount > 0)
            {
                var t = Input.GetTouch(0);
                pos = t.position;
                fingerId = t.fingerId;
                down = t.phase == TouchPhase.Began;
                up = t.phase == TouchPhase.Ended || t.phase == TouchPhase.Canceled;
                held = !down && !up;
            }
            else
            {
                pos = Input.mousePosition;
                down = Input.GetMouseButtonDown(0);
                up = Input.GetMouseButtonUp(0);
                held = Input.GetMouseButton(0) && !down;
            }

            if (down)
            {
                // dotyk na przycisku UI (pauza itp.) nie jest gestem
                if (EventSystem.current != null && (fingerId >= 0 ? EventSystem.current.IsPointerOverGameObject(fingerId) : EventSystem.current.IsPointerOverGameObject()))
                {
                    tracking = false;
                    return SwipeDir.None;
                }
                start = pos; tracking = true; fired = false; startTime = Time.unscaledTime;
                return SwipeDir.None;
            }
            if (!tracking) return SwipeDir.None;
            Vector2 d = pos - start;
            if ((held || up) && !fired && d.magnitude > Threshold)
            {
                fired = true;
                if (Mathf.Abs(d.x) > Mathf.Abs(d.y)) return d.x < 0 ? SwipeDir.Left : SwipeDir.Right;
                return d.y > 0 ? SwipeDir.Up : SwipeDir.Down;
            }
            if (up)
            {
                tracking = false;
                if (!fired && Time.unscaledTime - startTime < 0.25f) return SwipeDir.Tap;
            }
            return SwipeDir.None;
        }
    }
}
