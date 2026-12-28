#!/usr/bin/env python3
"""Record the test iPhone's screen through WebDriverAgent's picture stream, and look at what was recorded.

  record.py stream DIR SECS    save each new picture as DIR/<ms since the epoch>.jpg, for SECS or until it is killed
  record.py main SHOT          print the middle of the green Dictate button in a screenshot, in its pixels
  record.py sheet DIR FROM TO EVERY OUT [TOP BOTTOM]
                               the pictures from FROM to TO (ms), at least EVERY ms apart, one below the other, cut to
                               the rows TOP..BOTTOM (parts of the height, 0 to 1), each with its time after FROM
"""
import json
import pathlib
import socket
import sys
import time
import urllib.request

from PIL import Image, ImageDraw


def stream(folder, secs):
    base = "http://127.0.0.1:8100"
    sid = json.load(urllib.request.urlopen(base + "/status", timeout=30))["sessionId"]
    settings = {"settings": {"mjpegServerFramerate": 60, "mjpegScalingFactor": 60, "mjpegServerScreenshotQuality": 60}}
    urllib.request.urlopen(urllib.request.Request(
        f"{base}/session/{sid}/appium/settings", json.dumps(settings).encode(), {"Content-Type": "application/json"}))
    out = pathlib.Path(folder)
    out.mkdir(parents=True, exist_ok=True)
    s = socket.create_connection(("127.0.0.1", 9100), timeout=20)
    s.sendall(b"GET / HTTP/1.0\r\n\r\n")
    data, last, end = b"", b"", time.time() + float(secs)
    while time.time() < end:
        got = s.recv(1 << 16)
        if not got:
            break
        data += got
        while (a := data.find(b"\xff\xd8")) >= 0 and (b := data.find(b"\xff\xd9", a)) >= 0:
            picture, data = data[a:b + 2], data[b + 2:]
            if picture != last:
                (out / f"{time.time() * 1000:.0f}.jpg").write_bytes(picture)
            last = picture


def main_button(shot):
    im = Image.open(shot).convert("RGB")
    w, h = im.size
    green = [(x, y) for y in range(h // 2, h, 4) for x in range(w // 2, w, 4)
             # A screenshot has the screen's colours, so not quite KeyboardColor.accent.
             if (p := im.getpixel((x, y))) and 170 < p[1] < 215 and p[1] - p[0] > 60 and p[1] - p[2] > 15]
    if len(green) < 100:
        sys.exit("no green button in " + shot)
    xs, ys = zip(*green)
    print((min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2)


def sheet(folder, start, end, every, out, top="0", bottom="1"):
    start, end, every = int(start), int(end), int(every)
    rows, last = [], -every
    for p in sorted(pathlib.Path(folder).glob("*.jpg")):
        t = int(p.stem) - start
        if t < 0 or int(p.stem) > end or t - last < every:
            continue
        last = t
        im = Image.open(p).convert("RGB")
        im = im.crop((0, round(im.height * float(top)), im.width, round(im.height * float(bottom))))
        framed = Image.new("RGB", (im.width + 90, im.height + 4), "white")
        framed.paste(im, (90, 0))
        ImageDraw.Draw(framed).text((6, im.height // 2), f"{t} ms", fill="black", font_size=18)
        rows.append(framed)
    if not rows:
        sys.exit("no pictures in that time")
    whole = Image.new("RGB", (rows[0].width, sum(r.height for r in rows)), "white")
    y = 0
    for r in rows:
        whole.paste(r, (0, y))
        y += r.height
    whole.save(out)
    print(out, len(rows), "pictures")


{"stream": stream, "main": main_button, "sheet": sheet}[sys.argv[1]](*sys.argv[2:])
