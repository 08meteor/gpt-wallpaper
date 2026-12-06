# gpt壁纸 / gpt-wallpaper

[English](README.en.md)

[![build](https://github.com/08meteor/gpt-wallpaper/actions/workflows/build.yml/badge.svg)](https://github.com/08meteor/gpt-wallpaper/actions/workflows/build.yml)
[![release](https://img.shields.io/github/v/release/08meteor/gpt-wallpaper)](https://github.com/08meteor/gpt-wallpaper/releases/latest)

**⬇️ [下载最新版 gpt-wallpaper-macos.zip](https://github.com/08meteor/gpt-wallpaper/releases/latest)**（解压即得 `gpt壁纸.app`，无需编译）

一个 macOS 原生壁纸管理器：给自己的 [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin) 图库换壁纸，
带编号、使用次数统计、★ 最爱、定时随机切换，以及「添加壁纸」——选几张图就自动生成配套配色主题。

> ## 重要：这是二次开发，不是原创软件
>
> 本项目是**基于他人软件 `CodexDreamSkin-v1.5.21.dmg` 开发出来的配套工具**。
>
> - 上游项目：**[Fei-Away/Codex-Dream-Skin](https://github.com/Fei-Away/Codex-Dream-Skin)**（MIT，约 15.5k stars）
> - 上游发布物：`CodexDreamSkin-v1.5.21.dmg`
> - 本仓库**不包含**上游的引擎脚本、注入器、DMG 或任何官方二进制，只包含我自己写的管理器和补丁说明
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

## 下载

从 [Releases](https://github.com/08meteor/gpt-wallpaper/releases/latest) 下载 `gpt-wallpaper-macos.zip`，
解压得到 `gpt壁纸.app`。这是 CI 自动构建的 ad-hoc 签名版本，首次打开若被 Gatekeeper 拦截，
右键点 App → **打开**，或在「系统设置 → 隐私与安全性」里点「仍要打开」。

## Windows 版

同一套数据模型的 C# WPF 版本，源码在 [`windows-app/`](windows-app/)，由 CI 在 `windows-latest` 上构建。

- 安装包 `gpt-wallpaper-setup.exe`：双击安装，自动创建桌面快捷方式（带图标）与开始菜单项
- 免安装 `gpt-wallpaper-windows.zip`：解压后运行 `gpt-wallpaper.exe`，或双击 `INSTALL.cmd` 创建桌面快捷方式
- 需要先安装官方 Windows 版 Codex Dream Skin，数据目录为 `%LOCALAPPDATA%\CodexDreamSkin`
- 已实现：壁纸列表、编号、收藏、切换、添加、改名改编号、删除、随机更换、壁纸强度、面板模糊；首次启动自动导入内置的 9 张壁纸
- 暂未实现：本地 AI 取名（依赖 macOS 的 Vision）

> Windows 版目前是**首版**，作者手上没有 Windows 环境做完整实测，遇到问题请提 Issue。

## 功能

| 功能 | 说明 |
|---|---|
| 原生窗口 | AppKit 写的 macOS 应用，不依赖浏览器 |
| 编号 | 每套壁纸固定 `#01`–`#NN`，新增自动续号 |
| 使用次数 | 每次切换成功自动 +1，持久化到 `usage.json` |
| ★ 最爱 | 自动标记使用次数最多的壁纸 |
| 随机更换 | 开关 + 间隔（5/10/30/60/120 分钟），可随时关闭 |
| ＋ 添加壁纸 | 原生多选面板，自动转码、补齐 16:9、提取配色、生成 `theme.json` |
| 灰色界面 | 中性灰，深色/浅色模式下都能看清 |
| 三套配色 | 白 / 灰 / 黑，可跟随系统外观自动切换 |
| 面板模糊 | 滑杆调节 ChatGPT 面板毛玻璃强度（0–30 px，每 20 一档，0 关闭） |
| 壁纸强度 | 控制壁纸在 ChatGPT 里的呈现强弱（0–100%，每 20 一档，与面板模糊不同） |
| 铅笔编辑 | 鼠标悬停卡片时名称右侧出现铅笔，点击即可同时改名称与编号 |
| AI 自动取名 | 导入时用本机 Vision 识别场景 + 主色相生成名字（离线、免费） |
| 编号唯一 | 改名/改编号后不会出现重复编号：冲突自动互换，启动时统一校正 |
| 删除壁纸 | 悬停时图片右上角出现红色垃圾桶，确认后删除并回收编号 |
| GIF 动图 | 支持动图壁纸，过大时自动压帧缩放（保留动画） |
| 收藏（♥） | 右下角爱心标记，**收藏的壁纸置顶显示**，编号保持不变 |
| 改名 / 改编号 | 右键任意卡片 →「重命名…」「修改编号…」，编号冲突会自动互换 |

## 运行要求

- macOS 13+
- 已安装并至少启动过一次 [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin)（引擎装在 `~/.codex/codex-dream-skin-studio`）
- 上游的 `switch-theme-macos.sh`（本项目调用它完成真正的切换）

## 数据位置

```
~/Library/Application Support/CodexDreamSkinStudio/
├── themes/<id>/          # 主题包：background.jpg + theme.json
├── theme/                # 当前生效的主题（上游读写）
└── usage.json            # 本程序的编号 / 次数 / 随机开关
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
