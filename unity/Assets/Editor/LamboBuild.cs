using System;
using System.IO;
using UnityEditor;
using UnityEditor.Build;
using UnityEditor.Build.Reporting;
using UnityEngine;
using UnityEngine.Rendering;

namespace LamboCoin.EditorTools
{
    /// <summary>
    /// Build Androida (używany przez GitHub Actions / GameCI: -executeMethod LamboCoin.EditorTools.LamboBuild.BuildAndroid)
    /// oraz generowanie bazowych materiałów URP w Assets/Resources/Generated.
    /// W edytorze: menu LamboCoin.
    /// </summary>
    [InitializeOnLoad]
    public static class LamboBuild
    {
        const string GenDir = "Assets/Resources/Generated";

        static LamboBuild()
        {
            EditorApplication.delayCall += () =>
            {
                if (!File.Exists(GenDir + "/Lit.mat")) GenerateMaterials();
            };
        }

        [MenuItem("LamboCoin/Generuj materiały")]
        public static void GenerateMaterials()
        {
            if (!AssetDatabase.IsValidFolder("Assets/Resources")) AssetDatabase.CreateFolder("Assets", "Resources");
            if (!AssetDatabase.IsValidFolder(GenDir)) AssetDatabase.CreateFolder("Assets/Resources", "Generated");

            var lit = Shader.Find("Universal Render Pipeline/Lit");
            var unlit = Shader.Find("Universal Render Pipeline/Unlit");
            var particles = Shader.Find("Universal Render Pipeline/Particles/Unlit");
            if (lit == null || unlit == null || particles == null)
                throw new Exception("LamboCoin: brak shaderów URP – czy pakiet URP jest zainstalowany?");

            var m = new Material(lit);
            m.SetFloat("_Smoothness", 0.5f);
            SaveMat(m, "Lit");

            m = new Material(lit);
            m.EnableKeyword("_EMISSION");
            m.SetColor("_EmissionColor", Color.white);
            m.globalIlluminationFlags = MaterialGlobalIlluminationFlags.None;
            SaveMat(m, "LitEmissive");

            m = new Material(lit);
            MakeTransparent(m, false);
            SaveMat(m, "LitTransparent");

            m = new Material(unlit);
            SaveMat(m, "Unlit");

            m = new Material(unlit);
            MakeTransparent(m, false);
            SaveMat(m, "UnlitTransparent");

            m = new Material(particles);
            MakeTransparent(m, true);
            SaveMat(m, "ParticleAdd");

            m = new Material(particles);
            MakeTransparent(m, false);
            SaveMat(m, "ParticleAlpha");

            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            Debug.Log("LamboCoin: materiały wygenerowane w " + GenDir);
        }

        static void MakeTransparent(Material m, bool additive)
        {
            m.SetFloat("_Surface", 1f);
            m.SetFloat("_Blend", additive ? 2f : 0f);
            m.SetFloat("_SrcBlend", (float)BlendMode.SrcAlpha);
            m.SetFloat("_DstBlend", additive ? (float)BlendMode.One : (float)BlendMode.OneMinusSrcAlpha);
            m.SetFloat("_SrcBlendAlpha", (float)BlendMode.One);
            m.SetFloat("_DstBlendAlpha", additive ? (float)BlendMode.One : (float)BlendMode.OneMinusSrcAlpha);
            m.SetFloat("_ZWrite", 0f);
            m.SetFloat("_AlphaClip", 0f);
            m.EnableKeyword("_SURFACE_TYPE_TRANSPARENT");
            m.DisableKeyword("_ALPHATEST_ON");
            m.SetOverrideTag("RenderType", "Transparent");
            m.renderQueue = (int)RenderQueue.Transparent;
            m.SetShaderPassEnabled("ShadowCaster", false);
            m.SetShaderPassEnabled("DepthOnly", false);
        }

        static void SaveMat(Material m, string name)
        {
            string path = GenDir + "/" + name + ".mat";
            var existing = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (existing != null)
            {
                existing.shader = m.shader;
                existing.CopyPropertiesFromMaterial(m);
                existing.shaderKeywords = m.shaderKeywords;
                existing.renderQueue = m.renderQueue;
                EditorUtility.SetDirty(existing);
            }
            else AssetDatabase.CreateAsset(m, path);
        }

        static string Arg(string name, string def = null)
        {
            var args = Environment.GetCommandLineArgs();
            for (int i = 0; i < args.Length - 1; i++)
                if (args[i] == name) return args[i + 1];
            return def;
        }

        public static void ConfigurePlayer()
        {
            int build = 1;
            int.TryParse(Environment.GetEnvironmentVariable("GITHUB_RUN_NUMBER") ?? "1", out build);
            PlayerSettings.companyName = "Saz";
            PlayerSettings.productName = "LamboCoin";
            PlayerSettings.SetApplicationIdentifier(NamedBuildTarget.Android, "com.saz.lambocoin3d");
            PlayerSettings.bundleVersion = "0.1." + build;
            PlayerSettings.Android.bundleVersionCode = Math.Max(1, build);
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel26;
            PlayerSettings.SetScriptingBackend(NamedBuildTarget.Android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.Portrait;
            PlayerSettings.allowedAutorotateToLandscapeLeft = false;
            PlayerSettings.allowedAutorotateToLandscapeRight = false;
            PlayerSettings.allowedAutorotateToPortraitUpsideDown = false;
            PlayerSettings.colorSpace = ColorSpace.Linear;
            PlayerSettings.SplashScreen.show = false;
            PlayerSettings.SplashScreen.showUnityLogo = false;
            PlayerSettings.Android.renderOutsideSafeArea = true;

            // Stały klucz: każdy nowy APK instaluje się jako aktualizacja poprzedniego (zapis gry zostaje)
            string ks = Path.GetFullPath(Path.Combine(Application.dataPath, "..", "Keystore", "lambocoin.keystore"));
            if (File.Exists(ks))
            {
                PlayerSettings.Android.useCustomKeystore = true;
                PlayerSettings.Android.keystoreName = ks;
                PlayerSettings.Android.keystorePass = "android";
                PlayerSettings.Android.keyaliasName = "androiddebugkey";
                PlayerSettings.Android.keyaliasPass = "android";
            }

            var icon = AssetDatabase.LoadAssetAtPath<Texture2D>("Assets/Icon/icon.png");
            if (icon != null) PlayerSettings.SetIcons(NamedBuildTarget.Unknown, new[] { icon }, IconKind.Any);
        }

        [MenuItem("LamboCoin/Zbuduj APK")]
        public static void BuildAndroid()
        {
            GenerateMaterials();
            ConfigurePlayer();
            string path = Arg("-customBuildPath", "Build/Android/LamboCoin.apk");
            if (!path.EndsWith(".apk")) path = Path.Combine(path, "LamboCoin.apk");
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(path)));
            EditorUserBuildSettings.buildAppBundle = false;
            var scenes = Array.ConvertAll(EditorBuildSettings.scenes, s => s.path);
            var opts = new BuildPlayerOptions
            {
                scenes = scenes,
                locationPathName = path,
                target = BuildTarget.Android,
                targetGroup = BuildTargetGroup.Android,
                options = BuildOptions.None,
            };
            var report = BuildPipeline.BuildPlayer(opts);
            Debug.Log($"LamboCoin: build {report.summary.result}, {report.summary.totalSize / 1048576f:0.0} MB, błędy: {report.summary.totalErrors}");
            if (report.summary.result != BuildResult.Succeeded)
            {
                if (Application.isBatchMode) EditorApplication.Exit(1);
                throw new Exception("LamboCoin: build nieudany");
            }
        }
    }

    /// <summary>Ustawienia importu: muzyka strumieniowo, efekty dekompresowane (bez opóźnień).</summary>
    public class LamboAssetImport : AssetPostprocessor
    {
        void OnPreprocessAudio()
        {
            var imp = (AudioImporter)assetImporter;
            var s = imp.defaultSampleSettings;
            bool music = assetPath.Contains("music_");
            s.loadType = music ? AudioClipLoadType.Streaming : AudioClipLoadType.DecompressOnLoad;
            s.compressionFormat = music ? AudioCompressionFormat.Vorbis : AudioCompressionFormat.ADPCM;
            s.quality = music ? 0.6f : 1f;
            imp.defaultSampleSettings = s;
            imp.loadInBackground = music;
        }

        void OnPreprocessTexture()
        {
            if (!assetPath.StartsWith("Assets/Icon")) return;
            var imp = (TextureImporter)assetImporter;
            imp.textureType = TextureImporterType.Default;
            imp.mipmapEnabled = false;
            imp.isReadable = false;
            imp.textureCompression = TextureImporterCompression.Uncompressed;
        }
    }
}
