# gpt-wallpaper

A desktop wallpaper manager for your [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin) theme library,
**available for both macOS and Windows**. Numbered wallpapers, usage counters, a ★ favorite marker, scheduled random
rotation, and an "Add wallpaper" flow that turns any image into a matching theme pack.

[中文说明](README.md)

[![build](https://github.com/08meteor/gpt-wallpaper/actions/workflows/build.yml/badge.svg)](https://github.com/08meteor/gpt-wallpaper/actions/workflows/build.yml)
[![release](https://img.shields.io/github/v/release/08meteor/gpt-wallpaper)](https://github.com/08meteor/gpt-wallpaper/releases/latest)

**Supported on macOS and Windows** · native desktop apps, no browser involved · self-contained, no runtime required

⬇️ **[macOS](https://github.com/08meteor/gpt-wallpaper/releases/latest)** (`gpt-wallpaper-macos.zip`, unzip to get `gpt壁纸.app`)
　⬇️ **[Windows installer](https://github.com/08meteor/gpt-wallpaper/releases/latest)** (`gpt-wallpaper-setup.exe`, creates a desktop shortcut)

> ## Important: this is a derivative tool, not the original software
>
> This project is a **companion tool built on top of someone else's software: `CodexDreamSkin-v1.5.21.dmg` (macOS) and `CodexDreamSkin-Setup-v1.5.21.exe` (Windows)**.
>
> - Upstream project: **[Fei-Away/Codex-Dream-Skin](https://github.com/Fei-Away/Codex-Dream-Skin)** (MIT, ~15.5k stars)
> - Upstream release assets: `CodexDreamSkin-v1.5.21.dmg`, `CodexDreamSkin-Setup-v1.5.21.exe`
> - This repository does **not** contain upstream engine scripts, injectors, the DMG, or any official binaries.
>   It only contains the manager I wrote and notes about the compatibility patches.
>
> Upstream injects themes into the ChatGPT / Codex desktop app; this project only manages wallpapers,
> generates theme packs, and calls upstream's `switch-theme-macos.sh` to apply them.

## Contact & submissions

Suggestions, bug reports, or wallpaper submissions are welcome:

- Email: **zhumaoqing88@gmail.com**
- Email: **15927080372@163.com**
- **QQ (preferred): 1809875746**

For wallpaper submissions please include the original image and a preferred name.

![Manager window](docs/screenshot-manager.jpg)

## Bundled wallpapers

![初始壁纸](wallpapers/preview.jpg)

`wallpapers/` ships 9 starter wallpapers (original artwork by the repo author), numbered to match the app:

| | | |
|---|---|---|
| #01 Aurora Frost | #02 Azure Shore | #06 Ember Rose |
| #07 White Dragon Night | #11 Moonlit Neon | #12 Neon Sakura |
| #14 Spring Blossom | #15 Stardust Night | #19 Late-night Selfie |

**They ship inside the app**: imported automatically on first launch, no manual step needed. You can still use **＋ Add wallpaper** for your own images — see [wallpapers/README.md](wallpapers/README.md).

## Download & install

Both platforms ship from [Releases](https://github.com/08meteor/gpt-wallpaper/releases/latest).

### macOS

| File | Notes |
|---|---|
| `gpt-wallpaper-macos.zip` | Unzip and move `gpt壁纸.app` to the Desktop or Applications |

The builds are ad-hoc signed. On first launch Gatekeeper may block it: right-click the app → **Open**,
or allow it under System Settings → Privacy & Security.

### Windows

| File | Notes |
|---|---|
| `gpt-wallpaper-setup.exe` | **Recommended.** Installs to Program Files, creates desktop and Start-menu shortcuts, adds an uninstall entry |
| `gpt-wallpaper-windows.zip` | Portable. Run `gpt-wallpaper.exe`, or double-click `INSTALL.cmd` for a desktop shortcut (no admin required) |

The exe is a self-contained single file; no .NET runtime needed on the target machine.

Both options require the official **Codex Dream Skin for Windows** to be installed first
(`%LOCALAPPDATA%\CodexDreamSkin`).

## Features

| Feature | macOS | Windows |
|---|---|---|
| Native window (no browser) | ✅ | ✅ |
| Numbering — never duplicated | ✅ | ✅ |
| Usage counters | ✅ | ✅ |
| ★ most-used marker | ✅ | ✅ |
| Favorites pinned to top | ✅ | ✅ |
| Scheduled random rotation | ✅ | ✅ |
| Add wallpapers (auto crop / palette / theme pack) | ✅ | ✅ |
| Bundled wallpapers seeded on first run | ✅ | ✅ |
| Pencil edit (name + number) | ✅ | ✅ |
| Delete with number recycling | ✅ | ✅ |
| Wallpaper intensity (0–100%, 20-point steps) | ✅ | ✅ |
| Panel blur (0–30 px, 20-point steps) | ✅ | ✅ |
| Restore original look (no wallpaper) | ✅ | ✅ |
| Check for updates | ✅ | ✅ |
| Animated GIF wallpapers | ✅ | ✅ |
| Three palettes (white / gray / black, follows system) | ✅ | — |
| On-device AI auto-naming (Vision) | ✅ | — |

> The two Windows gaps depend on macOS-only frameworks (Appearance API and Vision); everything else is at parity.

## Requirements

Both platforms require the upstream **[Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin)** to be
installed and launched once; this app only calls its engine to apply themes.

| Platform | Requirement |
|---|---|
| macOS | macOS 13+, engine at `~/.codex/codex-dream-skin-studio` |
| Windows | Windows 10/11 x64, engine at `%LOCALAPPDATA%\CodexDreamSkin\engine` |

## Data location

```
~/Library/Application Support/CodexDreamSkinStudio/
├── themes/<id>/          # theme packs: background.jpg + theme.json
├── theme/                # currently active theme (read/written by upstream)
└── usage.json            # numbering / counters / random toggle
```

## Build

```bash
cd app
swiftc -O main.swift -o DreamSkinManager
```

Package a `.app` bundle (icon + Info.plist):

```bash
cd app
OUT_DIR="$HOME/Desktop" bash build.sh
```

CI builds the same bundle on GitHub-hosted macOS runners and uploads `gpt-wallpaper-macos.zip`;
pushing a `v*` tag also attaches it to a GitHub Release.

## Layout

```
app/       Swift source, icon generator, build script
tools/     theme-picker.py (earlier browser-based picker, kept for reference)
patches/   notes for the three Codex 26.1123 compatibility patches
docs/      screenshots
```

## License

Code in this repository is MIT (see `LICENSE`). Upstream code, trademarks, the DMG and wallpaper
artwork are **not** covered by that license and remain with their respective owners — see `NOTICE.md`.

## Disclaimer

Unofficial project, not affiliated with or endorsed by OpenAI. Codex and ChatGPT are trademarks of
their respective owners.
