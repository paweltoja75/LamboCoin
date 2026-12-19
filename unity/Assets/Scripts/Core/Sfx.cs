using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    /// <summary>Dźwięk: silnik z biegami (pitch wg obrotów), muzyka, efekty, pętle (pisk, dron, Tesla).</summary>
    public class Sfx : MonoBehaviour
    {
        public static Sfx I;
        readonly Dictionary<string, AudioClip> clips = new Dictionary<string, AudioClip>();
        AudioSource music, engine, screech, drone, tesla;
        readonly List<AudioSource> oneShots = new List<AudioSource>();
        int nextShot;
        string engineClip = "";
        string musicClip = "";
        public int gear = 1;
        float lastGearSpeed;

        void Awake()
        {
            I = this;
            music = NewSource(true, 0.55f);
            engine = NewSource(true, 0.5f);
            screech = NewSource(true, 0f);
            drone = NewSource(true, 0f);
            tesla = NewSource(true, 0f);
            for (int i = 0; i < 10; i++) oneShots.Add(NewSource(false, 1f));
        }

        AudioSource NewSource(bool loop, float vol)
        {
            var s = gameObject.AddComponent<AudioSource>();
            s.loop = loop;
            s.volume = vol;
            s.playOnAwake = false;
            s.spatialBlend = 0f;
            return s;
        }

        public AudioClip Clip(string name)
        {
            if (!clips.TryGetValue(name, out var c))
            {
                c = Resources.Load<AudioClip>("Audio/" + name);
                clips[name] = c;
            }
            return c;
        }

        public static bool SfxOn => Save.D == null || Save.D.sfx;

        public void Play(string name, float vol = 1f, float pitch = 1f)
        {
            if (!SfxOn) return;
            var c = Clip(name);
            if (c == null) return;
            var s = oneShots[nextShot];
            nextShot = (nextShot + 1) % oneShots.Count;
            s.pitch = pitch;
            s.volume = vol;
            s.clip = c;
            s.Play();
        }

        public void Music(string name)
        {
            if (Save.D != null && !Save.D.music) { music.Stop(); musicClip = ""; return; }
            if (musicClip == name && music.isPlaying) return;
            musicClip = name;
            music.clip = Clip(name);
            if (music.clip != null) music.Play();
        }

        public void RefreshMusic()
        {
            var m = musicClip;
            musicClip = "";
            if (!string.IsNullOrEmpty(m)) Music(m);
        }

        public void EngineSound(string exhaustSound)
        {
            string n = "engine_" + exhaustSound;
            if (engineClip == n) return;
            engineClip = n;
            engine.clip = Clip(n);
            if (engine.clip != null && SfxOn) engine.Play();
        }

        public void EngineOn(bool on, float vol = 0.5f)
        {
            if (!SfxOn) on = false;
            engine.volume = on ? vol : 0f;
            if (on && !engine.isPlaying && engine.clip != null) engine.Play();
            if (!on) engine.Stop();
        }

        /// <summary>
        /// Symulacja skrzyni biegów: obroty rosną w obrębie biegu, przy zmianie spadają.
        /// Zwraca true w chwili zmiany biegu (strzał z wydechu).
        /// </summary>
        public bool EngineTick(float speed, float throttle, float dt)
        {
            float[] gears = { 0, 14, 24, 34, 45, 57, 72, 999 };
            int g = 1;
            while (g < gears.Length - 1 && speed > gears[g]) g++;
            bool shifted = g > gear && speed > lastGearSpeed;
            gear = g;
            lastGearSpeed = speed;
            float lo = gears[g - 1], hi = Mathf.Min(gears[g], 90f);
            float frac = Mathf.Clamp01((speed - lo) / Mathf.Max(1f, hi - lo));
            float target = 0.72f + frac * 0.75f + throttle * 0.05f;
            engine.pitch = Mathf.Lerp(engine.pitch <= 0.01f ? target : engine.pitch, target, dt * (shifted ? 30f : 8f));
            return shifted;
        }

        public void SetLoop(string which, float vol, float pitch = 1f)
        {
            AudioSource s = which == "screech" ? screech : which == "drone" ? drone : tesla;
            string clip = which == "screech" ? "screech" : which == "drone" ? "drone" : "tesla_hum";
            if (!SfxOn) vol = 0;
            if (vol > 0.001f)
            {
                if (s.clip == null) s.clip = Clip(clip);
                if (!s.isPlaying && s.clip != null) s.Play();
            }
            s.volume = Mathf.MoveTowards(s.volume, vol, Time.unscaledDeltaTime * 3f);
            s.pitch = pitch;
            if (s.volume <= 0.001f && s.isPlaying) s.Stop();
        }

        public void StopLoops()
        {
            screech.Stop(); drone.Stop(); tesla.Stop();
            screech.volume = drone.volume = tesla.volume = 0;
        }

        public static void Haptic()
        {
#if UNITY_ANDROID || UNITY_IOS
            if (Save.D != null && Save.D.haptics) Handheld.Vibrate();
#endif
        }
    }
}
