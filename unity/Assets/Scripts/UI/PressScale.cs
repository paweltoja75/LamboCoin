using UnityEngine;
using UnityEngine.EventSystems;

namespace LamboCoin
{
    /// <summary>Przycisk lekko się zmniejsza po naciśnięciu (sprężysty feedback).</summary>
    public class PressScale : MonoBehaviour, IPointerDownHandler, IPointerUpHandler, IPointerExitHandler
    {
        float target = 1f;
        public void OnPointerDown(PointerEventData e) { target = 0.93f; }
        public void OnPointerUp(PointerEventData e) { target = 1f; }
        public void OnPointerExit(PointerEventData e) { target = 1f; }
        void Update()
        {
            float s = Mathf.Lerp(transform.localScale.x, target, Time.unscaledDeltaTime * 18f);
            transform.localScale = new Vector3(s, s, 1);
        }
    }
}
