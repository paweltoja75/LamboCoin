using UnityEngine;

namespace LamboCoin
{
    /// <summary>Pulsowanie (np. przycisk JEDŹ, mnożnik).</summary>
    public class Pulse : MonoBehaviour
    {
        public float amount = 0.05f, speed = 3f;
        void Update()
        {
            float s = 1f + Mathf.Sin(Time.unscaledTime * speed) * amount;
            transform.localScale = new Vector3(s, s, 1);
        }
    }
}
