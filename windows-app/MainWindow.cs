using System.IO;
using System.Net.Http;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace GptWallpaper;

public sealed class MainWindow : Window
{
    private static readonly string AppVersion = typeof(MainWindow).Assembly.GetName().Version!.ToString(3);

    private static readonly Color BgColor = Color.FromRgb(0xF2, 0xF3, 0xF5);
    private static readonly Color CardColor = Colors.White;
    private static readonly Color CardCurrentColor = Color.FromRgb(0xFF, 0xF2, 0xEC);
    private static readonly Color BorderColor = Color.FromRgb(0xD6, 0xD7, 0xDB);
    private static readonly Color AccentColor = Color.FromRgb(0xE0, 0x6C, 0x2F);
    private static readonly Color TextColor = Color.FromRgb(0x1C, 0x1C, 0x1E);
    private static readonly Color SubColor = Color.FromRgb(0x5C, 0x5C, 0x62);
    private static readonly Color RedColor = Color.FromRgb(0xF0, 0x45, 0x48);

    private readonly WrapPanel _grid = new() { Margin = new Thickness(8) };
    // 卡片虚拟化：槽位常驻（轻量 Border），卡片内容只在可视时构建
    private readonly List<Border> _slots = new();
    private ScrollViewer? _scroll;
    private string? _mostUsedId;
    private string? _currentId;
    private bool _mounting;
    private readonly TextBlock _status = new()
    {
        Foreground = new SolidColorBrush(SubColor),
        FontSize = 12,
        VerticalAlignment = VerticalAlignment.Center,
        Margin = new Thickness(12, 0, 8, 0),
    };

    private Button _randomButton = null!;
    private Slider _intensitySlider = null!;
    private Slider _blurSlider = null!;
    private TextBlock _intensityLabel = null!;
    private TextBlock _blurLabel = null!;
    private ComboBox _intervalBox = null!;
    private readonly DispatcherTimer _timer = new() { Interval = TimeSpan.FromSeconds(20) };

    private UsageData _usage = new();
    private List<ThemeItem> _themes = new();
    private DateTime _lastRandom = DateTime.Now;
    private bool _applying;
    private bool _ready;

    public MainWindow()
    {
        Title = "gpt壁纸";
        Width = 1180;
        Height = 820;
        MinWidth = 900;
        MinHeight = 560;
        Background = new SolidColorBrush(BgColor);
        WindowStartupLocation = WindowStartupLocation.CenterScreen;

        _usage = UsageStore.Load();
        var seeded = Engine.SeedBundledWallpapers();
        Content = BuildLayout();
        RefreshThemes();
        _ready = true;
        if (seeded > 0) _status.Text = $"已导入 {seeded} 张内置壁纸";
        _timer.Tick += (_, _) => RandomTick();
        _timer.Start();
    }

    private UIElement BuildLayout()
    {
        var root = new Grid();
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        root.Children.Add(BuildHeader());

        var scroll = new ScrollViewer
        {
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
            Margin = new Thickness(8, 0, 8, 8),
            Content = _grid,
        };
        Grid.SetRow(scroll, 1);
        root.Children.Add(scroll);
        _scroll = scroll;
        scroll.ScrollChanged += (_, _) => UpdateVisibleCards();
        scroll.SizeChanged += (_, _) => UpdateVisibleCards();
        scroll.Loaded += (_, _) => UpdateVisibleCards();

        var footer = new StackPanel { Margin = new Thickness(20, 2, 20, 12) };

        var sliders = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        sliders.Children.Add(new TextBlock
        {
            Text = "壁纸强度", FontSize = 12, Width = 56, VerticalAlignment = VerticalAlignment.Center,
            Foreground = new SolidColorBrush(SubColor),
        });
        _intensitySlider = MakeSlider(_usage.Intensity, (v) => OnIntensityChanged(v));
        _intensitySlider.Width = 200;
        sliders.Children.Add(_intensitySlider);
        _intensityLabel = new TextBlock
        {
            Text = $"{(int)_usage.Intensity}%", FontSize = 12, Width = 52,
            VerticalAlignment = VerticalAlignment.Center, Foreground = new SolidColorBrush(SubColor),
            Margin = new Thickness(6, 0, 0, 0),
        };
        sliders.Children.Add(_intensityLabel);

        sliders.Children.Add(new TextBlock
        {
            Text = "面板模糊", FontSize = 12, Width = 60, VerticalAlignment = VerticalAlignment.Center,
            Foreground = new SolidColorBrush(SubColor), Margin = new Thickness(18, 0, 0, 0),
        });
        _blurSlider = MakeSlider(_usage.Blur / 0.3, (v) => OnBlurChanged(v));
        _blurSlider.Width = 200;
        sliders.Children.Add(_blurSlider);
        _blurLabel = new TextBlock
        {
            Text = $"{_usage.Blur / 0.3:0}% · {(int)_usage.Blur} px", FontSize = 12, Width = 96,
            VerticalAlignment = VerticalAlignment.Center, Foreground = new SolidColorBrush(SubColor),
            Margin = new Thickness(6, 0, 0, 0),
        };
        sliders.Children.Add(_blurLabel);

        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 6, 0, 0) };
        var check = MakeButton($"检查更新（v{AppVersion}）", 176, (_, _) => CheckForUpdate(), accent: false);
        check.Margin = new Thickness(0, 0, 8, 0);
        buttons.Children.Add(check);

        var restore = MakeButton("不使用壁纸", 108, (_, _) => RestoreOriginal(), accent: false);
        buttons.Children.Add(restore);

        footer.Children.Add(sliders);
        footer.Children.Add(buttons);
        Grid.SetRow(footer, 2);
        root.Children.Add(footer);

        return root;
    }

    private UIElement BuildHeader()
    {
        var panel = new Grid { Margin = new Thickness(20, 16, 20, 10) };
        panel.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        panel.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        panel.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var title = new StackPanel();
        var name = new TextBlock
        {
            Text = "gpt壁纸",
            FontSize = 24,
            FontWeight = FontWeights.Bold,
            Foreground = new SolidColorBrush(TextColor),
        };
        var hint = new TextBlock
        {
            Text = "点击切换 · 悬停显示编辑/删除 · 爱心收藏",
            FontSize = 12,
            Foreground = new SolidColorBrush(SubColor),
            Margin = new Thickness(0, 2, 0, 0),
        };
        title.Children.Add(name);
        title.Children.Add(hint);
        panel.Children.Add(title);

        var center = new Grid();
        Grid.SetColumn(center, 1);
        center.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        center.Children.Add(_status);
        panel.Children.Add(center);

        var actions = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        Grid.SetColumn(actions, 2);

        _randomButton = MakeButton("随机更换：关", 128, (_, _) => ToggleRandom(), accent: false);
        _randomButton.Margin = new Thickness(0, 0, 8, 0);
        actions.Children.Add(_randomButton);

        _intervalBox = new ComboBox { Width = 104, Height = 30, Margin = new Thickness(0, 0, 8, 0), VerticalContentAlignment = VerticalAlignment.Center };
        foreach (var m in new[] { 5, 10, 30, 60, 120 }) _intervalBox.Items.Add($"{m} 分钟");
        _intervalBox.SelectedIndex = 2;
        _intervalBox.SelectionChanged += (_, _) => { if (!_ready) return; _lastRandom = DateTime.Now; PersistRandom(); };
        actions.Children.Add(_intervalBox);

        var add = MakeButton("＋ 添加壁纸", 132, (_, _) => AddWallpapers(), accent: true);
        actions.Children.Add(add);

        panel.Children.Add(actions);
        return panel;
    }

    private Slider MakeSlider(double value, Action<double> onChange)
    {
        var slider = new Slider
        {
            Minimum = 0,
            Maximum = 100,
            Value = Math.Clamp(Math.Round(value / 20.0) * 20, 0, 100),
            TickFrequency = 20,
            TickPlacement = System.Windows.Controls.Primitives.TickPlacement.BottomRight,
            IsSnapToTickEnabled = true,
            VerticalAlignment = VerticalAlignment.Center,
            Height = 28,
        };
        slider.ValueChanged += (_, e) => onChange(e.NewValue);
        return slider;
    }

    private void OnIntensityChanged(double value)
    {
        _intensityLabel.Text = $"{(int)value}%";
        _usage.Intensity = value;
        var usage = UsageStore.Load();
        usage.Intensity = value;
        UsageStore.Save(usage);
        var id = ReadActiveThemeId();
        if (!string.IsNullOrEmpty(id)) ThemePrefs.Write(id, "transparency", value);
        _status.Text = "壁纸强度已保存，下次切换壁纸时生效";
    }

    private void OnBlurChanged(double value)
    {
        if (!BlurPatch.EnsurePatched(out var message) || message != "已启用")
        {
            _status.Text = message;
            return;
        }
        var px = Math.Round(value * 0.3);
        _blurLabel.Text = $"{(int)value}% · {(int)px} px";
        _usage.Blur = px;
        var usage = UsageStore.Load();
        usage.Blur = px;
        UsageStore.Save(usage);
        var id = ReadActiveThemeId();
        if (!string.IsNullOrEmpty(id)) ThemePrefs.Write(id, "blur", px);
        _status.Text = "面板模糊已保存，下次切换壁纸时生效";
    }

    private Button MakeButton(string text, double width, RoutedEventHandler onClick, bool accent)
    {
        var button = new Button
        {
            Content = text,
            Width = width,
            Height = 32,
            FontSize = 13,
            FontWeight = FontWeights.SemiBold,
            Foreground = Brushes.White,
            Background = new SolidColorBrush(accent ? AccentColor : Color.FromRgb(0x4A, 0x4C, 0x52)),
            BorderThickness = new Thickness(0),
            Cursor = Cursors.Hand,
        };
        button.Template = BuildButtonTemplate();
        button.Click += onClick;
        return button;
    }

    private static ControlTemplate BuildButtonTemplate()
    {
        var border = new FrameworkElementFactory(typeof(Border));
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(9));
        border.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Button.BackgroundProperty));
        var presenter = new FrameworkElementFactory(typeof(ContentPresenter));
        presenter.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Center);
        presenter.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center);
        border.AppendChild(presenter);
        return new ControlTemplate(typeof(Button)) { VisualTree = border };
    }

    private void RefreshThemes()
    {
        _usage = UsageStore.Load();
        _themes = Engine.DiscoverThemes();
        _usage = UsageStore.Normalize(_usage, _themes.Select(t => t.Id));
        UsageStore.Save(_usage);

        // 收藏置顶，其余按编号
        _themes = _themes
            .Select(t => t with
            {
                Number = _usage.Numbers.TryGetValue(t.Id, out var n) ? n : t.Number,
                Count = _usage.Counts.TryGetValue(t.Id, out var c) ? c : t.Count,
                Favorite = _usage.Favorites.Contains(t.Id),
            })
            .OrderByDescending(t => t.Favorite)
            .ThenBy(t => t.Number)
            .ToList();

        var mostUsed = _themes.OrderByDescending(t => t.Count).FirstOrDefault();
        var mostUsedId = mostUsed is { Count: > 0 } ? mostUsed.Id : null;
        var currentId = ReadActiveThemeId();
        _mostUsedId = mostUsedId;
        _currentId = currentId;

        // 重建槽位：每个槽位固定尺寸，保证 WrapPanel 排版稳定
        _grid.Children.Clear();
        _slots.Clear();
        foreach (var theme in _themes)
        {
            var slot = new Border
            {
                Width = 260,
                Height = 232,
                Tag = theme,
            };
            _slots.Add(slot);
            _grid.Children.Add(slot);
        }
        Dispatcher.BeginInvoke(DispatcherPriority.Loaded, new Action(UpdateVisibleCards));

        var current = _themes.FirstOrDefault(t => t.Id == currentId);
        var currentText = current == null ? "" : $"　·　当前：#{current.Number:00} {current.Name}";
        _status.Text = $"共 {_themes.Count} 套壁纸　·　收藏 {_themes.Count(t => t.Favorite)}{currentText}";
        _randomButton.Content = _usage.Random.Enabled ? "随机更换：开" : "随机更换：关";
        if (_intervalBox.SelectedIndex < 0)
        {
            var idx = Array.IndexOf(new[] { 5, 10, 30, 60, 120 }, _usage.Random.IntervalMinutes);
            _intervalBox.SelectedIndex = idx >= 0 ? idx : 2;
        }
    }

    /// <summary>只为可视区域构建卡片内容；离屏槽位清空，图片与文字随之释放。</summary>
    private void UpdateVisibleCards()
    {
        if (_scroll == null || _slots.Count == 0 || _mounting) return;
        _mounting = true;
        try
        {
            var top = _scroll.VerticalOffset - 120;
            var bottom = _scroll.VerticalOffset + _scroll.ViewportHeight + 120;
            foreach (var slot in _slots)
            {
                if (slot.Tag is not ThemeItem theme) continue;
                double y;
                try
                {
                    y = slot.TransformToAncestor(_grid).Transform(new Point(0, 0)).Y;
                }
                catch
                {
                    continue;
                }
                var visible = y + slot.ActualHeight >= top && y <= bottom;
                if (visible)
                {
                    if (slot.Child == null)
                        slot.Child = BuildCard(theme, theme.Id == _mostUsedId, theme.Id == _currentId);
                }
                else if (slot.Child != null)
                {
                    slot.Child = null;
                }
            }
        }
        finally
        {
            _mounting = false;
        }
    }

    private string? ReadActiveThemeId()
    {
        try
        {
            var path = Path.Combine(Paths.ActiveTheme, "theme.json");
            if (!File.Exists(path)) return null;
            using var doc = System.Text.Json.JsonDocument.Parse(File.ReadAllText(path));
            return doc.RootElement.TryGetProperty("id", out var id) ? id.GetString() : null;
        }
        catch { return null; }
    }

    private UIElement BuildCard(ThemeItem theme, bool mostUsed, bool isCurrent)
    {
        var border = new Border
        {
            Width = 244,
            Height = 216,
            Margin = new Thickness(8),
            CornerRadius = new CornerRadius(14),
            Background = new SolidColorBrush(isCurrent ? CardCurrentColor : CardColor),
            BorderBrush = new SolidColorBrush(isCurrent ? AccentColor : BorderColor),
            BorderThickness = new Thickness(isCurrent ? 2 : 1),
            Cursor = Cursors.Hand,
            Tag = theme,
        };

        var grid = new Grid();
        grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(132) });
        grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

        // 缩略图
        var imageBorder = new Border
        {
            Margin = new Thickness(10, 10, 10, 6),
            CornerRadius = new CornerRadius(9),
            Background = new ImageBrush(Engine.CachedThumb(theme.Id, theme.ImagePath))
            {
                Stretch = Stretch.UniformToFill,
            },
        };

        var overlay = new Grid();

        var badge = new TextBlock
        {
            Text = $"#{theme.Number:00}",
            FontSize = 14,
            FontWeight = FontWeights.Bold,
            Foreground = new SolidColorBrush(AccentColor),
            Margin = new Thickness(10, 8, 0, 0),
            VerticalAlignment = VerticalAlignment.Top,
            HorizontalAlignment = HorizontalAlignment.Left,
        };
        overlay.Children.Add(badge);

        var trash = MakeIcon("🗑", RedColor, 26, () => DeleteTheme(theme));
        trash.HorizontalAlignment = HorizontalAlignment.Right;
        trash.VerticalAlignment = VerticalAlignment.Top;
        trash.Margin = new Thickness(0, 6, 6, 0);
        trash.Visibility = Visibility.Collapsed;
        overlay.Children.Add(trash);

        var heart = MakeIcon(theme.Favorite ? "♥" : "♡", theme.Favorite ? Color.FromRgb(0xFF, 0x5A, 0x7A) : Colors.White, 24, () => ToggleFavorite(theme));
        heart.HorizontalAlignment = HorizontalAlignment.Right;
        heart.VerticalAlignment = VerticalAlignment.Bottom;
        heart.Margin = new Thickness(0, 0, 8, 8);
        if (!theme.Favorite) heart.Visibility = Visibility.Collapsed;
        overlay.Children.Add(heart);

        imageBorder.Child = overlay;
        Grid.SetRow(imageBorder, 0);
        grid.Children.Add(imageBorder);

        // 文本区
        var text = new Grid { Margin = new Thickness(12, 0, 12, 10) };
        text.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        text.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var namePanel = new StackPanel { VerticalAlignment = VerticalAlignment.Top };
        var nameText = new TextBlock
        {
            Text = theme.Name,
            FontSize = 13,
            FontWeight = FontWeights.SemiBold,
            Foreground = new SolidColorBrush(TextColor),
            TextTrimming = TextTrimming.CharacterEllipsis,
        };
        var subParts = new List<string> { $"用过 {theme.Count} 次" };
        if (mostUsed) subParts.Add("★ 常用");
        if (theme.Favorite) subParts.Add("♥ 收藏");
        if (isCurrent) subParts.Add("当前");
        var subText = new TextBlock
        {
            Text = string.Join("  ·  ", subParts),
            FontSize = 11,
            Foreground = new SolidColorBrush(SubColor),
            TextTrimming = TextTrimming.CharacterEllipsis,
        };
        namePanel.Children.Add(nameText);
        namePanel.Children.Add(subText);
        text.Children.Add(namePanel);

        var pencil = MakeIcon("✎", Color.FromRgb(0x3A, 0x3A, 0x40), 24, () => EditTheme(theme));
        pencil.VerticalAlignment = VerticalAlignment.Top;
        pencil.Visibility = Visibility.Collapsed;
        Grid.SetColumn(pencil, 1);
        text.Children.Add(pencil);

        Grid.SetRow(text, 1);
        grid.Children.Add(text);

        border.Child = grid;

        border.MouseEnter += (_, _) =>
        {
            trash.Visibility = Visibility.Visible;
            pencil.Visibility = Visibility.Visible;
            if (!theme.Favorite) heart.Visibility = Visibility.Visible;
        };
        border.MouseLeave += (_, _) =>
        {
            trash.Visibility = Visibility.Collapsed;
            pencil.Visibility = Visibility.Collapsed;
            if (!theme.Favorite) heart.Visibility = Visibility.Collapsed;
        };
        border.MouseLeftButtonUp += (_, e) =>
        {
            if (e.Handled) return;
            ApplyTheme(theme);
        };

        return border;
    }

    private static Border MakeIcon(string glyph, Color color, double size, Action onClick)
    {
        var border = new Border
        {
            Width = size,
            Height = size,
            CornerRadius = new CornerRadius(6),
            Background = new SolidColorBrush(Color.FromArgb(0xE0, 0x1A, 0x1A, 0x1E)),
            Cursor = Cursors.Hand,
            Child = new TextBlock
            {
                Text = glyph,
                FontSize = 13,
                Foreground = new SolidColorBrush(color),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
            },
        };
        border.MouseLeftButtonUp += (_, e) =>
        {
            e.Handled = true;
            onClick();
        };
        return border;
    }

    // ---------- 操作 ----------

    private async void ApplyTheme(ThemeItem theme)
    {
        if (_applying) return;
        _applying = true;
        _status.Text = $"正在应用 #{theme.Number:00} {theme.Name}…";

        ThemePrefs.Write(theme.Id, "transparency", _usage.Intensity);
        if (BlurPatch.IsPatched()) ThemePrefs.Write(theme.Id, "blur", _usage.Blur);

        var result = await Task.Run(() => Engine.ApplyTheme(theme.Id, out var message) ? (ok: true, message) : (ok: false, message));
        _applying = false;

        if (result.ok)
        {
            Engine.BumpCount(theme.Id);
            _status.Text = $"已切换：#{theme.Number:00} {theme.Name}";
        }
        else
        {
            _status.Text = result.message;
        }
        RefreshThemes();
    }

    private void AddWallpapers()
    {
        var dialog = new Microsoft.Win32.OpenFileDialog
        {
            Title = "选择要添加的壁纸",
            Multiselect = true,
            Filter = "图片|*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif|所有文件|*.*",
        };
        if (dialog.ShowDialog() != true) return;

        var added = 0;
        foreach (var file in dialog.FileNames)
        {
            if (Engine.ImportWallpaper(file, null) != null) added++;
        }
        RefreshThemes();
        _status.Text = added > 0 ? $"已添加 {added} 张壁纸" : "没有添加成功，请确认是有效图片";
    }

    private void EditTheme(ThemeItem theme)
    {
        var dialog = new EditDialog(theme.Name, theme.Number) { Owner = this };
        if (dialog.ShowDialog() != true) return;

        var name = dialog.ThemeName.Trim();
        if (!string.IsNullOrWhiteSpace(name) && name != theme.Name) Engine.RenameTheme(theme.Id, name);
        if (dialog.Number is >= 1 and <= 999 && dialog.Number != theme.Number) Engine.SetNumber(theme.Id, dialog.Number);

        RefreshThemes();
        _status.Text = "已保存修改";
    }

    private void DeleteTheme(ThemeItem theme)
    {
        if (ReadActiveThemeId() == theme.Id)
        {
            MessageBox.Show(this, "这张壁纸正在使用中，请先切换到其他壁纸再删除。", "gpt壁纸",
                MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }
        var confirm = MessageBox.Show(this,
            $"「{theme.Name}」会从图库移除，磁盘上的图片也会一起删除，无法恢复。",
            "删除壁纸？", MessageBoxButton.YesNo, MessageBoxImage.Warning);
        if (confirm != MessageBoxResult.Yes) return;

        Engine.DeleteTheme(theme.Id);
        var usage = UsageStore.Load();
        usage.Numbers.Remove(theme.Id);
        usage.Counts.Remove(theme.Id);
        usage.Favorites.Remove(theme.Id);
        UsageStore.Save(usage);

        RefreshThemes();
        _status.Text = $"已删除「{theme.Name}」";
    }

    private void ToggleFavorite(ThemeItem theme)
    {
        Engine.ToggleFavorite(theme.Id);
        RefreshThemes();
    }

    private async void RestoreOriginal()
    {
        if (_applying) return;
        _applying = true;
        _status.Text = "正在恢复默认外观…";
        var result = await Task.Run(() => Engine.RestoreOriginal(out var message) ? (ok: true, message) : (ok: false, message));
        _applying = false;
        _status.Text = result.message;
        RefreshThemes();
    }

    private async void CheckForUpdate()
    {
        _status.Text = "正在检查更新…";
        try
        {
            using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(12) };
            http.DefaultRequestHeaders.UserAgent.ParseAdd("gpt-wallpaper");
            var json = await http.GetStringAsync("https://api.github.com/repos/08meteor/gpt-wallpaper/releases/latest");
            using var doc = JsonDocument.Parse(json);
            var tag = (doc.RootElement.TryGetProperty("tag_name", out var t) ? t.GetString() : null)?.TrimStart('v', 'V') ?? "";
            if (string.IsNullOrEmpty(tag))
            {
                _status.Text = "检查更新失败：返回内容异常";
                return;
            }
            if (IsNewer(tag, AppVersion))
            {
                _status.Text = $"发现新版本 v{tag}";
                var result = MessageBox.Show(this,
                    $"发现新版本 v{tag}（当前 v{AppVersion}）。\n\n是否打开下载页面？",
                    "检查更新", MessageBoxButton.YesNo, MessageBoxImage.Information);
                if (result == MessageBoxResult.Yes)
                {
                    System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo
                    {
                        FileName = "https://github.com/08meteor/gpt-wallpaper/releases/latest",
                        UseShellExecute = true,
                    });
                }
            }
            else
            {
                _status.Text = $"已是最新版本 v{AppVersion}";
            }
        }
        catch (Exception ex)
        {
            _status.Text = "检查更新失败，请检查网络后重试";
            System.Diagnostics.Debug.WriteLine(ex);
        }
    }

    private static bool IsNewer(string candidate, string current)
    {
        var a = candidate.Split('.').Select(x => int.TryParse(x, out var n) ? n : 0).ToArray();
        var b = current.Split('.').Select(x => int.TryParse(x, out var n) ? n : 0).ToArray();
        for (var i = 0; i < Math.Max(a.Length, b.Length); i++)
        {
            var x = i < a.Length ? a[i] : 0;
            var y = i < b.Length ? b[i] : 0;
            if (x != y) return x > y;
        }
        return false;
    }

    private void ToggleRandom()
    {
        _usage.Random.Enabled = !_usage.Random.Enabled;
        _lastRandom = DateTime.Now;
        PersistRandom();
        RefreshThemes();
    }

    private int IntervalMinutes()
    {
        var idx = Math.Clamp(_intervalBox.SelectedIndex, 0, 4);
        return new[] { 5, 10, 30, 60, 120 }[idx];
    }

    private void PersistRandom()
    {
        var usage = UsageStore.Load();
        usage.Random.Enabled = _usage.Random.Enabled;
        usage.Random.IntervalMinutes = IntervalMinutes();
        UsageStore.Save(usage);
        _usage = usage;
    }

    private void RandomTick()
    {
        if (!_usage.Random.Enabled || _applying) return;
        if ((DateTime.Now - _lastRandom).TotalMinutes < IntervalMinutes()) return;
        _lastRandom = DateTime.Now;
        var pool = _themes.Where(t => t.Id != ReadActiveThemeId()).ToList();
        if (pool.Count == 0) return;
        ApplyTheme(pool[Random.Shared.Next(pool.Count)]);
    }
}

public sealed class EditDialog : Window
{
    private readonly TextBox _name;
    private readonly TextBox _number;

    public string ThemeName => _name.Text;
    public int Number => int.TryParse(_number.Text.Trim(), out var n) ? n : 0;

    public EditDialog(string name, int number)
    {
        Title = "编辑壁纸";
        Width = 380;
        Height = 210;
        ResizeMode = ResizeMode.NoResize;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Background = new SolidColorBrush(Color.FromRgb(0xF7, 0xF7, 0xF9));

        var panel = new StackPanel { Margin = new Thickness(18) };
        panel.Children.Add(new TextBlock { Text = "名称", FontSize = 12, Foreground = new SolidColorBrush(Color.FromRgb(0x5C, 0x5C, 0x62)) });
        _name = new TextBox { Text = name, Height = 30, Margin = new Thickness(0, 4, 0, 12), VerticalContentAlignment = VerticalAlignment.Center };
        panel.Children.Add(_name);

        panel.Children.Add(new TextBlock { Text = "编号（1–999，冲突会自动互换）", FontSize = 12, Foreground = new SolidColorBrush(Color.FromRgb(0x5C, 0x5C, 0x62)) });
        _number = new TextBox { Text = number.ToString(), Height = 30, Margin = new Thickness(0, 4, 0, 16), VerticalContentAlignment = VerticalAlignment.Center };
        panel.Children.Add(_number);

        var buttons = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        var cancel = new Button { Content = "取消", Width = 84, Height = 30, Margin = new Thickness(0, 0, 8, 0) };
        cancel.Click += (_, _) => { DialogResult = false; Close(); };
        var ok = new Button { Content = "保存", Width = 84, Height = 30, IsDefault = true };
        ok.Click += (_, _) => { DialogResult = true; Close(); };
        buttons.Children.Add(cancel);
        buttons.Children.Add(ok);
        panel.Children.Add(buttons);

        Content = panel;
        Loaded += (_, _) => { _name.Focus(); _name.SelectAll(); };
    }
}
