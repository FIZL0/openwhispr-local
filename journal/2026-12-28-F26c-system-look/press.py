#!/usr/bin/env python3
"""A picture of the test iPhone while a finger is on a key, from WebDriverAgent's picture stream (port 9100 forwarded).

  press.py X Y OUT [MS]    hold X Y (in points) for MS (600) and save the picture in which the key looks least as before
"""
import json
import socket
import sys
import threading
import time
import urllib.request

BASE = "http://127.0.0.1:8100"


def post(path, body):
    req = urllib.request.Request(BASE + path, json.dumps(body).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(req, timeout=60))


x, y, out = float(sys.argv[1]), float(sys.argv[2]), sys.argv[3]
ms = int(sys.argv[4]) if len(sys.argv) > 4 else 600
sid = "/session/" + json.load(urllib.request.urlopen(BASE + "/status", timeout=30))["sessionId"]
post(sid + "/appium/settings", {"settings": {
    "mjpegServerFramerate": 30, "mjpegScalingFactor": 100, "mjpegServerScreenshotQuality": 95}})
s = socket.create_connection(("127.0.0.1", 9100), timeout=20)
s.sendall(b"GET / HTTP/1.0\r\n\r\n")
frames, stop = [], threading.Event()


def read():
    data = b""
    while not stop.is_set():
        data += s.recv(1 << 16)
        while (a := data.find(b"\xff\xd8")) >= 0 and (b := data.find(b"\xff\xd9", a)) >= 0:
            frames.append((time.time(), data[a:b + 2]))
            data = data[b + 2:]


t = threading.Thread(target=read, daemon=True)
t.start()
time.sleep(1)
post(sid + "/actions", {"actions": [{"type": "pointer", "id": "f", "parameters": {"pointerType": "touch"}, "actions": [
    {"type": "pointerMove", "duration": 0, "x": round(x), "y": round(y)}, {"type": "pointerDown"},
    {"type": "pause", "duration": ms}, {"type": "pointerUp"}]}]})
time.sleep(1.2)
stop.set()
from PIL import Image, ImageChops, ImageStat  # noqa: E402
import io  # noqa: E402
pictures = [Image.open(io.BytesIO(f)).convert("RGB") for _, f in frames]
k = pictures[0].width / 393  # points to pixels on the test iPhone
box = tuple(round(v * k) for v in (x - 14, y - 18, x + 14, y + 18))
base = pictures[0].crop(box)
best = max(pictures, key=lambda p: sum(ImageStat.Stat(ImageChops.difference(base, p.crop(box))).sum))
best.save(out)
print(len(pictures), "pictures")
