# gpt壁纸 / gpt-wallpaper

[English](README.en.md)

[![build](https://github.com/08meteor/gpt-wallpaper/actions/workflows/build.yml/badge.svg)](https://github.com/08meteor/gpt-wallpaper/actions/workflows/build.yml)
[![release](https://img.shields.io/github/v/release/08meteor/gpt-wallpaper)](https://github.com/08meteor/gpt-wallpaper/releases/latest)

**支持 macOS 与 Windows** ｜ 原生桌面应用，不依赖浏览器 ｜ 自包含，目标机无需预装运行时

⬇️ **[macOS 版](https://github.com/08meteor/gpt-wallpaper/releases/latest)**（`gpt-wallpaper-macos.zip`，解压即得 `gpt壁纸.app`）
　⬇️ **[Windows 安装包](https://github.com/08meteor/gpt-wallpaper/releases/latest)**（`gpt-wallpaper-setup.exe`，装完自动建桌面图标）

一个跨平台壁纸管理器（macOS 用 Swift/AppKit，Windows 用 C# WPF）：给自己的
[Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin) 图库换壁纸，带编号、使用次数统计、
★ 最爱、定时随机切换，以及「添加壁纸」——选几张图就自动生成配套配色主题。

> ## 重要：这是二次开发，不是原创软件
>
> 本项目是**基于他人软件 `CodexDreamSkin-v1.5.21.dmg`（macOS）与 `CodexDreamSkin-Setup-v1.5.21.exe`（Windows）开发出来的配套工具**。
>
> - 上游项目：**[Fei-Away/Codex-Dream-Skin](https://github.com/Fei-Away/Codex-Dream-Skin)**（MIT，约 15.5k stars）
> - 上游发布物：macOS `CodexDreamSkin-v1.5.21.dmg`、Windows `CodexDreamSkin-Setup-v1.5.21.exe`
> - 本仓库**不包含**上游的引擎脚本、注入器、安装包或任何官方二进制，只包含我自己写的管理器（Swift / C#）和补丁说明
>
> 上游负责把主题注入 ChatGPT/Codex；本项目只负责**管理壁纸、生成主题包、调用上游的切换脚本**。

## 联系与投稿

有建议、Bug 反馈或壁纸投稿，欢迎联系作者：

- 邮箱：**zhumaoqing88@gmail.com**
- 邮箱：**15927080372@163.com**
- **QQ（推荐）：1809875746**

壁纸投稿请附上原图与想要的名称，我会检查后加进 `wallpapers/`。

![主界面](docs/screenshot-manager.jpg)

## 自带壁纸

![初始壁纸](wallpapers/preview.jpg)

仓库里 `wallpapers/` 附了 9 张初始壁纸（作者原创），编号与程序内一致：

| | | |
|---|---|---|
| #01 白龙娘 · 极光霜原 | #02 白龙娘 · 碧海晴岚 | #06 绯焰 · 锁链蔷薇 |
| #07 GPT娘 · 白龙月夜 | #11 白龙娘 · 月悬霓城 | #12 白龙娘 · 霓樱夜雨 |
| #14 白龙娘 · 樱岸春昼 | #15 白龙娘 · 星屑长夜 | #19 白龙娘 · 深夜自拍 |

**这 9 张已内置进 App**：首次启动会自动导入到图库，装好即用；也可以点「＋ 添加壁纸」手动再导入，详见 [wallpapers/README.md](wallpapers/README.md)。

## 下载与安装

两个平台都从 [Releases](https://github.com/08meteor/gpt-wallpaper/releases/latest) 下载。

### macOS

| 文件 | 说明 |
|---|---|
| `gpt-wallpaper-macos.zip` | 解压得到 `gpt壁纸.app`，拖到桌面或「应用程序」即可 |

CI 构建的是 ad-hoc 签名版本，首次打开若被 Gatekeeper 拦截，右键点 App → **打开**，
或在「系统设置 → 隐私与安全性」里点「仍要打开」。

### Windows

| 文件 | 说明 |
|---|---|
| `gpt-wallpaper-setup.exe` | **推荐**。双击安装，自动创建桌面快捷方式（带图标）与开始菜单项，可在控制面板卸载 |
| `gpt-wallpaper-windows.zip` | 免安装。解压后直接运行 `gpt-wallpaper.exe`；想要桌面图标就双击 `INSTALL.cmd`（无需管理员权限） |

exe 是自包含单文件，目标机不需要安装 .NET 运行时。

两种方式都需要**先安装官方 Windows 版 Codex Dream Skin**，数据目录为 `%LOCALAPPDATA%\CodexDreamSkin`。

## 功能

| 功能 | 说明 | macOS | Windows |
|---|---|---|---|
| 原生窗口 | 不依赖浏览器 | ✅ | ✅ |
| 编号 | 每套壁纸固定 `#01`–`#NN`，新增自动续号；**编号永不重复** | ✅ | ✅ |
| 使用次数 | 每次切换成功自动 +1，持久化到 `usage.json` | ✅ | ✅ |
| ★ 最爱 | 自动标记使用次数最多的壁纸 | ✅ | ✅ |
| 收藏（♥） | 爱心标记，**收藏的壁纸置顶显示**，编号不变 | ✅ | ✅ |
| 随机更换 | 开关 + 间隔（5/10/30/60/120 分钟） | ✅ | ✅ |
| ＋ 添加壁纸 | 多选导入，自动转码、补齐 16:9、提取配色、生成 `theme.json` | ✅ | ✅ |
| 首次内置壁纸 | 首次启动自动导入仓库里的 9 张壁纸 | ✅ | ✅ |
| 铅笔编辑 | 悬停卡片，点名称右侧铅笔同时改名称与编号 | ✅ | ✅ |
| 删除壁纸 | 悬停时图片右上角红色垃圾桶，确认后删除并回收编号 | ✅ | ✅ |
| 壁纸强度 | 壁纸在 ChatGPT 里的呈现强弱（0–100%，每 20 一档） | ✅ | ✅ |
| 面板模糊 | 面板毛玻璃强度（0–30 px，每 20 一档） | ✅ | ✅ |
| 不使用壁纸 | 一键恢复官方原貌，不删除任何壁纸 | ✅ | ✅ |
| 检查更新 | 联网核对 GitHub 最新版本，可直接打开下载页 | ✅ | ✅ |
| GIF 动图壁纸 | 支持动图，过大时压帧缩放并保留动画 | ✅ | ✅ |
| 三套配色 | 白 / 灰 / 黑，可跟随系统 | ✅ | — |
| AI 自动取名 | 本机 Vision 识别场景 + 主色相命名（离线免费） | ✅ | — |

> Windows 版缺少的两项依赖 macOS 特性（Appearance API 与 Vision 框架），其余功能对齐。

## 运行要求

两个平台都需要**先安装并启动过一次上游的 [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin)**，
本项目只调用它的引擎完成真正的切换。

| 平台 | 要求 |
|---|---|
| macOS | macOS 13+，引擎在 `~/.codex/codex-dream-skin-studio`（含 `switch-theme-macos.sh`） |
| Windows | Windows 10/11 x64，引擎在 `%LOCALAPPDATA%\CodexDreamSkin\engine`（含 `start-dream-skin.ps1`） |

## 数据位置

macOS：

```
~/Library/Application Support/CodexDreamSkinStudio/
├── themes/<id>/          # 主题包：background.jpg / background.gif + theme.json
├── theme/                # 当前生效的主题（上游读写）
├── theme-preferences.json# 每套主题的壁纸强度 / 面板模糊
└── usage.json            # 本程序的编号 / 次数 / 收藏 / 随机开关
```

Windows：

```
%LOCALAPPDATA%\CodexDreamSkin\
├── themes/<id>/          # 主题包
├── active-theme/         # 当前生效的主题（上游读写）
├── theme-preferences.json
├── usage.json            # 本程序的数据
└── engine/               # 上游安装的引擎（含 scripts/、assets/）
```

## 构建

```bash
cd app
swiftc -O main.swift -o DreamSkinManager
```

打包成 `.app`（图标 + Info.plist）：

```bash
bash build.sh          # 见 app/build.sh
```

## 目录

```
app/       Swift 源码 + 图标生成脚本 + 构建脚本
tools/     theme-picker.py（早期的浏览器版选择器，保留作参考）
patches/   为适配新版 Codex 打的三个补丁说明
docs/      截图
```

## 许可证

本仓库的**代码**采用 MIT（见 `LICENSE`）。上游的代码、商标、DMG 与壁纸素材不在此授权范围内，
版权归各自作者所有，详见 `NOTICE.md`。

## 免责声明

非官方项目，与 OpenAI 无隶属关系。Codex / ChatGPT 是其各自权利人的商标。
