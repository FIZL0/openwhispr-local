#!/usr/bin/env python3
"""For phone-checks.sh, on this machine only: a page with an email, a URL, a name and a plain field, which sends back
what is in them, and a cleanup server that needs a key and passes requests to Ollama.
  server.py PORT KEY LOG      LOG gets one JSON line for each change of a field, and one for each cleanup request
"""
import http.server
import json
import sys
import urllib.request

PORT, KEY, LOG = int(sys.argv[1]), sys.argv[2], sys.argv[3]
FIELDS = [("Email field", 'type="email"'), ("URL field", 'type="url"'),
          ("Name field", 'type="text" autocomplete="name" autocapitalize="words"'), ("Plain field", 'type="text"')]
PAGE = """<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Fields</title>
<style>input{display:block;width:90%%;font-size:20px;margin:10px 0;padding:8px}</style>%s
<script>document.querySelectorAll('input').forEach(i => i.addEventListener('input', () =>
  fetch('value', {method: 'POST', body: JSON.stringify({field: i.ariaLabel, value: i.value})})))</script>""" % "".join(
    f'<input {kind} aria-label="{name}" placeholder="{name}">' for name, kind in FIELDS)


def log(**line):
    with open(LOG, "a") as f:
        f.write(json.dumps(line) + "\n")


class Handler(http.server.BaseHTTPRequestHandler):
    def answer(self, code, body, kind="application/json"):
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        self.answer(200, PAGE.encode(), "text/html")

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if self.path == "/value":
            log(**json.loads(body))
            return self.answer(200, b"{}")
        if self.headers.get("Authorization") != f"Bearer {KEY}":
            log(cleanup="refused")
            return self.answer(401, b'{"error":{"message":"wrong key"}}')
        req = urllib.request.Request("http://127.0.0.1:11434" + self.path, body, {"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=280) as r:
            reply = r.read()
            log(cleanup=self.path, model=json.loads(body).get("model"), sent=len(body), got=len(reply))
            self.answer(r.status, reply, r.headers.get("Content-Type", "application/json"))

    def log_message(self, *args):
        pass


http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
