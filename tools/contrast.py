"""主题对比度自检（WCAG 2.1）

按真实计算样式读取前景色与最近的实色背景，算对比度，逐项对照 AA 门槛：
  普通文字 4.5 : 1     大字号（>=24px 或 >=18.66px 粗体）3 : 1
  非文字（边框/图形）3 : 1

用法：
  python tools/contrast.py --url http://127.0.0.1:8097/rt-official/ --scheme light
  python tools/contrast.py --url ... --scheme dark
  python tools/contrast.py --url .../contact.html --scheme light
说明：半透明背景会向上找到最近的不透明祖先，近似真实观感。
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile
import time
import shutil

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shot  # 复用浏览器启动与 CDP 连接

# [名称, 选择器, 门槛]
TARGETS = [
    ["品牌字样",          ".brand", 3.0],
    ["正文段落",          "body .card p", 4.5],
    ["正文段落(页脚)",     ".footer-note", 4.5],
    ["版权小字",          ".footer-bottom", 4.5],
    ["导航链接",          ".site-nav a", 4.5],
    ["卡片标题",          ".card h3", 4.5],
    ["章节标题",          ".section-head h2", 3.0],
    ["章节说明",          ".section-head p", 4.5],
    ["卡片角标",          ".card .tag", 4.5],
    ["主按钮文字",        ".btn.primary", 4.5],
    ["次要按钮文字",      ".btn.ghost", 4.5],
    ["首屏大标题",        ".hero h1", 3.0],
    ["首屏说明",          ".hero p.lead", 4.5],
    ["首屏小标签",        ".eyebrow", 4.5],
    ["表单标签",          ".field label", 4.5],
    ["表单输入文字",      ".field input", 4.5],
    ["提示条文字",        ".notice", 4.5],
    ["规格键名",          ".pdp-drawers dt", 4.5],
]

JS = r"""
(function(){
  function parse(c){
    var m = String(c).match(/rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)/);
    return m ? [+m[1],+m[2],+m[3], m[4]===undefined?1:+m[4]] : null;
  }
  function bgOf(el){
    var e = el;
    while(e && e.nodeType === 1){
      var c = parse(getComputedStyle(e).backgroundColor);
      if(c && c[3] >= 0.99) return c;
      e = e.parentElement;
    }
    return [255,255,255,1];
  }
  function lin(v){ v/=255; return v<=0.03928 ? v/12.92 : Math.pow((v+0.055)/1.055, 2.4); }
  function lum(c){ return 0.2126*lin(c[0])+0.7152*lin(c[1])+0.0722*lin(c[2]); }
  function ratio(f,b){
    var a=lum(f), d=lum(b);
    return (Math.max(a,d)+0.05)/(Math.min(a,d)+0.05);
  }
  var out=[];
  __TARGETS__.forEach(function(t){
    var el=document.querySelector(t[1]);
    if(!el) return;
    var cs=getComputedStyle(el), f=parse(cs.color), b=bgOf(el);
    if(!f) return;
    out.push({name:t[0], sel:t[1], min:t[2], fg:cs.color,
              bg:"rgb("+b[0]+","+b[1]+","+b[2]+")",
              ratio:Math.round(ratio(f,b)*100)/100});
  });
  return JSON.stringify({scheme:
    (matchMedia('(prefers-color-scheme: light)').matches?'light':'dark'),
    rows:out});
})()
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--scheme", choices=["light", "dark"], default=None)
    ap.add_argument("--width", type=int, default=1440)
    ap.add_argument("--height", type=int, default=1200)
    a = ap.parse_args()

    port = 9334
    browser = shot.find_browser()
    profile = tempfile.mkdtemp(prefix="rt-contrast-")
    proc = subprocess.Popen(
        [browser, "--headless=new", "--remote-debugging-port=%d" % port,
         "--user-data-dir=%s" % profile, "--no-first-run", "--no-default-browser-check",
         "--disable-extensions", "--hide-scrollbars",
         "--window-size=%d,%d" % (a.width, a.height), "about:blank"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    try:
        if not shot.wait_port(port):
            raise SystemExit("浏览器调试端口未就绪")
        target = shot.http_json(port, "/json/new?about:blank", method="PUT")
        cdp = shot.CDP(target["webSocketDebuggerUrl"])
        try:
            cdp.send("Page.enable")
            cdp.send("Emulation.setDeviceMetricsOverride",
                     {"width": a.width, "height": a.height, "deviceScaleFactor": 1, "mobile": False})
            if a.scheme:
                cdp.send("Emulation.setEmulatedMedia",
                         {"features": [{"name": "prefers-color-scheme", "value": a.scheme}]})
            cdp.send("Page.navigate", {"url": a.url})
            time.sleep(1.8)
            js = JS.replace("__TARGETS__", json.dumps(TARGETS))
            res = cdp.send("Runtime.evaluate",
                           {"expression": js, "returnByValue": True, "awaitPromise": True})
        finally:
            cdp.close()
        data = json.loads(res["result"]["value"])

        print("\n  主题: %s    页面: %s" % (data["scheme"], a.url))
        print("  %-16s %-9s %-9s %6s  %s" % ("组合", "前景", "背景", "对比度", "判定"))
        print("  " + "-" * 64)
        bad = 0
        for r in data["rows"]:
            ok = r["ratio"] >= r["min"]
            if not ok:
                bad += 1
            print("  %-16s %-9s %-9s %6.2f  %s (需%.1f)" % (
                r["name"], r["fg"].replace("rgb(", "").replace(")", ""),
                r["bg"].replace("rgb(", "").replace(")", ""), r["ratio"],
                "OK  " if ok else "FAIL", r["min"]))
        print("\n  %d 项检查，%d 项未达标\n" % (len(data["rows"]), bad))
    finally:
        try:
            proc.terminate()
            proc.wait(timeout=8)
        except Exception:
            pass
        shutil.rmtree(profile, ignore_errors=True)


if __name__ == "__main__":
    main()
