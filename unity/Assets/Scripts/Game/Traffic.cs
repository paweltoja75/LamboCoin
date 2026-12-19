using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    public enum VKind { Car, Truck, Carrier }

    public class Vehicle
    {
        public VKind kind;
        public string model;
        public int lane;
        public float x, s, speed, baseSpeed;
        public float len, halfW, roofH;
        public bool changing;
        public float changeT, changeDur = 1.1f, blinkT;
        public int dir;                 // -1 lewo, +1 prawo (podczas zmiany pasa)
        public float fromX, toX;
        public bool nearMissDone, passed, landedOn;
        public GameObject go;
        public Transform[] wheels;
        public Material blinkL, blinkR, brake;
        public float wheelAngle;
        public bool jam;
        public float RampStart => s - len * 0.5f;           // tył lawety (początek rampy)
    }

    /// <summary>Ruch uliczny: auta z własną prędkością, zmiany pasów z kierunkowskazem, korki, tiry i lawety.</summary>
    public class Traffic : MonoBehaviour
    {
        public static Traffic I;
        public readonly List<Vehicle> list = new List<Vehicle>();
        readonly Dictionary<string, Stack<GameObject>> pool = new Dictionary<string, Stack<GameObject>>();
        public const float CarrierLen = 15f, RampLen = 6f, DeckH = 2.1f, TruckLen = 11f;

        public static readonly string[] CarModels = { "pchelka", "iskra_gti", "sedan_rs", "kaze_r", "stallion_v8", "stuttgart_9", "sedan_rs", "iskra_gti", "pchelka" };
        static readonly Color[] TrafficPaints =
        {
            new Color(0.85f, 0.85f, 0.88f), new Color(0.08f, 0.08f, 0.1f), new Color(0.55f, 0.57f, 0.6f), new Color(0.7f, 0.05f, 0.05f),
            new Color(0.05f, 0.15f, 0.45f), new Color(0.9f, 0.9f, 0.92f), new Color(0.3f, 0.32f, 0.35f), new Color(0.2f, 0.35f, 0.25f),
        };
        static readonly Color[] TruckPaints = { new Color(0.85f, 0.1f, 0.1f), new Color(0.95f, 0.95f, 0.95f), new Color(0.1f, 0.3f, 0.8f), new Color(1f, 0.6f, 0.05f), new Color(0.15f, 0.55f, 0.25f) };

        void Awake() { I = this; }

        public void Clear()
        {
            foreach (var v in list) Release(v);
            list.Clear();
        }

        void Release(Vehicle v)
        {
            v.go.SetActive(false);
            if (!pool.TryGetValue(v.model + v.go.name, out var st)) pool[v.model + v.go.name] = st = new Stack<GameObject>();
            st.Push(v.go);
        }

        public Vehicle Spawn(VKind kind, int lane, float s, float speed, string model = null)
        {
            var v = new Vehicle { kind = kind, lane = lane, x = World.LaneX(lane), s = s, speed = speed, baseSpeed = speed };
            int paint = Random.Range(0, kind == VKind.Car ? TrafficPaints.Length : TruckPaints.Length);
            v.model = kind == VKind.Car ? (model ?? CarModels[Random.Range(0, CarModels.Length)]) : kind == VKind.Truck ? "truck" : "carrier";
            string key = v.model + "#" + paint;
            GameObject go = null;
            if (pool.TryGetValue(v.model + key, out var st) && st.Count > 0) go = st.Pop();
            if (go == null)
            {
                Color pc = kind == VKind.Car ? TrafficPaints[paint] : TruckPaints[paint];
                var inst = ModelLib.Spawn(v.model, transform, sm =>
                {
                    if (sm.name == "Paint" || sm.name == "Body") return Mats.Shared("traffic_" + v.model + paint, () => ModelLib.StandardFor(new ModelLib.SubMat { name = "Paint", color = pc, roughness = 0.3f }, pc));
                    if (sm.name == "Blinker") return Mats.Emissive(new Color(0.6f, 0.35f, 0.02f), Color.black, 0.8f, true);
                    if (sm.name == "BrakeLight" || sm.name == "Tail") return Mats.Emissive(new Color(0.5f, 0.02f, 0.02f), new Color(0.8f, 0.02f, 0.01f), 0.8f, true);
                    return null;
                });
                go = inst.root;
                go.name = key;
                var wl = new List<Transform>();
                foreach (var kv in inst.parts) if (kv.Key.StartsWith("Wheel_")) wl.Add(kv.Value);
                var holder = go.AddComponent<VehicleParts>();
                holder.wheels = wl.ToArray();
                inst.mats.TryGetValue("Blinker", out holder.blink);
                if (!inst.mats.TryGetValue("BrakeLight", out holder.brake)) inst.mats.TryGetValue("Tail", out holder.brake);
                var b = inst.model != null ? inst.model.bounds : new Bounds(Vector3.zero, new Vector3(1.9f, 1.4f, 4.5f));
                holder.len = b.size.z; holder.halfW = b.size.x * 0.5f; holder.roof = b.max.y;
            }
            go.SetActive(true);
            var p = go.GetComponent<VehicleParts>();
            v.go = go;
            v.wheels = p.wheels;
            v.blinkL = p.blink; v.blinkR = p.blink;
            v.brake = p.brake;
            v.len = kind == VKind.Carrier ? CarrierLen : kind == VKind.Truck ? TruckLen : p.len;
            v.halfW = kind == VKind.Car ? p.halfW : 1.3f;
            v.roofH = kind == VKind.Car ? p.roof : DeckH;
            list.Add(v);
            return v;
        }

        public bool LaneFree(int lane, float sFrom, float sTo, Vehicle except = null)
        {
            foreach (var v in list)
            {
                if (v == except) continue;
                bool inLane = v.lane == lane || (v.changing && Mathf.Abs(v.toX - World.LaneX(lane)) < 0.1f);
                if (!inLane) continue;
                float a = v.s - v.len * 0.5f, b = v.s + v.len * 0.5f;
                if (b > sFrom && a < sTo) return false;
            }
            return true;
        }

        Vehicle AheadInLane(Vehicle me)
        {
            Vehicle best = null;
            float bestD = float.MaxValue;
            foreach (var v in list)
            {
                if (v == me) continue;
                if (Mathf.Abs(v.x - me.x) > 2.2f) continue;
                float d = v.s - me.s;
                if (d > 0 && d < bestD) { bestD = d; best = v; }
            }
            return best;
        }

        /// <summary>Ruch, odstępy, zmiany pasów. playerS = pozycja gracza na trasie, laneChangeRate = częstotliwość zmian pasa.</summary>
        public void Tick(float dt, float playerS, float laneChangeRate, int playerLane)
        {
            for (int i = list.Count - 1; i >= 0; i--)
            {
                var v = list[i];
                if (v.s < playerS - 40f || v.s > playerS + 520f)
                {
                    Release(v);
                    list.RemoveAt(i);
                    continue;
                }
                // trzymanie odstępu
                var ahead = AheadInLane(v);
                float target = v.baseSpeed;
                bool braking = false;
                if (ahead != null)
                {
                    float gap = ahead.s - ahead.len * 0.5f - (v.s + v.len * 0.5f);
                    if (gap < 14f) { target = Mathf.Min(target, ahead.speed - (14f - gap) * 0.4f); braking = true; }
                }
                v.speed = Mathf.MoveTowards(v.speed, Mathf.Max(0, target), dt * (braking ? 14f : 4f));
                v.s += v.speed * dt;
                if (v.brake != null && v.kind == VKind.Car) Mats.SetEmission(v.brake, braking || v.jam ? new Color(2.5f, 0.05f, 0.03f) : new Color(0.8f, 0.02f, 0.01f));

                // zmiana pasa: najpierw migacz (uczciwe ostrzeżenie), potem płynny ruch
                if (v.changing)
                {
                    v.blinkT += dt;
                    if (v.blinkT > 0.9f)
                    {
                        v.changeT += dt / v.changeDur;
                        float k = Mathf.SmoothStep(0, 1, Mathf.Clamp01(v.changeT));
                        v.x = Mathf.Lerp(v.fromX, v.toX, k);
                        if (v.changeT >= 1f) { v.changing = false; v.x = v.toX; SetBlink(v, false); }
                    }
                    if (v.blinkL != null) SetBlink(v, Mathf.Repeat(v.blinkT, 0.5f) < 0.25f);
                }
                else if (v.kind == VKind.Car && !v.jam && laneChangeRate > 0 && Random.value < laneChangeRate * dt)
                {
                    TryChangeLane(v, playerS, playerLane);
                }

                if (v.wheels != null)
                {
                    v.wheelAngle += v.speed * dt / 0.34f * Mathf.Rad2Deg;
                    var q = Quaternion.Euler(v.wheelAngle, 0, 0);
                    foreach (var w in v.wheels) w.localRotation = q;
                }
            }
        }

        void TryChangeLane(Vehicle v, float playerS, int playerLane)
        {
            int dir = Random.value < 0.5f ? -1 : 1;
            int nl = v.lane + dir;
            if (nl < 0 || nl > 2) { dir = -dir; nl = v.lane + dir; }
            if (nl < 0 || nl > 2) return;
            float rel = v.s - playerS;
            // nie wjeżdżamy graczowi przed maskę zbyt blisko – to byłoby nieuczciwe
            if (nl == playerLane && rel > -5f && rel < 55f) return;
            if (!LaneFree(nl, v.s - v.len - 10f, v.s + v.len + 12f, v)) return;
            v.changing = true;
            v.changeT = 0;
            v.blinkT = 0;
            v.dir = dir;
            v.fromX = v.x;
            v.toX = World.LaneX(nl);
            v.lane = nl;
        }

        void SetBlink(Vehicle v, bool on)
        {
            if (v.blinkL != null) Mats.SetEmission(v.blinkL, on ? new Color(3f, 1.4f, 0.05f) : Color.black);
        }

        public void Render(World w)
        {
            foreach (var v in list)
            {
                float yaw = 0;
                if (v.changing && v.blinkT > 0.9f) yaw = Mathf.Sin(Mathf.Clamp01(v.changeT) * Mathf.PI) * 6f * Mathf.Sign(v.toX - v.fromX);
                w.Place(v.go.transform, v.x, 0, v.s - w.dist, yaw);
            }
        }
    }

}
