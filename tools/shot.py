"""RedThunder 站点截图工具（CDP，无需 Playwright）

用法：
  python tools/shot.py --url http://127.0.0.1:8097/keyboards.html --out shots/k84-card.png
  python tools/shot.py --url ... --out ... --width 390 --height 844 --full

依赖：websocket-client（pip install websocket-client）
"""
import argparse
import base64
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request

EDGE_CANDIDATES = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
]


def find_browser():
    for p in EDGE_CANDIDATES:
        if os.path.exists(p):
            return p
    raise SystemExit("找不到 Edge/Chrome 可执行文件")


def http_json(port, path, method="GET"):
    req = urllib.request.Request("http://127.0.0.1:%d%s" % (port, path), method=method)
    with urllib.request.urlopen(req, timeout=15) as r:
        return json.loads(r.read().decode("utf-8"))


def wait_port(port, timeout=20):
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            http_json(port, "/json/version")
            return True
        except Exception:
            time.sleep(0.3)
    return False


class CDP:
    def __init__(self, ws_url):
        import websocket  # 延迟导入，便于报错提示
        self.ws = websocket.create_connection(ws_url, timeout=30)
        self.mid = 0

    def send(self, method, params=None):
        self.mid += 1
        mid = self.mid
        self.ws.send(json.dumps({"id": mid, "method": method, "params": params or {}}))
        while True:
            msg = json.loads(self.ws.recv())
            if msg.get("id") == mid:
                if "error" in msg:
                    raise RuntimeError("%s -> %s" % (method, msg["error"]))
                return msg.get("result", {})

    def close(self):
        try:
            self.ws.close()
        except Exception:
            pass


def capture(url, out, width=1440, height=900, full=False, wait=1.6, scale=1, js='', scheme=None):
    port = 9333
    browser = find_browser()
    profile = tempfile.mkdtemp(prefix="rt-shot-")
    proc = subprocess.Popen(
        [browser, "--headless=new", "--remote-debugging-port=%d" % port,
         "--user-data-dir=%s" % profile, "--no-first-run", "--no-default-browser-check",
         "--disable-extensions", "--hide-scrollbars", "--force-device-scale-factor=%s" % scale,
         "--window-size=%d,%d" % (width, height), "about:blank"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    try:
        if not wait_port(port):
            raise SystemExit("浏览器调试端口未就绪")
        target = http_json(port, "/json/new?about:blank", method="PUT")
        cdp = CDP(target["webSocketDebuggerUrl"])
        try:
            cdp.send("Page.enable")
            cdp.send("Emulation.setDeviceMetricsOverride", {
                "width": width, "height": height, "deviceScaleFactor": scale, "mobile": width < 600,
            })
            if scheme:
                # 真实模拟系统主题偏好，走的就是 prefers-color-scheme 这条路
                cdp.send("Emulation.setEmulatedMedia",
                         {"features": [{"name": "prefers-color-scheme", "value": scheme}]})
            cdp.send("Page.navigate", {"url": url})
            time.sleep(wait)  # 等字体与懒加载图
            if js:
                cdp.send("Runtime.evaluate", {"expression": js, "returnByValue": True, "awaitPromise": True})
                time.sleep(0.7)
            if full:
                m = cdp.send("Page.getLayoutMetrics")
                cs = m.get("contentSize") or m.get("cssContentSize")
                clip = {"x": 0, "y": 0, "width": width,
                        "height": min(cs["height"], 12000), "scale": 1}
                res = cdp.send("Page.captureScreenshot",
                               {"format": "png", "captureBeyondViewport": True, "clip": clip})
            else:
                res = cdp.send("Page.captureScreenshot", {"format": "png"})
            info = cdp.send("Runtime.evaluate", {
                "expression": "JSON.stringify({title:document.title,url:location.href,"
                              "swatches:document.querySelectorAll('.swatch').length,"
                              "checked:(document.querySelector('.swatch[aria-checked=\"true\"]')||{}).title||'',"
                              "name:(document.querySelector('.swatch-name')||{}).textContent||''})",
                "returnByValue": True,
            })
        finally:
            cdp.close()
        os.makedirs(os.path.dirname(os.path.abspath(out)) or ".", exist_ok=True)
        with open(out, "wb") as f:
            f.write(base64.b64decode(res["data"]))
        meta = json.loads(info["result"]["value"])
        print("  saved %-34s %6.1f KB" % (out, os.path.getsize(out) / 1024))
        print("        标题: %s" % meta["title"])
        print("        地址: %s" % meta["url"])
        print("        色卡: %d 个, 选中=%s, 当前色名=%s" % (
            meta["swatches"], meta["checked"], meta["name"].strip()))
    finally:
        try:
            proc.terminate()
            proc.wait(timeout=8)
        except Exception:
            pass
        shutil.rmtree(profile, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--width", type=int, default=1440)
    ap.add_argument("--height", type=int, default=900)
    ap.add_argument("--full", action="store_true")
    ap.add_argument("--wait", type=float, default=1.6)
    ap.add_argument("--scale", type=int, default=1)
    ap.add_argument("--eval", dest="js", default="")
    ap.add_argument("--scheme", choices=["light", "dark"], default=None,
                    help="模拟系统主题偏好（prefers-color-scheme）")
    a = ap.parse_args()
    capture(a.url, a.out, a.width, a.height, a.full, a.wait, a.scale, a.js, a.scheme)


if __name__ == "__main__":
    main()

