#!/usr/bin/env python3
"""browser-view-access の試作サーバ。

127.0.0.1 だけで待ち受け、決まった HTML を返す。
使い方: python3 -I server.py [port]   （既定 18787）
"""
import http.server
import sys

HOST = "127.0.0.1"
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 18787

HTML = b"""<!doctype html>
<html lang="ja"><head><meta charset="utf-8"><title>browser-view-access</title></head>
<body><h1>browser-view-access prototype</h1><p>marker: BVA-PROTOTYPE-OK</p></body></html>
"""


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(HTML)))
        self.end_headers()
        self.wfile.write(HTML)

    def log_message(self, fmt, *args):
        sys.stderr.write("[server] " + (fmt % args) + "\n")


if __name__ == "__main__":
    httpd = http.server.HTTPServer((HOST, PORT), Handler)
    sys.stderr.write(f"[server] listening on {HOST}:{PORT}\n")
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
