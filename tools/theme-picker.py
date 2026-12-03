#!/usr/bin/env python3
"""Codex Dream Skin 主题选择器 —— 本地小服务，浏览器里点图换壁纸。

只监听 127.0.0.1，不做任何外网访问。
"""
import json
import os
import re
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STATE = os.path.expanduser("~/Library/Application Support/CodexDreamSkinStudio")
THEMES = os.path.join(STATE, "themes")
THUMBS = os.path.join(STATE, "picker-thumbs")
PREFS = os.path.join(STATE, "theme-preferences.json")
SWITCH = os.path.expanduser("~/.codex/codex-dream-skin-studio/scripts/switch-theme-macos.sh")
PORT = int(os.environ.get("DREAMSKIN_PICKER_PORT", "8765"))
SAFE_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$")

APPLY = {"running": False, "id": None, "message": "", "started": 0}
LOCK = threading.Lock()


def read_json(path, default):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except Exception:
        return default


def write_json(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def active_id():
    d = read_json(os.path.join(STATE, "theme", "theme.json"), {})
    return d.get("id") if isinstance(d, dict) else None


def theme_dirs():
    if not os.path.isdir(THEMES):
        return []
    out = []
    for name in sorted(os.listdir(THEMES)):
        d = os.path.join(THEMES, name)
        if not os.path.isdir(d):
            continue
        meta = read_json(os.path.join(d, "theme.json"), {})
        if not isinstance(meta, dict) or not meta.get("id"):
            continue
        img = None
        for cand in ("background.jpg", "background.jpeg", "background.png", "background.webp"):
            if os.path.isfile(os.path.join(d, cand)):
                img = cand
                break
        if not img:
            continue
        out.append({"id": meta["id"], "name": meta.get("name") or meta["id"], "dir": d, "image": img})
    return out


def transparency_map():
    data = read_json(PREFS, {})
    themes = data.get("themes") if isinstance(data, dict) else {}
    return themes if isinstance(themes, dict) else {}


def thumb_path(theme):
    os.makedirs(THUMBS, exist_ok=True)
    dst = os.path.join(THUMBS, theme["id"] + ".jpg")
    src = os.path.join(theme["dir"], theme["image"])
    try:
        if os.path.isfile(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
            return dst
        subprocess.run(
            ["sips", "-s", "format", "jpeg", "-s", "formatOptions", "80", "-Z", "900", src, "--out", dst],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
    except Exception:
        if os.path.isfile(src):
            return src
    return dst if os.path.isfile(dst) else None


def run_apply(theme_id):
    log = os.path.join(STATE, "picker-apply.log")
    try:
        with open(log, "w", encoding="utf-8") as fh:
            proc = subprocess.Popen(["/bin/bash", SWITCH, "--id", theme_id],
                                    stdout=fh, stderr=subprocess.STDOUT)
            code = proc.wait()
        msg = "已切换到该主题" if code == 0 else "切换失败（exit %d），详见 picker-apply.log" % code
    except Exception as exc:  # pragma: no cover
        msg = "启动切换脚本失败：%s" % exc
    with LOCK:
        APPLY.update(running=False, id=theme_id, message=msg, started=0)


HTML = """<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<title>Codex Dream Skin · 背景选择器</title>
<style>
  :root { color-scheme: dark; }
  * { box-sizing: border-box; }
  body { margin:0; padding:28px 32px 96px; font:14px/1.5 -apple-system, "PingFang SC", sans-serif;
         background:#0c0d10; color:#eee9e3; }
  h1 { font-size:20px; margin:0 0 4px; letter-spacing:.02em; }
  .sub { color:#8f8b86; margin-bottom:22px; font-size:13px; }
  .bar { display:flex; align-items:center; gap:14px; margin-bottom:22px; padding:14px 16px;
         background:#15171c; border:1px solid #23262d; border-radius:12px; }
  .bar b { font-weight:600; }
  input[type=range] { width:260px; accent-color:#d97757; }
  #val { width:3ch; text-align:right; color:#d97757; font-variant-numeric:tabular-nums; }
  .grid { display:grid; gap:18px; grid-template-columns:repeat(auto-fill, minmax(240px, 1fr)); }
  .card { background:#15171c; border:1px solid #23262d; border-radius:14px; overflow:hidden;
          cursor:pointer; transition:transform .12s ease, border-color .12s ease; position:relative; }
  .card:hover { transform:translateY(-2px); border-color:#3a3f49; }
  .card.current { border-color:#d97757; box-shadow:0 0 0 1px #d97757 inset; }
  .thumb { width:100%; aspect-ratio:16/10; object-fit:cover; display:block; background:#0a0b0d; }
  .meta { padding:10px 12px 12px; display:flex; align-items:center; justify-content:space-between; gap:8px; }
  .name { font-size:13px; font-weight:600; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
  .tag { font-size:11px; color:#d97757; border:1px solid #4a2f24; background:#2a1a13;
         padding:1px 6px; border-radius:999px; flex:none; }
  #toast { position:fixed; left:50%; bottom:26px; transform:translateX(-50%);
           background:#1d2027; border:1px solid #31353d; color:#eee9e3; padding:10px 18px;
           border-radius:10px; font-size:13px; opacity:0; pointer-events:none;
           transition:opacity .2s ease; }
  #toast.show { opacity:1; }
</style></head><body>
<h1>Codex Dream Skin · 背景选择器</h1>
<div class="sub">点任意一张图即可把它设为 ChatGPT 的背景主题。</div>
<div class="bar">
  <b>壁纸可见度</b>
  <input id="tr" type="range" min="0" max="100" step="1">
  <span id="val">–</span>
  <span style="color:#6f6b66;font-size:12px">左暗右亮，改完自动应用</span>
</div>
<div class="grid" id="grid"></div>
<div id="toast"></div>
<script>
let active = null;
function toast(msg, ms=2200){ const t=document.getElementById('toast'); t.textContent=msg; t.classList.add('show');
  clearTimeout(t._h); t._h=setTimeout(()=>t.classList.remove('show'), ms); }
async function load(){
  const data = await (await fetch('/themes.json')).json();
  active = data.active;
  const grid = document.getElementById('grid');
  grid.innerHTML = '';
  for (const t of data.themes) {
    const el = document.createElement('div');
    el.className = 'card' + (t.id === active ? ' current' : '');
    el.innerHTML = `<img class="thumb" src="/thumb/${encodeURIComponent(t.id)}.jpg" alt="">
      <div class="meta"><span class="name">${t.name}</span>${t.id===active?'<span class="tag">当前</span>':''}</div>`;
    el.onclick = () => apply(t.id, t.name);
    grid.appendChild(el);
  }
  const cur = data.themes.find(t => t.id === active);
  const tr = document.getElementById('tr');
  tr.value = cur && typeof cur.transparency === 'number' ? cur.transparency : 50;
  document.getElementById('val').textContent = tr.value;
}
async function apply(id, name){
  toast('正在切换：' + name + ' …', 120000);
  const r = await fetch('/apply/' + encodeURIComponent(id), {method:'POST'});
  const j = await r.json().catch(()=>({ok:false}));
  if (!j.ok) { toast(j.message || '切换失败'); return; }
  const t0 = Date.now();
  while (Date.now() - t0 < 150000) {
    await new Promise(r => setTimeout(r, 1500));
    const s = await (await fetch('/current')).json();
    if (!s.running && s.active === id) { toast('已切换到：' + name); load(); return; }
    if (!s.running && s.active !== id) { toast(s.message || '切换未完成'); load(); return; }
  }
  toast('等待超时，请查看 picker-apply.log');
}
let timer = null;
document.getElementById('tr').addEventListener('input', (e) => {
  document.getElementById('val').textContent = e.target.value;
  clearTimeout(timer);
  timer = setTimeout(async () => {
    const r = await fetch('/transparency?value=' + e.target.value, {method:'POST'});
    const j = await r.json().catch(()=>({ok:false}));
    toast(j.ok ? '可见度已设为 ' + e.target.value : (j.message || '设置失败'));
  }, 450);
});
load();
</script></body></html>
"""


class Handler(BaseHTTPRequestHandler):
    server_version = "DreamSkinPicker/1.0"

    def log_message(self, fmt, *args):
        pass

    def _send(self, code, body, ctype="application/json; charset=utf-8"):
        data = body if isinstance(body, bytes) else str(body).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        path = self.path.split("?")[0]
        if path in ("/", "/index.html"):
            return self._send(200, HTML, "text/html; charset=utf-8")
        if path == "/current":
            with LOCK:
                payload = {"active": active_id(), "running": APPLY["running"],
                           "applying": APPLY["id"], "message": APPLY["message"]}
            return self._send(200, json.dumps(payload, ensure_ascii=False))
        if path == "/themes.json":
            prefs = transparency_map()
            themes = [{"id": t["id"], "name": t["name"],
                       "transparency": (prefs.get(t["id"]) or {}).get("transparency")}
                      for t in theme_dirs()]
            return self._send(200, json.dumps({"active": active_id(), "themes": themes}, ensure_ascii=False))
        if path.startswith("/thumb/"):
            tid = path[len("/thumb/"):]
            if tid.endswith(".jpg"):
                tid = tid[:-4]
            if not SAFE_ID.match(tid):
                return self._send(404, b"", "text/plain")
            theme = next((t for t in theme_dirs() if t["id"] == tid), None)
            if not theme:
                return self._send(404, b"", "text/plain")
            src = thumb_path(theme)
            if not src:
                return self._send(404, b"", "text/plain")
            with open(src, "rb") as fh:
                return self._send(200, fh.read(), "image/jpeg")
        return self._send(404, b"", "text/plain")

    def do_POST(self):
        path = self.path.split("?")[0]
        if path.startswith("/apply/"):
            tid = path[len("/apply/"):]
            if not SAFE_ID.match(tid):
                return self._send(400, json.dumps({"ok": False, "message": "非法主题 id"}))
            if not any(t["id"] == tid for t in theme_dirs()):
                return self._send(404, json.dumps({"ok": False, "message": "找不到该主题"}))
            with LOCK:
                if APPLY["running"]:
                    return self._send(409, json.dumps({"ok": False, "message": "正在切换中，请稍候"}))
                APPLY.update(running=True, id=tid, message="正在切换…", started=time.time())
            threading.Thread(target=run_apply, args=(tid,), daemon=True).start()
            return self._send(200, json.dumps({"ok": True}))
        if path == "/transparency":
            from urllib.parse import parse_qs, urlparse
            qs = parse_qs(urlparse(self.path).query)
            try:
                value = int(qs.get("value", ["50"])[0])
            except ValueError:
                value = -1
            if not 0 <= value <= 100:
                return self._send(400, json.dumps({"ok": False, "message": "数值需在 0-100"}))
            tid = active_id()
            if not tid:
                return self._send(409, json.dumps({"ok": False, "message": "当前没有活动主题"}))
            data = read_json(PREFS, {"schemaVersion": 1, "themes": {}})
            if not isinstance(data, dict) or data.get("schemaVersion") != 1:
                data = {"schemaVersion": 1, "themes": {}}
            data.setdefault("themes", {})
            data["themes"].setdefault(tid, {})
            data["themes"][tid]["transparency"] = value
            write_json(PREFS, data)
            for label in ("com.openai.codex-dream-skin-studio.injector",
                          "com.dreamskin.keepalive"):
                domain = "gui/%d/%s" % (os.getuid(), label)
                probe = subprocess.run(["launchctl", "print", domain],
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                if probe.returncode == 0:
                    subprocess.Popen(["launchctl", "kickstart", "-k", domain],
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    break
            return self._send(200, json.dumps({"ok": True, "transparency": value}))
        return self._send(404, json.dumps({"ok": False, "message": "未知请求"}))


if __name__ == "__main__":
    os.makedirs(THUMBS, exist_ok=True)
    srv = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print("picker on http://127.0.0.1:%d" % PORT, flush=True)
    srv.serve_forever()
