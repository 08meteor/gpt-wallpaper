using System.Globalization;
using System.IO;
using System.Text.RegularExpressions;

namespace GptWallpaper;

/// <summary>
/// 给已安装的 Windows 引擎打上「面板模糊可调」补丁。
/// 只改 4 个文件，改动前备份到 engine\.gpt-wallpaper-backup，并且幂等（已打过就跳过）。
/// </summary>
public static class BlurPatch
{
    private static string Assets => Path.Combine(Paths.EngineRoot, "assets");
    private static string Scripts => Path.Combine(Paths.EngineRoot, "scripts");
    private static string BackupDir => Path.Combine(Paths.EngineRoot, ".gpt-wallpaper-backup");

    public static bool IsPatched()
    {
        try
        {
            var css = Path.Combine(Assets, "dream-skin.css");
            return File.Exists(css) && File.ReadAllText(css).Contains("--ds-ui-blur");
        }
        catch { return false; }
    }

    public static bool EnsurePatched(out string message)
    {
        message = "";
        try
        {
            if (!Directory.Exists(Assets) || !Directory.Exists(Scripts))
            {
                message = "未找到 Codex Dream Skin 引擎，无法启用模糊调节。";
                return false;
            }
            if (IsPatched())
            {
                message = "已启用";
                return true;
            }

            Directory.CreateDirectory(BackupDir);
            PatchCss();
            PatchRenderer();
            PatchPreferences();
            PatchInjector();

            message = "已启用";
            return true;
        }
        catch (Exception ex)
        {
            message = "启用模糊失败：" + ex.Message;
            return false;
        }
    }

    private static void Backup(string path)
    {
        var target = Path.Combine(BackupDir, Path.GetFileName(path));
        if (!File.Exists(target) && File.Exists(path)) File.Copy(path, target, overwrite: true);
    }

    private static void PatchCss()
    {
        var path = Path.Combine(Assets, "dream-skin.css");
        Backup(path);
        var css = File.ReadAllText(path);

        css = Regex.Replace(css, @"blur\((\d+(?:\.\d+)?)px\)", match =>
        {
            var n = double.Parse(match.Groups[1].Value, CultureInfo.InvariantCulture);
            var factor = (n / 10.0).ToString("0.###", CultureInfo.InvariantCulture);
            return $"blur(calc(var(--ds-ui-blur, 10px) * {factor}))";
        });

        css = css.Replace("backdrop-filter: none !important;",
            "backdrop-filter: blur(calc(var(--ds-ui-blur, 10px) * 0.6)) saturate(108%) !important;");

        File.WriteAllText(path, css);
    }

    private static void PatchRenderer()
    {
        var path = Path.Combine(Assets, "renderer-inject.js");
        Backup(path);
        var js = File.ReadAllText(path);
        if (js.Contains("--ds-ui-blur")) return;

        const string anchor = "    if (userAlpha !== null) setStyleProperty(root, \"--ds-user-surface-alpha\", String(userAlpha));\n"
                            + "    else root.style.removeProperty(\"--ds-user-surface-alpha\");";
        const string block = "\n    if (typeof THEME.userBlur === \"number\" && THEME.userBlur >= 0 && THEME.userBlur <= 40) {\n"
                           + "      setStyleProperty(root, \"--ds-ui-blur\", THEME.userBlur + \"px\");\n"
                           + "    } else {\n"
                           + "      root.style.removeProperty(\"--ds-ui-blur\");\n"
                           + "    }";

        if (!js.Contains(anchor))
            throw new Exception("renderer-inject.js 结构与预期不符，未做修改");

        js = js.Replace(anchor, anchor + block);
        File.WriteAllText(path, js);
    }

    private static void PatchPreferences()
    {
        var path = Path.Combine(Assets, "theme-preferences.mjs");
        Backup(path);
        var js = File.ReadAllText(path);
        if (js.Contains("readThemeBlur")) return;

        js += @"

export async function readThemeBlur(themeId, {
  preferencesPath = themePreferencesPath(),
  warn = (message) => console.error(message),
} = {}) {
  let handle;
  try {
    handle = await fs.open(preferencesPath, ""r"");
    const stat = await handle.stat();
    if (!stat.isFile() || stat.size > MAX_BYTES) throw new Error(""invalid preferences"");
    const bytes = Buffer.alloc(MAX_BYTES + 1);
    let length = 0;
    while (length < bytes.length) {
      const result = await handle.read(bytes, length, bytes.length - length, null);
      if (!result.bytesRead) break;
      length += result.bytesRead;
    }
    if (length > MAX_BYTES) throw new Error(""invalid preferences"");
    const data = JSON.parse(bytes.subarray(0, length).toString(""utf8""));
    if (data?.schemaVersion !== 1 || !data.themes || typeof data.themes !== ""object"" || Array.isArray(data.themes)) {
      throw new Error(""invalid preferences"");
    }
    if (!Object.hasOwn(data.themes, themeId)) return undefined;
    const value = data.themes[themeId]?.blur;
    if (typeof value !== ""number"" || !Number.isFinite(value) || value < 0 || value > 40) {
      throw new Error(""invalid preferences"");
    }
    return value;
  } catch {
    return undefined;
  } finally {
    await handle?.close();
  }
}
";
        File.WriteAllText(path, js);
    }

    private static void PatchInjector()
    {
        var path = Path.Combine(Scripts, "injector.mjs");
        Backup(path);
        var js = File.ReadAllText(path);
        if (js.Contains("userBlur")) return;

        js = js.Replace(
            "import { readThemeTransparency, themePreferencesPath } from \"../assets/theme-preferences.mjs\";",
            "import { readThemeTransparency, readThemeBlur, themePreferencesPath } from \"../assets/theme-preferences.mjs\";");

        const string anchor = "  if (userTransparency !== undefined) theme.userTransparency = userTransparency;";
        const string block = "\n  const userBlur = await readThemeBlur(theme.id, { preferencesPath: themePreferencesPath(\"win32\"), ...preferenceOptions });\n"
                           + "  if (userBlur !== undefined) theme.userBlur = userBlur;";

        if (!js.Contains(anchor))
            throw new Exception("injector.mjs 结构与预期不符，未做修改");

        js = js.Replace(anchor, anchor + block);
        File.WriteAllText(path, js);
    }
}
