using System.IO;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace GptWallpaper;

/// <summary>主题级偏好：transparency（壁纸强度）与 blur（面板模糊）。</summary>
public static class ThemePrefs
{
    public static string FilePath => Path.Combine(Paths.StateRoot, "theme-preferences.json");

    public static double? Read(string themeId, string key)
    {
        try
        {
            if (!File.Exists(FilePath)) return null;
            var node = JsonNode.Parse(File.ReadAllText(FilePath));
            var value = node?["themes"]?[themeId]?[key];
            return value == null ? null : value.GetValue<double>();
        }
        catch { return null; }
    }

    public static void Write(string themeId, string key, double value)
    {
        try
        {
            Directory.CreateDirectory(Paths.StateRoot);
            JsonObject root;
            if (File.Exists(FilePath))
            {
                root = JsonNode.Parse(File.ReadAllText(FilePath)) as JsonObject ?? new JsonObject();
            }
            else
            {
                root = new JsonObject();
            }
            root["schemaVersion"] = 1;
            if (root["themes"] is not JsonObject themes)
            {
                themes = new JsonObject();
                root["themes"] = themes;
            }
            if (themes[themeId] is not JsonObject entry)
            {
                entry = new JsonObject();
                themes[themeId] = entry;
            }
            entry[key] = Math.Round(value, 0);
            File.WriteAllText(FilePath, root.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
        }
        catch { }
    }
}
