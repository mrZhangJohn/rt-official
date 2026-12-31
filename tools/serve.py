#!/usr/bin/env python3
"""
本地预览服务器：复现 GitHub Pages 的静态服务语义，用于在推上去之前验证
「子路径部署 + 404 语言兜底 + 旧站路径跳转」是否真的成立。

GitHub Pages 的真实行为（本脚本按此实现）：
  1. 请求 /foo/  -> 若存在 foo/index.html 则返回它
  2. 请求 /foo   -> 若存在 foo.html 则返回它；再试 foo/index.html
  3. 任何未命中    -> 返回根目录的 404.html，且 HTTP 状态码为 404
  4. 项目站整体位于 /<repo>/ 子路径下

用法：
  python tools/serve.py --dir dist-sub --base /rt-official/ --port 8097
  python tools/serve.py --dir dist --port 8097            # 根部署
"""

import argparse
import http.server
import os
import posixpath
import socketserver
import urllib.parse

ARGS = None


class Handler(http.server.SimpleHTTPRequestHandler):
    def translate_path(self, path):
        # 去掉查询串与百分号编码
        path = urllib.parse.urlparse(path).path
        path = urllib.parse.unquote(path)

        # 子路径部署：去掉前缀，前缀本身映射到站点根
        if ARGS.base != "/":
            prefix = ARGS.base.rstrip("/")
            if path == prefix or path.startswith(prefix + "/"):
                path = path[len(prefix):] or "/"
            else:
                # 前缀之外一律视为不存在（GitHub Pages 同此行为）
                return os.path.join(ARGS.dir, "__outside_base__")

        path = posixpath.normpath(path)
        parts = [p for p in path.split("/") if p and p not in (".", "..")]
        return os.path.join(ARGS.dir, *parts)

    def _resolve(self, fs_path):
        """返回 (实际文件, 是否命中)，按 GitHub Pages 的索引规则。"""
        if os.path.isdir(fs_path):
            for cand in ("index.html", "index.htm"):
                p = os.path.join(fs_path, cand)
                if os.path.isfile(p):
                    return p, True
            return None, False
        if os.path.isfile(fs_path):
            return fs_path, True
        # /foo -> foo.html
        if not fs_path.endswith(".html"):
            p = fs_path + ".html"
            if os.path.isfile(p):
                return p, True
        return None, False

    def send_head(self):
        target = self.translate_path(self.path)
        real, ok = self._resolve(target)

        if ok:
            ctype = self.guess_type(real)
            with open(real, "rb") as f:
                data = f.read()
            self.send_response(200)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "max-age=600")  # 与 GitHub Pages 一致
            self.end_headers()
            return data

        # 未命中：回根 404.html，状态码 404
        notfound = os.path.join(ARGS.dir, "404.html")
        if os.path.isfile(notfound):
            with open(notfound, "rb") as f:
                data = f.read()
            self.send_response(404)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            return data

        self.send_error(404, "Not Found")
        return None

    def do_GET(self):
        data = self.send_head()
        if data is not None:
            self.wfile.write(data)

    do_HEAD = do_GET

    def log_message(self, fmt, *args):
        print("  %s" % (fmt % args))


def main():
    global ARGS
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default="dist")
    ap.add_argument("--base", default="/")
    ap.add_argument("--port", type=int, default=8097)
    ARGS = ap.parse_args()
    ARGS.dir = os.path.abspath(ARGS.dir)

    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer(("127.0.0.1", ARGS.port), Handler) as httpd:
        print(f"serving {ARGS.dir} at http://127.0.0.1:{ARGS.port}{ARGS.base}")
        httpd.serve_forever()


if __name__ == "__main__":
    main()
