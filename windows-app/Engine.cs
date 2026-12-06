using System.Diagnostics;
using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace GptWallpaper;

public static class Engine
{
    // ChatGPT 渲染层对单个内联 CSS 值有约 2MB 上限，base64 后约放大 1.34 倍
    private const long GifBudget = 1_400_000;

    public static List<ThemeItem> DiscoverThemes()
    {
        var usage = UsageStore.Load();
        var items = new List<ThemeItem>();
        if (!Directory.Exists(Paths.ThemesRoot)) return items;

        foreach (var dir in Directory.EnumerateDirectories(Paths.ThemesRoot).OrderBy(d => d, StringComparer.Ordinal))
        {
            var metaPath = Path.Combine(dir, "theme.json");
            if (!File.Exists(metaPath)) continue;
            try
            {
                using var doc = JsonDocument.Parse(File.ReadAllText(metaPath));
                var root = doc.RootElement;
                var id = root.TryGetProperty("id", out var idEl) ? idEl.GetString() : Path.GetFileName(dir);
                if (string.IsNullOrWhiteSpace(id)) id = Path.GetFileName(dir);
                var name = root.TryGetProperty("name", out var nameEl) ? nameEl.GetString() : id;
                var image = root.TryGetProperty("image", out var imgEl) ? imgEl.GetString() : "background.jpg";
                if (string.IsNullOrWhiteSpace(image)) image = "background.jpg";
                var imagePath = Path.Combine(dir, image!);
                if (!File.Exists(imagePath)) continue;

                items.Add(new ThemeItem
                {
                    Id = id!,
                    Name = string.IsNullOrWhiteSpace(name) ? id! : name!,
                    ImagePath = imagePath,
                    Number = usage.Numbers.TryGetValue(id!, out var n) ? n : 0,
                    Count = usage.Counts.TryGetValue(id!, out var c) ? c : 0,
                    Favorite = usage.Favorites.Contains(id!),
                });
            }
            catch
            {
                // 单个主题损坏不影响其它主题
            }
        }
        return items;
    }

    public static string ThemeDirectory(string id) => Path.Combine(Paths.ThemesRoot, id);

    /// <summary>调用上游 Windows 引擎切换主题（会重启 ChatGPT）。</summary>
    public static bool ApplyTheme(string id, out string message)
    {
        if (!Paths.EngineAvailable)
        {
            message = "未找到 Codex Dream Skin 引擎，请先安装官方 Windows 版。";
            return false;
        }
        var dir = ThemeDirectory(id);
        if (!Directory.Exists(dir))
        {
            message = "主题目录不存在。";
            return false;
        }

        var psi = new ProcessStartInfo
        {
            FileName = "powershell.exe",
            WorkingDirectory = Paths.EngineRoot,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
        };
        psi.ArgumentList.Add("-NoProfile");
        psi.ArgumentList.Add("-ExecutionPolicy");
        psi.ArgumentList.Add("Bypass");
        psi.ArgumentList.Add("-File");
        psi.ArgumentList.Add(Paths.EngineStartScript);
        psi.ArgumentList.Add("-SavedThemeDirectory");
        psi.ArgumentList.Add(dir);
        psi.ArgumentList.Add("-RestartExisting");

        try
        {
            using var proc = Process.Start(psi);
            if (proc == null)
            {
                message = "无法启动 PowerShell。";
                return false;
            }
            proc.WaitForExit();
            if (proc.ExitCode == 0)
            {
                message = "已切换";
                return true;
            }
            var err = proc.StandardError.ReadToEnd();
            message = string.IsNullOrWhiteSpace(err) ? $"切换失败（exit {proc.ExitCode}）" : err.Trim().Split('\n')[0];
            return false;
        }
        catch (Exception ex)
        {
            message = ex.Message;
            return false;
        }
    }

    /// <summary>恢复官方原貌（不再使用任何壁纸）。</summary>
    public static bool RestoreOriginal(out string message)
    {
        var script = Path.Combine(Paths.EngineRoot, "scripts", "restore-dream-skin.ps1");
        if (!File.Exists(script))
        {
            message = "未找到恢复脚本，请确认 Codex Dream Skin 已安装。";
            return false;
        }
        var psi = new ProcessStartInfo
        {
            FileName = "powershell.exe",
            WorkingDirectory = Paths.EngineRoot,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
        };
        foreach (var arg in new[] { "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script })
            psi.ArgumentList.Add(arg);
        try
        {
            using var proc = Process.Start(psi);
            if (proc == null)
            {
                message = "无法启动 PowerShell。";
                return false;
            }
            proc.WaitForExit();
            if (proc.ExitCode == 0)
            {
                message = "已恢复默认外观（不再使用壁纸）";
                return true;
            }
            var err = proc.StandardError.ReadToEnd();
            message = string.IsNullOrWhiteSpace(err) ? $"恢复失败（exit {proc.ExitCode}）" : err.Trim().Split('\n')[0];
            return false;
        }
        catch (Exception ex)
        {
            message = ex.Message;
            return false;
        }
    }

    /// <summary>导入一张图片作为主题，返回新主题 id。</summary>
    public static string? ImportWallpaper(string sourcePath, string? forcedName)
    {
        try
        {
            Paths.EnsureThemeLibrary();
            var isGif = sourcePath.EndsWith(".gif", StringComparison.OrdinalIgnoreCase);
            var raw = new FileInfo(sourcePath);
            if (!raw.Exists) return null;

            var id = "img-user-" + Guid.NewGuid().ToString("N")[..8];
            var dir = ThemeDirectory(id);
            Directory.CreateDirectory(dir);

            string imageName;
            BitmapSource firstFrame;

            if (isGif && raw.Length <= GifBudget)
            {
                imageName = "background.gif";
                var target = Path.Combine(dir, imageName);
                File.Copy(sourcePath, target, overwrite: true);
                firstFrame = LoadBitmap(target);
            }
            else
            {
                imageName = "background.jpg";
                var loaded = LoadBitmap(sourcePath);
                var padded = PadToWide(loaded);
                firstFrame = padded;
                var jpg = EncodeJpeg(padded, 88);
                File.WriteAllBytes(Path.Combine(dir, imageName), jpg);
            }

            var colors = Palette.From(firstFrame);
            var name = string.IsNullOrWhiteSpace(forcedName)
                ? Path.GetFileNameWithoutExtension(sourcePath)
                : forcedName.Trim();

            var theme = new Dictionary<string, object?>
            {
                ["schemaVersion"] = 1,
                ["id"] = id,
                ["name"] = name,
                ["brandSubtitle"] = "CODEX DREAM SKIN",
                ["tagline"] = "这一张，是我自己放进来的。",
                ["projectPrefix"] = "选择项目 · ",
                ["projectLabel"] = "◇  选择项目",
                ["statusText"] = "DREAM SKIN ONLINE",
                ["quote"] = "MAKE SOMETHING WONDERFUL",
                ["image"] = imageName,
                ["appearance"] = "dark",
                ["art"] = new Dictionary<string, object?>
                {
                    ["focusX"] = 0.4,
                    ["focusY"] = 0.4,
                    ["safeArea"] = "right",
                    ["taskMode"] = "full",
                },
                ["colors"] = colors,
                ["promoTitle"] = "Codex Dream Skin",
                ["promoSub"] = name,
                ["promoUrl"] = "https://github.com/Fei-Away/Codex-Dream-Skin",
            };

            var json = JsonSerializer.Serialize(theme, new JsonSerializerOptions
            {
                WriteIndented = true,
                Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
            });
            File.WriteAllText(Path.Combine(dir, "theme.json"), json);
            return id;
        }
        catch (Exception ex)
        {
            Debug.WriteLine(ex);
            return null;
        }
    }

    public static void DeleteTheme(string id)
    {
        var dir = ThemeDirectory(id);
        try { if (Directory.Exists(dir)) Directory.Delete(dir, true); } catch { }
    }

    public static void RenameTheme(string id, string newName)
    {
        var path = Path.Combine(ThemeDirectory(id), "theme.json");
        if (!File.Exists(path)) return;
        try
        {
            var node = System.Text.Json.Nodes.JsonNode.Parse(File.ReadAllText(path)) ?? new System.Text.Json.Nodes.JsonObject();
            node["name"] = newName;
            node["promoSub"] = newName;
            File.WriteAllText(path, node.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
        }
        catch { }
    }

    public static void SetNumber(string id, int number)
    {
        var usage = UsageStore.Load();
        if (usage.Numbers.TryGetValue(id, out var old) && old != number)
        {
            var other = usage.Numbers.FirstOrDefault(kv => kv.Value == number && kv.Key != id);
            if (!string.IsNullOrEmpty(other.Key)) usage.Numbers[other.Key] = old;
        }
        usage.Numbers[id] = number;
        UsageStore.Save(usage);
    }

    public static void ToggleFavorite(string id)
    {
        var usage = UsageStore.Load();
        if (!usage.Favorites.Remove(id)) usage.Favorites.Add(id);
        UsageStore.Save(usage);
    }

    public static void BumpCount(string id)
    {
        var usage = UsageStore.Load();
        usage.Counts.TryGetValue(id, out var c);
        usage.Counts[id] = c + 1;
        UsageStore.Save(usage);
    }

    /// <summary>首次启动导入内置的 9 张壁纸（按名称去重）。</summary>
    public static int SeedBundledWallpapers()
    {
        var usage = UsageStore.Load();
        if (usage.BundledSeed) return 0;

        var bundled = new (string Resource, string Name)[]
        {
            ("wp01.jpg", "白龙娘 · 极光霜原"),
            ("wp02.jpg", "白龙娘 · 碧海晴岚"),
            ("wp06.jpg", "绯焰 · 锁链蔷薇"),
            ("wp07.jpg", "GPT娘 · 白龙月夜"),
            ("wp11.jpg", "白龙娘 · 月悬霓城"),
            ("wp12.jpg", "白龙娘 · 霓樱夜雨"),
            ("wp14.jpg", "白龙娘 · 樱岸春昼"),
            ("wp15.jpg", "白龙娘 · 星屑长夜"),
            ("wp19.jpg", "白龙娘 · 深夜自拍"),
        };

        var existing = DiscoverThemes().Select(t => t.Name).ToHashSet(StringComparer.Ordinal);
        var assembly = System.Reflection.Assembly.GetExecutingAssembly();
        var added = 0;

        foreach (var (resource, name) in bundled)
        {
            if (existing.Contains(name)) continue;
            var tmp = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N") + ".jpg");
            try
            {
                using (var stream = assembly.GetManifestResourceStream(resource))
                {
                    if (stream == null) continue;
                    using var file = File.Create(tmp);
                    stream.CopyTo(file);
                }
                if (ImportWallpaper(tmp, name) != null) added++;
            }
            catch (Exception ex)
            {
                Debug.WriteLine(ex);
            }
            finally
            {
                try { if (File.Exists(tmp)) File.Delete(tmp); } catch { }
            }
        }

        usage = UsageStore.Load();
        usage.BundledSeed = true;
        UsageStore.Save(usage);
        return added;
    }

    // ---------- 缩略图缓存（限制常驻数量，降低内存） ----------
    private static readonly Dictionary<string, BitmapSource> ThumbCache = new();
    private static readonly List<string> ThumbOrder = new();
    private const int ThumbLimit = 16;
    private static readonly object ThumbLock = new();

    public static BitmapSource CachedThumb(string id, string path)
    {
        lock (ThumbLock)
        {
            if (ThumbCache.TryGetValue(id, out var hit))
            {
                ThumbOrder.Remove(id);
                ThumbOrder.Add(id);
                return hit;
            }
            var bmp = LoadThumb(path);
            ThumbCache[id] = bmp;
            ThumbOrder.Add(id);
            while (ThumbOrder.Count > ThumbLimit)
            {
                var old = ThumbOrder[0];
                ThumbOrder.RemoveAt(0);
                ThumbCache.Remove(old);
            }
            return bmp;
        }
    }

    // ---------- 图片处理 ----------

    public static BitmapSource LoadBitmap(string path)
    {
        var bmp = new BitmapImage();
        bmp.BeginInit();
        bmp.CacheOption = BitmapCacheOption.OnLoad;
        bmp.CreateOptions = BitmapCreateOptions.IgnoreColorProfile;
        bmp.UriSource = new Uri(path, UriKind.Absolute);
        bmp.EndInit();
        bmp.Freeze();
        return bmp;
    }

    /// <summary>按指定宽度解码，用于卡片缩略图（避免整张 2400px 原图进内存）。</summary>
    public static BitmapSource LoadThumb(string path, int decodeWidth = 420)
    {
        try
        {
            var bmp = new BitmapImage();
            bmp.BeginInit();
            bmp.CacheOption = BitmapCacheOption.OnLoad;
            bmp.CreateOptions = BitmapCreateOptions.IgnoreColorProfile;
            bmp.DecodePixelWidth = decodeWidth;
            bmp.UriSource = new Uri(path, UriKind.Absolute);
            bmp.EndInit();
            bmp.Freeze();
            return bmp;
        }
        catch
        {
            return LoadBitmap(path);
        }
    }

    /// <summary>宽度不足 1.45 的图片补成 16:9，两侧填充取平均色。</summary>
    private static BitmapSource PadToWide(BitmapSource source)
    {
        const int W = 2400, H = 1350;
        var ratio = (double)source.PixelWidth / source.PixelHeight;
        if (ratio >= 1.45)
        {
            if (source.PixelWidth <= W) return source;
            return new TransformedBitmap(source, new ScaleTransform((double)W / source.PixelWidth, (double)W / source.PixelWidth));
        }

        var dv = new DrawingVisual();
        using (var dc = dv.RenderOpen())
        {
            var avg = Palette.AverageColor(source);
            dc.DrawRectangle(new SolidColorBrush(avg), null, new Rect(0, 0, W, H));
            var drawW = source.PixelWidth * ((double)H / source.PixelHeight);
            dc.DrawImage(source, new Rect((W - drawW) / 2, 0, drawW, H));
        }
        var rtb = new RenderTargetBitmap(W, H, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(dv);
        rtb.Freeze();
        return rtb;
    }

    private static byte[] EncodeJpeg(BitmapSource source, int quality)
    {
        var encoder = new JpegBitmapEncoder { QualityLevel = quality };
        encoder.Frames.Add(BitmapFrame.Create(source));
        using var ms = new MemoryStream();
        encoder.Save(ms);
        return ms.ToArray();
    }
}

public static class Palette
{
    public static Color AverageColor(BitmapSource source)
    {
        var small = Downscale(source, 1, 1);
        var pixels = new byte[4];
        small.CopyPixels(pixels, 4, 0);
        return Color.FromRgb(pixels[2], pixels[1], pixels[0]);
    }

    public static Dictionary<string, string> From(BitmapSource source)
    {
        var small = Downscale(source, 40, 40);
        var stride = small.PixelWidth * 4;
        var pixels = new byte[stride * small.PixelHeight];
        small.CopyPixels(pixels, stride, 0);

        double sumS = 0, sumV = 0;
        int count = 0;
        var bestVivid = (score: -1.0, h: 0.0, s: 0.0, v: 0.0);
        var bestBright = (score: -1.0, h: 0.0, s: 0.0, v: 0.0);
        var hueBins = new double[24];

        for (var i = 0; i < pixels.Length; i += 4)
        {
            var b = pixels[i] / 255.0;
            var g = pixels[i + 1] / 255.0;
            var r = pixels[i + 2] / 255.0;
            var (h, s, v) = Hsv(r, g, b);
            if (v < 0.06) continue;
            var w = s * (0.35 + v);
            hueBins[Math.Min(23, (int)(h * 24))] += w;
            sumS += s; sumV += v; count++;

            var vividScore = s * (0.5 + v);
            if (vividScore > bestVivid.score) bestVivid = (vividScore, h, s, v);
            var brightScore = v * (0.3 + s);
            if (brightScore > bestBright.score) bestBright = (brightScore, h, s, v);
        }

        var domBin = 0;
        for (var i = 1; i < hueBins.Length; i++) if (hueBins[i] > hueBins[domBin]) domBin = i;
        var domH = (domBin + 0.5) / 24.0;
        var avgS = count > 0 ? sumS / count : 0.4;

        if (bestVivid.score < 0) bestVivid = (0, 0.58, 0.5, 0.6);
        if (bestBright.score < 0) bestBright = (0, 0.58, 0.4, 0.9);

        var accent = Hex(bestVivid.h, Math.Clamp(bestVivid.s, 0.45, 1), Math.Clamp(bestVivid.v, 0.62, 0.86));
        var accentRgb = ParseHex(accent);

        return new Dictionary<string, string>
        {
            ["background"] = Hex(domH, Math.Min(0.55, avgS * 0.7), 0.055),
            ["panel"] = Hex(domH, Math.Min(0.5, avgS * 0.6), 0.10),
            ["panelAlt"] = Hex(domH, Math.Min(0.45, avgS * 0.55), 0.14),
            ["accent"] = accent,
            ["accentAlt"] = Hex(bestVivid.h, Math.Max(0.25, bestVivid.s * 0.55), 0.93),
            ["secondary"] = Hex((bestVivid.h + 0.5) % 1.0, 0.5, 0.68),
            ["highlight"] = Hex(bestBright.h, Math.Max(0.3, bestBright.s * 0.7), 0.92),
            ["text"] = Hex(domH, 0.055, 0.965),
            ["muted"] = Hex(domH, 0.14, 0.68),
            ["line"] = $"rgba({accentRgb.r}, {accentRgb.g}, {accentRgb.b}, .28)",
        };
    }

    private static BitmapSource Downscale(BitmapSource source, int w, int h)
    {
        var dv = new DrawingVisual();
        using (var dc = dv.RenderOpen())
        {
            dc.DrawImage(source, new Rect(0, 0, w, h));
        }
        var rtb = new RenderTargetBitmap(w, h, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(dv);
        rtb.Freeze();
        return rtb;
    }

    private static (double h, double s, double v) Hsv(double r, double g, double b)
    {
        var max = Math.Max(r, Math.Max(g, b));
        var min = Math.Min(r, Math.Min(g, b));
        var d = max - min;
        double h = 0;
        if (d > 0.0001)
        {
            if (max == r) h = ((g - b) / d) % 6;
            else if (max == g) h = (b - r) / d + 2;
            else h = (r - g) / d + 4;
            h /= 6;
            if (h < 0) h += 1;
        }
        return (h, max == 0 ? 0 : d / max, max);
    }

    private static (int r, int g, int b) ParseHex(string hex)
    {
        var s = hex.TrimStart('#');
        return (Convert.ToInt32(s[..2], 16), Convert.ToInt32(s[2..4], 16), Convert.ToInt32(s[4..6], 16));
    }

    private static string Hex(double h, double s, double v)
    {
        double r, g, b;
        var hh = (h % 1.0) * 6;
        var i = (int)Math.Floor(hh);
        var f = hh - i;
        var p = v * (1 - s);
        var q = v * (1 - f * s);
        var t = v * (1 - (1 - f) * s);
        (r, g, b) = (i % 6) switch
        {
            0 => (v, t, p),
            1 => (q, v, p),
            2 => (p, v, t),
            3 => (p, q, v),
            4 => (t, p, v),
            _ => (v, p, q),
        };
        return $"#{ToByte(r):x2}{ToByte(g):x2}{ToByte(b):x2}";
    }

    private static int ToByte(double v) => Math.Clamp((int)Math.Round(v * 255), 0, 255);
}
