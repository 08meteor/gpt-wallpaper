# gpt-wallpaper

A native macOS wallpaper manager for your [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin) theme library.
Numbered wallpapers, usage counters, a ★ favorite marker, scheduled random rotation, and an "Add wallpaper"
flow that turns any image into a matching theme pack.

[中文说明](README.md)

[![build](https://github.com/08meteor/gpt-wallpaper/actions/workflows/build.yml/badge.svg)](https://github.com/08meteor/gpt-wallpaper/actions/workflows/build.yml)
[![release](https://img.shields.io/github/v/release/08meteor/gpt-wallpaper)](https://github.com/08meteor/gpt-wallpaper/releases/latest)

**⬇️ [Download the latest gpt-wallpaper-macos.zip](https://github.com/08meteor/gpt-wallpaper/releases/latest)** (unzip to get `gpt壁纸.app`, no build needed)

> ## Important: this is a derivative tool, not the original software
>
> This project is a **companion tool built on top of someone else's software, `CodexDreamSkin-v1.5.21.dmg`**.
>
> - Upstream project: **[Fei-Away/Codex-Dream-Skin](https://github.com/Fei-Away/Codex-Dream-Skin)** (MIT, ~15.5k stars)
> - Upstream release asset: `CodexDreamSkin-v1.5.21.dmg`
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

## Download

Grab `gpt-wallpaper-macos.zip` from [Releases](https://github.com/08meteor/gpt-wallpaper/releases/latest)
and unzip it to get `gpt壁纸.app`. CI builds it with an ad-hoc signature; on first launch, if Gatekeeper
blocks it, right-click the app → **Open**, or use System Settings → Privacy & Security → **Open Anyway**.

## Features

| Feature | Description |
|---|---|
| Native window | AppKit app, no browser involved |
| Numbering | Each wallpaper gets a stable `#01`–`#NN` id; new ones continue the sequence |
| Usage count | Incremented on every successful apply, persisted in `usage.json` |
| ★ Favorite | Automatically marks the most-used wallpaper |
| Random rotation | On/off toggle with interval (5/10/30/60/120 min) |
| ＋ Add wallpaper | Native multi-select panel; converts, pads to 16:9, extracts a palette, writes `theme.json` |
| Gray UI | Neutral gray, readable in both light and dark system appearance |
| Three palettes | White / gray / black, optionally following the system appearance |
| Panel blur | Slider for the ChatGPT panel glass blur (0–30 px, 20-point steps, 0 disables) |
| Wallpaper intensity | How strongly the wallpaper shows through (0–100%, 20-point steps), independent of panel blur |
| Pencil edit | Hover a card, click the pencil next to the name to edit name and number |
| AI auto-naming | On-device Vision classifies the scene and combines it with the dominant hue (offline, free) |
| Unique numbers | No duplicate numbers: conflicts swap automatically and are normalised on launch |
| Delete | Hover a card and click the red trash icon at the top-right; confirms before deleting and recycles the number |
| Animated GIF | Animated GIF wallpapers are supported; large files are re-encoded to fit |
| Favorites (♥) | Heart badge at the bottom-right; **favorites pin to the top** without changing their numbers |
| Rename / renumber | Right-click a card → *Rename…* / *Change number…*; conflicting numbers swap automatically |

## Requirements

- macOS 13+
- [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin) installed and launched at least once
  (engine lives in `~/.codex/codex-dream-skin-studio`)
- Upstream's `switch-theme-macos.sh`, which this app invokes to actually apply a theme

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
