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
