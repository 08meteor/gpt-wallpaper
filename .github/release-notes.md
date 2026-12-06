**macOS + Windows 双平台**壁纸管理器，用来给 Codex Dream Skin 换壁纸。

- macOS：下载 `gpt-wallpaper-macos.zip`，解压即用
- Windows：下载 `gpt-wallpaper-setup.exe`，装完自动建桌面图标

## 本版重点

- **支持动态壁纸**：可以直接选视频（mp4/mov/m4v/avi/mkv/webm），自动截取 3 秒、正放倒放拼成无缝循环；GIF 动图同样可用
- **为什么只有 3 秒**：ChatGPT 渲染层给壁纸的 CSS 变量有 2MB 硬上限，超出会被静默丢弃；3 秒 480p GIF 正好卡在限制内



- **再次降低内存**：卡片按可视区动态挂载，离屏卡片直接移出视图树（图层缓冲立即释放）；实测常驻内存 42 MB → **35 MB**
- **Windows 同步**：改用固定尺寸槽位 + 按可视区构建卡片，离屏卡片内容释放；缩略图解码宽度限制 420px
- **内存占用大幅降低**：壁纸列表改用按需生成的缩略图，只为可见卡片加载，实测常驻内存从 171 MB 降到 35 MB（约 −80%）
- **滚动更顺**：卡片视图复用，切换/收藏时不再整片重建

## 功能

- **编号**：每套壁纸固定 `#01`–`#NN`，新增自动续号，不会打乱已有编号
- **使用次数**：每次切换成功自动 +1
- **★ 最爱**：自动标记使用次数最多的壁纸
- **随机更换**：开关 + 间隔（5/10/30/60/120 分钟），可随时关闭
- **＋ 添加壁纸**：原生多选面板，自动转码、补 16:9、提取配色并生成主题包
- **修复**：连续快速导入多张时主题 ID 会撞车、互相覆盖（v1.6.3 改用随机 ID）
- **本地 AI 自动取名**：用 Apple Vision 识别场景（海/雪/夜空/樱花/城市…）再结合主色相起名，
  完全离线、免费；不满意可用铅笔改
- **灰色界面**：中性灰底，浅色/深色系统外观下都能看清
- **收藏**：点右下角爱心即可收藏，收藏的壁纸置顶显示，编号不变
- **删除**：鼠标移到图片上，右上角出现红色垃圾桶，点击二次确认后删除（连带图片文件与编号回收）
- **改名 / 改编号**：鼠标移到卡片上，名称右侧出现铅笔图标，点它就能同时改名称和编号；
  也可右键 →「编辑名称与编号…」。编号冲突自动互换
- **编号唯一性保障**：启动时统一校正，重复编号自动重排、已删除主题的编号自动回收；
  改成已被占用的编号会与对方互换并给出提示
- **GIF 动图**：支持导入动图壁纸（超过约 1.4 MB 会自动压帧/缩放），动图在 ChatGPT 背景里真的会动
- **内置 9 张初始壁纸**：首次启动自动导入，装好即用

## Windows 版（首版）

- 安装包：下载 `gpt-wallpaper-setup.exe` 双击安装，自动创建**桌面快捷方式**与开始菜单项（带应用图标）
- 免安装：下载 `gpt-wallpaper-windows.zip`，解压后双击 `INSTALL.cmd` 也能创建桌面图标
- 自包含单文件，目标机不需要预装 .NET
- 需要先安装官方 Windows 版 Codex Dream Skin（数据目录 `%LOCALAPPDATA%\CodexDreamSkin`）
- 已实现：列表 / 编号 / 收藏 / 切换 / 添加 / 改名改编号 / 删除 / 随机更换 / 壁纸强度 / 面板模糊
- 首次启动自动导入内置的 9 张壁纸（与 macOS 版一致）
- 暂缺：AI 取名（依赖 macOS Vision）

首版没有条件做完整实机测试，遇到问题欢迎反馈。

## 安装

1. 下载 `gpt-wallpaper-macos.zip`
2. 解压得到 `gpt壁纸.app`，拖进「应用程序」
3. 首次打开若被 Gatekeeper 拦截：右键点 App → **打开**，或到「系统设置 → 隐私与安全性」点「仍要打开」

产物为 CI 构建的 ad-hoc 签名版本，未做公证。

## 依赖

需要先安装上游 [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin)
（`CodexDreamSkin-v1.5.21.dmg`），并至少启动过一次，引擎在 `~/.codex/codex-dream-skin-studio`。

## 署名

本项目是**基于他人软件 `CodexDreamSkin-v1.5.21.dmg` 后续开发的配套工具**，不是原创软件。

- 上游项目：[Fei-Away/Codex-Dream-Skin](https://github.com/Fei-Away/Codex-Dream-Skin)（MIT）
- 上游负责把主题注入 ChatGPT / Codex；本项目只负责管理壁纸、生成主题包、调用上游的 `switch-theme-macos.sh`

## 兼容性补丁

针对 Codex 26.1123 的三处问题（顶栏选择器改名、blob URL 失效、窗口底色遮住壁纸），
说明与改法见仓库内 [`patches/README.md`](https://github.com/08meteor/gpt-wallpaper/blob/main/patches/README.md)。

## 校验

`gpt-wallpaper-macos.zip.sha256` 为同名 zip 的 SHA-256：

```bash
shasum -a 256 -c gpt-wallpaper-macos.zip.sha256
```

## 联系与投稿

有建议、Bug 反馈或壁纸投稿，欢迎联系作者：

- 邮箱：**zhumaoqing88@gmail.com**
- 邮箱：**15927080372@163.com**
- **QQ（推荐）：1809875746**

壁纸投稿请附上原图与想要的名称，我会检查后加进 `wallpapers/`。