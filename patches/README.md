# 兼容性补丁（Codex 26.1123+）

本项目管理器依赖上游 Codex Dream Skin 的引擎脚本。在 **Codex 26.1123.92249** 上，
上游 v1.5.21 有三处失效，需要打补丁才能正常显示壁纸。

> 这些补丁改的是**已安装的引擎副本** `~/.codex/codex-dream-skin-studio/`，
> 重装或升级 Codex Dream Skin 会被覆盖，需要重新打。

---

## 补丁 1：顶栏选择器改名（L1 校验失败）

Codex 26.1123 把顶栏标记从 `data-app-shell-header-edge-scroll` 换成了 **`data-app-shell-titlebar`**，
而 `header-tint` 是 L1 必需选择器，缺失会导致注入器自检失败、报
`Injection verification failed` 并把注入器停掉。

两处都要改（后者是**内联在预构建产物里的**，只改前者不生效）：

### `assets/selectors.json`

```diff
- "selector": "header:is(.app-header-tint, [data-app-shell-header-edge-scroll], [class*=\"_Header_\"])"
+ "selector": "header:is(.app-header-tint, [data-app-shell-header-edge-scroll], [data-app-shell-titlebar], [class*=\"_Header_\"])"
```

### `assets/renderer-inject.js`

文件第 3 行的 `SELECTOR_CONTRACT` 常量是整段 JSON，做同样的字符串替换：

```diff
- [data-app-shell-header-edge-scroll], [class*="_Header_"]
+ [data-app-shell-header-edge-scroll], [data-app-shell-titlebar], [class*="_Header_"]
```

---

## 补丁 2：失效的 blob URL（壁纸先出现再变黑）

注入器把壁纸转成 `blob:` 对象地址，随后清理逻辑 `revokeObjectURL` 把它释放掉，
但 CSS 里还引用着这个死链 → 壁纸有时能画、有时是黑的。

`assets/renderer-inject.js` 里直接用传入的 data URL，不再创建 blob：

```diff
- const artUrl = (() => {
-   const comma = artDataUrl.indexOf(",");
-   const mime = /^data:([^;,]+)/.exec(artDataUrl)?.[1] || "image/png";
-   const binary = atob(artDataUrl.slice(comma + 1));
-   const bytes = new Uint8Array(binary.length);
-   for (let index = 0; index < binary.length; index += 1) bytes[index] = binary.charCodeAt(index);
-   return URL.createObjectURL(new Blob([bytes], { type: mime }));
- })();
+ // 直接用 data URL：blob URL 会被清理逻辑 revoke，导致 CSS 里的背景图失效
+ const artUrl = artDataUrl;
```

同时给两处 `revokeObjectURL` 加保护（`renderer-inject.js` 与 `scripts/injector.mjs`）：

```diff
- if (state?.artUrl) URL.revokeObjectURL(state.artUrl);
+ if (state?.artUrl && String(state.artUrl).startsWith('blob:')) URL.revokeObjectURL(state.artUrl);
```

---

## 补丁 3：不透明的窗口底色（壁纸被盖住）

Codex 26.1123 新增了 `.macos-window-backdrop` 这一层，整窗不透明，正好盖在 `body` 的壁纸上方。
在 `assets/dream-skin.css` 末尾追加：

```css
html[data-dream-skin="active"] .macos-window-backdrop {
  background: transparent !important;
}
```

---

## 验证

```bash
~/.codex/codex-dream-skin-studio/scripts/doctor-macos.sh --require-live
# 期望： "pass": true, "live": true
```

---

## 补丁 4：面板毛玻璃强度可调（blur）

主题里 16 处 `backdrop-filter` 是写死的像素值，且"沉浸模式"下还有一批
`backdrop-filter: none !important` 把玻璃效果整体关掉。要让它可调：

### `assets/dream-skin.css`

把 `blur(Npx)` 换成按比例缩放的变量（N/10 为系数，默认 10px）：

```diff
- backdrop-filter: blur(10px) saturate(106%) !important;
+ backdrop-filter: blur(calc(var(--ds-ui-blur, 10px) * 1)) saturate(106%) !important;
```

同时把 `backdrop-filter: none !important;`（16 处）改成受变量控制，否则变量不起作用：

```diff
- backdrop-filter: none !important;
+ backdrop-filter: blur(calc(var(--ds-ui-blur, 10px) * 0.6)) saturate(108%) !important;
```

### `assets/theme-preferences.mjs`

新增 `readThemeBlur(themeId)`，从 `theme-preferences.json` 的 `themes[id].blur` 读取（0–40）。

### `scripts/injector.mjs`

```diff
+ import { readThemeTransparency, readThemeBlur, themePreferencesPath } from "../assets/theme-preferences.mjs";
...
  if (userTransparency !== undefined) theme.userTransparency = userTransparency;
+ const userBlur = await readThemeBlur(theme.id, { preferencesPath: themePreferencesPath("darwin"), ...preferenceOptions });
+ if (userBlur !== undefined) theme.userBlur = userBlur;
```

### `assets/renderer-inject.js`

```js
if (typeof THEME.userBlur === "number" && THEME.userBlur >= 0 && THEME.userBlur <= 40) {
  setStyleProperty(root, "--ds-ui-blur", THEME.userBlur + "px");
} else {
  root.style.removeProperty("--ds-ui-blur");
}
```

---

## 补丁 5：GIF 动图壁纸

引擎原本只认 `background.{jpg,png,webp}`，GIF 会直接报
`Unsupported theme image format: .gif`。要支持动图需要放行三处：

### `assets/theme-package-validator.mjs`

```diff
  const BACKGROUND_MEDIA = new Map([
    ["background.webp", "image/webp"],
    ["background.jpg", "image/jpeg"],
    ["background.png", "image/png"],
+   ["background.gif", "image/gif"],
  ]);
```

### `scripts/injector.mjs`

```diff
- if (![".png", ".jpg", ".jpeg", ".webp"].includes(extension)) {
+ if (![".png", ".jpg", ".jpeg", ".webp", ".gif"].includes(extension)) {
```

```diff
  const mime = extension === ".jpg" || extension === ".jpeg" ? "image/jpeg"
    : extension === ".webp" ? "image/webp"
+   : extension === ".gif" ? "image/gif"
    : "image/png";
```

### `scripts/image-metadata.mjs`

GIF 的宽高在文件头第 6–9 字节（小端），补一个解析分支：

```js
function gifDimensions(bytes) {
  if (bytes.length < 10) return null;
  const signature = ascii(bytes, 0, 6);
  if (signature !== "GIF87a" && signature !== "GIF89a") return null;
  const width = uint16le(bytes, 6);
  const height = uint16le(bytes, 8);
  return width > 0 && height > 0 ? { width, height } : null;
}
```

并在 `readRawDimensions` 里分发：

```js
if (normalized === ".gif" || ascii(bytes, 0, 3) === "GIF") return gifDimensions(bytes);
```

### ⚠️ 大小上限

ChatGPT 渲染层对**单个内联 CSS 值**有约 2 MB 的上限，图片以 base64 内联后体积约放大 1.34 倍。
超过就会被静默丢弃（`--dream-skin-art` 为空，壁纸完全不显示）。

所以动图建议 **≤ 1.4 MB**；`gpt壁纸` 导入时会自动降帧/缩放压到这个范围内。
