using System.Collections.Generic;
using UnityEngine;

namespace LamboCoin
{
    /// <summary>Efekty cząsteczkowe budowane w kodzie (bez prefabów).</summary>
    public static class Fx
    {
        static ParticleSystem coinBurst, sparks, dust, confetti, boom, speedLines, airTrail;
        static Transform root;

        static ParticleSystem Make(string name, Transform parent, bool additive, Texture tex, bool worldSpace = true)
        {
            var go = new GameObject(name);
            go.transform.SetParent(parent, false);
            var ps = go.AddComponent<ParticleSystem>();
            ps.Stop(true, ParticleSystemStopBehavior.StopEmittingAndClear);
            var main = ps.main;
            main.playOnAwake = false;
            main.simulationSpace = worldSpace ? ParticleSystemSimulationSpace.World : ParticleSystemSimulationSpace.Local;
            main.maxParticles = 400;
            var em = ps.emission;
            em.rateOverTime = 0;
            var shape = ps.shape;
            shape.enabled = false;
            var r = go.GetComponent<ParticleSystemRenderer>();
            r.sharedMaterial = Mats.Particle(additive, tex);
            r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
            r.receiveShadows = false;
            ps.Play();
            return ps;
        }

        static AnimationCurve Curve(params float[] kv)
        {
            var c = new AnimationCurve();
            for (int i = 0; i + 1 < kv.Length; i += 2) c.AddKey(kv[i], kv[i + 1]);
            return c;
        }

        static Gradient Grad(Color a, Color b, float alphaEnd = 0f)
        {
            var g = new Gradient();
            g.SetKeys(new[] { new GradientColorKey(a, 0), new GradientColorKey(b, 1) },
                new[] { new GradientAlphaKey(1, 0), new GradientAlphaKey(1, 0.4f), new GradientAlphaKey(alphaEnd, 1) });
            return g;
        }

        public static void Init(Transform parent)
        {
            root = new GameObject("FX").transform;
            root.SetParent(parent, false);

            coinBurst = Make("CoinBurst", root, true, Proc.SoftDot());
            var m = coinBurst.main;
            m.startLifetime = new ParticleSystem.MinMaxCurve(0.25f, 0.5f);
            m.startSpeed = new ParticleSystem.MinMaxCurve(2f, 6f);
            m.startSize = new ParticleSystem.MinMaxCurve(0.12f, 0.3f);
            m.startColor = new ParticleSystem.MinMaxGradient(new Color(1f, 0.85f, 0.2f), new Color(1f, 1f, 0.6f));
            m.gravityModifier = 0.6f;
            var col = coinBurst.colorOverLifetime; col.enabled = true; col.color = Grad(Color.white, new Color(1, 0.6f, 0.1f));
            var sz = coinBurst.sizeOverLifetime; sz.enabled = true; sz.size = new ParticleSystem.MinMaxCurve(1f, Curve(0, 1, 1, 0));

            sparks = Make("Sparks", root, true, Proc.SoftDot());
            m = sparks.main;
            m.startLifetime = new ParticleSystem.MinMaxCurve(0.2f, 0.6f);
            m.startSpeed = new ParticleSystem.MinMaxCurve(4f, 12f);
            m.startSize = new ParticleSystem.MinMaxCurve(0.05f, 0.12f);
            m.startColor = new ParticleSystem.MinMaxGradient(new Color(1f, 0.6f, 0.1f), new Color(1f, 0.9f, 0.5f));
            m.gravityModifier = 1.5f;
            var sr = sparks.GetComponent<ParticleSystemRenderer>();
            sr.renderMode = ParticleSystemRenderMode.Stretch; sr.velocityScale = 0.06f; sr.lengthScale = 1.5f;

            dust = Make("Dust", root, false, Proc.Smoke());
            m = dust.main;
            m.startLifetime = new ParticleSystem.MinMaxCurve(0.6f, 1.2f);
            m.startSpeed = new ParticleSystem.MinMaxCurve(1f, 4f);
            m.startSize = new ParticleSystem.MinMaxCurve(0.8f, 1.8f);
            m.startColor = new ParticleSystem.MinMaxGradient(new Color(0.75f, 0.72f, 0.68f, 0.5f));
            col = dust.colorOverLifetime; col.enabled = true; col.color = Grad(Color.white, Color.white);
            sz = dust.sizeOverLifetime; sz.enabled = true; sz.size = new ParticleSystem.MinMaxCurve(1f, Curve(0, 0.5f, 1, 1.6f));

            confetti = Make("Confetti", root, false, Proc.SoftDot());
            m = confetti.main;
            m.startLifetime = new ParticleSystem.MinMaxCurve(1.2f, 2.2f);
            m.startSpeed = new ParticleSystem.MinMaxCurve(4f, 9f);
            m.startSize = new ParticleSystem.MinMaxCurve(0.08f, 0.18f);
            var cg = new Gradient();
            cg.SetKeys(new[] { new GradientColorKey(new Color(1, 0.2f, 0.4f), 0), new GradientColorKey(new Color(1, 0.85f, 0.1f), 0.33f), new GradientColorKey(new Color(0.2f, 0.9f, 1f), 0.66f), new GradientColorKey(new Color(0.4f, 1f, 0.3f), 1) },
                new[] { new GradientAlphaKey(1, 0), new GradientAlphaKey(1, 1) });
            m.startColor = new ParticleSystem.MinMaxGradient(cg) { mode = ParticleSystemGradientMode.RandomColor };
            m.gravityModifier = 0.8f;

            boom = Make("Boom", root, true, Proc.Smoke());
            m = boom.main;
            m.startLifetime = new ParticleSystem.MinMaxCurve(0.4f, 0.9f);
            m.startSpeed = new ParticleSystem.MinMaxCurve(2f, 7f);
            m.startSize = new ParticleSystem.MinMaxCurve(1f, 2.5f);
            m.startColor = new ParticleSystem.MinMaxGradient(new Color(1f, 0.5f, 0.1f), new Color(1f, 0.85f, 0.4f));
            col = boom.colorOverLifetime; col.enabled = true; col.color = Grad(Color.white, new Color(0.3f, 0.1f, 0.05f));
        }

        static void EmitAt(ParticleSystem ps, Vector3 pos, int n, Vector3? vel = null)
        {
            if (ps == null) return;
            var ep = new ParticleSystem.EmitParams { position = pos, applyShapeToPosition = false };
            for (int i = 0; i < n; i++)
            {
                var dir = Random.onUnitSphere;
                dir.y = Mathf.Abs(dir.y);
                ep.velocity = (vel ?? Vector3.zero) + dir * Random.Range(ps.main.startSpeed.constantMin, ps.main.startSpeed.constantMax);
                ps.Emit(ep, 1);
            }
        }

        public static void Coin(Vector3 pos) => EmitAt(coinBurst, pos, 10);
        public static void Sparks(Vector3 pos, int n = 25) => EmitAt(sparks, pos, n);
        public static void Dust(Vector3 pos, int n = 12) => EmitAt(dust, pos, n);
        public static void Confetti(Vector3 pos, int n = 80) => EmitAt(confetti, pos, n, Vector3.up * 3f);
        public static void Boom(Vector3 pos) { EmitAt(boom, pos, 30); EmitAt(sparks, pos, 40); }

        /// <summary>Płomienie z wydechu: system lokalny względem auta, emitowany w punktach rur.</summary>
        public static ParticleSystem ExhaustFlames(Transform car, List<Vector3> points)
        {
            var ps = Make("Flames", car, true, Proc.SoftDot(), false);
            var m = ps.main;
            m.startLifetime = new ParticleSystem.MinMaxCurve(0.08f, 0.18f);
            m.startSpeed = new ParticleSystem.MinMaxCurve(0f, 0f);
            m.startSize = new ParticleSystem.MinMaxCurve(0.18f, 0.38f);
            m.startColor = new ParticleSystem.MinMaxGradient(new Color(1f, 0.45f, 0.05f), new Color(1f, 0.85f, 0.3f));
            var col = ps.colorOverLifetime; col.enabled = true; col.color = Grad(new Color(1, 1, 0.9f), new Color(1, 0.2f, 0f));
            var sz = ps.sizeOverLifetime; sz.enabled = true; sz.size = new ParticleSystem.MinMaxCurve(1f, Curve(0, 0.6f, 0.3f, 1.2f, 1, 0.2f));
            var holder = ps.gameObject.AddComponent<FlamePoints>();
            holder.points = points;
            return ps;
        }

        public static void Flame(ParticleSystem ps, int perPipe)
        {
            if (ps == null) return;
            var fp = ps.GetComponent<FlamePoints>();
            if (fp == null) return;
            var ep = new ParticleSystem.EmitParams { applyShapeToPosition = false };
            foreach (var p in fp.points)
                for (int i = 0; i < perPipe; i++)
                {
                    ep.position = p + new Vector3(Random.Range(-0.03f, 0.03f), Random.Range(-0.02f, 0.02f), -0.05f);
                    ep.velocity = new Vector3(Random.Range(-0.3f, 0.3f), Random.Range(0f, 0.4f), -Random.Range(3f, 7f));
                    ps.Emit(ep, 1);
                }
        }

        public static ParticleSystem TireSmoke(Transform car, Vector3 local)
        {
            var ps = Make("TireSmoke", car, false, Proc.Smoke());
            ps.transform.localPosition = local;
            var m = ps.main;
            m.startLifetime = new ParticleSystem.MinMaxCurve(0.8f, 1.6f);
            m.startSpeed = new ParticleSystem.MinMaxCurve(0.5f, 2f);
            m.startSize = new ParticleSystem.MinMaxCurve(0.6f, 1.4f);
            m.startColor = new ParticleSystem.MinMaxGradient(new Color(0.92f, 0.92f, 0.95f, 0.55f));
            var col = ps.colorOverLifetime; col.enabled = true; col.color = Grad(Color.white, Color.white);
            var sz = ps.sizeOverLifetime; sz.enabled = true; sz.size = new ParticleSystem.MinMaxCurve(1f, Curve(0, 0.4f, 1, 2.5f));
            var shape = ps.shape; shape.enabled = true; shape.shapeType = ParticleSystemShapeType.Sphere; shape.radius = 0.2f;
            var vel = ps.velocityOverLifetime; vel.enabled = true; vel.space = ParticleSystemSimulationSpace.World;
            vel.x = new ParticleSystem.MinMaxCurve(0f); vel.y = new ParticleSystem.MinMaxCurve(0.6f); vel.z = new ParticleSystem.MinMaxCurve(-6f);
            return ps;
        }

        /// <summary>Linie prędkości przed kamerą (rosną z prędkością).</summary>
        public static ParticleSystem SpeedLines(Transform cam)
        {
            var ps = Make("SpeedLines", cam, true, Proc.SoftDot(), false);
            ps.transform.localPosition = new Vector3(0, 0, 30);
            var m = ps.main;
            m.startLifetime = 0.5f;
            m.startSpeed = new ParticleSystem.MinMaxCurve(-70f, -50f);
            m.startSize = new ParticleSystem.MinMaxCurve(0.04f, 0.09f);
            m.startColor = new ParticleSystem.MinMaxGradient(new Color(1, 1, 1, 0.35f));
            var shape = ps.shape; shape.enabled = true; shape.shapeType = ParticleSystemShapeType.Cone; shape.angle = 0f; shape.radius = 9f; shape.radiusThickness = 0.35f;
            var r = ps.GetComponent<ParticleSystemRenderer>();
            r.renderMode = ParticleSystemRenderMode.Stretch; r.velocityScale = 0.08f; r.lengthScale = 2f;
            speedLines = ps;
            return ps;
        }

        public static void SetSpeedLines(float amount)
        {
            if (speedLines == null) return;
            var em = speedLines.emission;
            em.rateOverTime = Mathf.Max(0, amount) * 90f;
        }

        /// <summary>Biały dym pod kołami latającej Tesli + smuga hiper-doładowania.</summary>
        public static ParticleSystem HoverSmoke(Transform car)
        {
            var ps = Make("HoverSmoke", car, false, Proc.Smoke());
            var m = ps.main;
            m.startLifetime = new ParticleSystem.MinMaxCurve(0.4f, 0.9f);
            m.startSpeed = new ParticleSystem.MinMaxCurve(0.2f, 1f);
            m.startSize = new ParticleSystem.MinMaxCurve(0.5f, 1.1f);
            m.startColor = new ParticleSystem.MinMaxGradient(new Color(1, 1, 1, 0.65f));
            var col = ps.colorOverLifetime; col.enabled = true; col.color = Grad(Color.white, new Color(0.8f, 0.9f, 1f));
            var sz = ps.sizeOverLifetime; sz.enabled = true; sz.size = new ParticleSystem.MinMaxCurve(1f, Curve(0, 0.5f, 1, 2f));
            var shape = ps.shape; shape.enabled = true; shape.shapeType = ParticleSystemShapeType.Box; shape.scale = new Vector3(1.8f, 0.1f, 3.6f);
            var vel = ps.velocityOverLifetime; vel.enabled = true; vel.space = ParticleSystemSimulationSpace.World;
            vel.x = new ParticleSystem.MinMaxCurve(0f); vel.y = new ParticleSystem.MinMaxCurve(-1.5f); vel.z = new ParticleSystem.MinMaxCurve(-14f);
            var em = ps.emission; em.rateOverTime = 0;
            return ps;
        }
    }

}
