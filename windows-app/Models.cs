using System.IO;
using System.Text.Json;

namespace GptWallpaper;

/// <summary>主题库里的一条壁纸。</summary>
public sealed record ThemeItem
{
    public required string Id { get; init; }
    public required string Name { get; init; }
    public required string ImagePath { get; init; }
    public int Number { get; init; }
    public int Count { get; init; }
    public bool Favorite { get; init; }
}

public sealed class RandomSettings
{
    public bool Enabled { get; set; }
    public int IntervalMinutes { get; set; } = 30;
}

public sealed class UsageData
{
    public int SchemaVersion { get; set; } = 1;
    public Dictionary<string, int> Numbers { get; set; } = new();
    public Dictionary<string, int> Counts { get; set; } = new();
    public List<string> Favorites { get; set; } = new();
    public RandomSettings Random { get; set; } = new();
    public bool BundledSeed { get; set; }
    public double Intensity { get; set; } = 50;
    public double Blur { get; set; } = 10;
}

/// <summary>%LOCALAPPDATA%\CodexDreamSkin 下的路径集合（与上游 Windows 引擎一致）。</summary>
public static class Paths
{
    public static string StateRoot { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CodexDreamSkin");

    public static string ThemesRoot => Path.Combine(StateRoot, "themes");
    public static string ActiveTheme => Path.Combine(StateRoot, "active-theme");
    public static string UsageFile => Path.Combine(StateRoot, "usage.json");
    public static string EngineStartScript => Path.Combine(StateRoot, "engine", "scripts", "start-dream-skin.ps1");
    public static string EngineRoot => Path.Combine(StateRoot, "engine");

    public static bool EngineAvailable => File.Exists(EngineStartScript);

    public static void EnsureThemeLibrary() => Directory.CreateDirectory(ThemesRoot);
}

public static class UsageStore
{
    private static readonly JsonSerializerOptions Options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        WriteIndented = true,
    };

    public static UsageData Load()
    {
        try
        {
            if (File.Exists(Paths.UsageFile))
            {
                var json = File.ReadAllText(Paths.UsageFile);
                var data = JsonSerializer.Deserialize<UsageData>(json, Options);
                if (data != null)
                {
                    data.Numbers ??= new();
                    data.Counts ??= new();
                    data.Favorites ??= new();
                    data.Random ??= new();
                    return data;
                }
            }
        }
        catch
        {
            // 数据损坏时从空状态开始，避免整个程序打不开
        }
        return new UsageData();
    }

    public static void Save(UsageData data)
    {
        Directory.CreateDirectory(Paths.StateRoot);
        var tmp = Paths.UsageFile + ".tmp";
        File.WriteAllText(tmp, JsonSerializer.Serialize(data, Options));
        File.Move(tmp, Paths.UsageFile, overwrite: true);
    }

    /// <summary>重复编号重排、缺失补齐、已删除主题的编号回收。</summary>
    public static UsageData Normalize(UsageData data, IEnumerable<string> themeIds)
    {
        var ids = themeIds.ToList();
        var idSet = ids.ToHashSet();

        var sanitized = data.Numbers
            .Where(kv => idSet.Contains(kv.Key))
            .OrderBy(kv => kv.Value)
            .ThenBy(kv => kv.Key, StringComparer.Ordinal)
            .ToList();

        var used = new HashSet<int>();
        var result = new Dictionary<string, int>();
        var cursor = 1;

        int TakeNext()
        {
            while (used.Contains(cursor)) cursor++;
            used.Add(cursor);
            return cursor;
        }

        foreach (var kv in sanitized)
        {
            if (used.Contains(kv.Value)) result[kv.Key] = TakeNext();
            else
            {
                used.Add(kv.Value);
                result[kv.Key] = kv.Value;
            }
        }

        foreach (var id in ids.OrderBy(x => x, StringComparer.Ordinal))
        {
            if (!result.ContainsKey(id)) result[id] = TakeNext();
        }

        data.Numbers = result;
        data.Counts = data.Counts.Where(kv => idSet.Contains(kv.Key)).ToDictionary(kv => kv.Key, kv => kv.Value);
        data.Favorites = data.Favorites.Where(idSet.Contains).Distinct().ToList();
        return data;
    }
}
