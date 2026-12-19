using UnityEngine;

namespace LamboCoin
{
    /// <summary>Kamera: pościgowa w trakcie jazdy (niska, FOV rośnie z prędkością), orbitująca w garażu.</summary>
    public class CameraRig : MonoBehaviour
    {
        public static CameraRig I;
        public Camera cam;
        public enum Mode { Garage, Run, Crash }
        public Mode mode = Mode.Garage;
        static float shake;
        Vector3 smoothPos, smoothLook;
        float fov = 60f;

        // garaż
        public Vector3 orbitTarget = new Vector3(0, 0.6f, 0);
        public float orbitYaw = 215f, orbitPitch = 12f, orbitDist = 7.2f;
        float targetYaw = 215f, targetPitch = 12f, targetDist = 7.2f;
        Vector3 targetOrbit = new Vector3(0, 0.6f, 0);
        public bool autoSpin = true;
        float idleTime;

        void Awake() { I = this; }

        public static void Shake(float amount) { shake = Mathf.Max(shake, amount); }

        public void Focus(Vector3 target, float yaw, float pitch, float dist)
        {
            targetOrbit = target; targetYaw = yaw; targetPitch = pitch; targetDist = dist;
            idleTime = 0;
        }

        public void SnapGarage()
        {
            mode = Mode.Garage;
            orbitTarget = targetOrbit; orbitYaw = targetYaw; orbitPitch = targetPitch; orbitDist = targetDist;
        }

        public void Drag(Vector2 delta)
        {
            targetYaw += delta.x * 0.25f;
            targetPitch = Mathf.Clamp(targetPitch - delta.y * 0.15f, 2f, 40f);
            idleTime = 0;
        }

        public void SnapRun()
        {
            mode = Mode.Run;
            smoothPos = new Vector3(0, 3.4f, -8.5f);
            smoothLook = new Vector3(0, 1.2f, 14f);
        }

        void LateUpdate()
        {
            float dt = Time.unscaledDeltaTime;
            shake = Mathf.MoveTowards(shake, 0, dt * 1.8f);
            Vector3 jitter = shake > 0 ? Random.insideUnitSphere * shake * 0.25f : Vector3.zero;

            if (mode == Mode.Garage)
            {
                idleTime += dt;
                if (autoSpin && idleTime > 4f) targetYaw += dt * 9f;
                orbitYaw = Mathf.LerpAngle(orbitYaw, targetYaw, dt * 3f);
                orbitPitch = Mathf.Lerp(orbitPitch, targetPitch, dt * 3f);
                orbitDist = Mathf.Lerp(orbitDist, targetDist, dt * 3f);
                orbitTarget = Vector3.Lerp(orbitTarget, targetOrbit, dt * 3f);
                var rot = Quaternion.Euler(orbitPitch, orbitYaw, 0);
                transform.position = orbitTarget + rot * new Vector3(0, 0, -orbitDist) + jitter;
                transform.LookAt(orbitTarget);
                fov = Mathf.Lerp(fov, 42f, dt * 3f);
                cam.fieldOfView = fov;
                return;
            }

            var run = Run.I;
            if (run == null) return;
            float x = run.x, y = run.y;
            bool tesla = run.teslaT > 0;
            float speedK = Mathf.Clamp01((run.V - 24f) / 46f);
            float air = Mathf.Clamp01(y / 6f);
            Vector3 desiredPos = new Vector3(x * 0.7f, 3.3f + y * 0.75f + air * 1.2f + (tesla ? 1.0f : 0f), -8.2f - speedK * 1.2f - air * 2f);
            Vector3 desiredLook = new Vector3(x * 0.45f, 1.1f + y * 0.8f, 14f + speedK * 4f);
            if (mode == Mode.Crash) { desiredPos = new Vector3(x + 5f, 3f, -7f); desiredLook = new Vector3(x, 0.8f, 1f); }
            float k = mode == Mode.Crash ? 2f : 7f;
            smoothPos = Vector3.Lerp(smoothPos, desiredPos, dt * k);
            smoothLook = Vector3.Lerp(smoothLook, desiredLook, dt * k);
            var w = World.I;
            Vector3 p = w.WorldPos(smoothPos.x, smoothPos.y, smoothPos.z);
            Vector3 l = w.WorldPos(smoothLook.x, smoothLook.y, smoothLook.z);
            transform.position = p + jitter;
            // w zakręcie kamera lekko się przechyla (drift)
            float roll = -Mathf.Sign(w.curve) * run.driftAmount * 4f;
            transform.rotation = Quaternion.LookRotation(l - p, Vector3.up) * Quaternion.Euler(0, 0, roll);
            float targetFov = 58f + speedK * 14f + (tesla ? 6f : 0f) + air * 4f;
            fov = Mathf.Lerp(fov, targetFov, dt * 2f);
            cam.fieldOfView = fov;
        }
    }
}
