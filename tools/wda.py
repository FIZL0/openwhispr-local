#!/usr/bin/env python3
"""Find and touch things on the test iPhone by name, through WebDriverAgent (tools/device-test.sh uses it; the phone's
lock is held and `ui-15.sh ME up` has run by then). QUERY is a WebDriverAgent predicate, such as "name == 'General'".

  wda.py tap QUERY [SECS]    wait up to SECS (10) for the element, then tap its middle
  wda.py hold QUERY [SECS]   the same with a long press
  wda.py swipe QUERY         swipe it to the left, as to see a row's Delete button
  wda.py path X,Y X,Y …      slide one finger through these points (in points), as swipe typing does
  wda.py held SPEED X,Y X,Y …  hold one finger still at the first point for 0.6 s, then slide it through the others at
                             SPEED points a second, as to move the cursor from the space bar
  wda.py set QUERY VALUE     give a picker wheel or a field this value
  wda.py key NAME            tap a key of the OpenWhispr Local keyboard (`tap` misses there: see key_middle)
  wda.py seen TEXT [SECS]    wait for TEXT anywhere on screen, our keyboard too (`wait` can miss what is in there)
  wda.py on QUERY            turn a switch on, unless it is
  wda.py off QUERY           turn a switch off, unless it is
  wda.py wait QUERY [SECS]   wait for it; exit 1 when it never shows
  wda.py text QUERY [SECS]   print its value, or its label when it has none
  wda.py keyat NAME          print the middle of a key of our keyboard, in points
  wda.py where QUERY         print the middle of an element, in points
  wda.py launch BUNDLE ARG…  start the app afresh with these launch arguments
  wda.py stop BUNDLE         close the app
  wda.py look light|dark|?   set the iPhone's appearance, or print which it has
  wda.py dismiss             close every question of iOS on the screen (Don't Allow, Cancel) and print what each said

WebDriverAgent drops a connection now and then: what only looks is asked once more, a touch is not.
"""
import http.client
import json
import sys
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET

BASE = "http://127.0.0.1:8100"


def call(method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(BASE + path, data, {"Content-Type": "application/json"}, method=method)
    tries = 2 if method == "GET" or path.endswith("/element") else 1
    while True:
        tries -= 1
        try:
            with urllib.request.urlopen(req, timeout=90) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            value = json.load(e).get("value") or {}
            raise LookupError(f"{value.get('error')}: {value.get('message', '')[:300]}") from None
        except (OSError, http.client.HTTPException):  # no connection, or one cut off before the answer
            if not tries:
                raise
            time.sleep(3)


def session():
    sid = call("GET", "/status").get("sessionId")
    return "/session/" + (sid or call("POST", "/session", {"capabilities": {}})["sessionId"])


S = session()


def find(query, secs):
    end = time.time() + secs
    while True:
        try:
            return call("POST", S + "/element", {"using": "predicate string", "value": query})["value"]["ELEMENT"]
        except LookupError as e:
            if "no such element" not in str(e):
                raise
            if time.time() > end:
                sys.exit(f"not on the iPhone's screen: {query}")
        time.sleep(0.5)


def rect(el):
    """Where the element is, once it has stopped moving (a page still sliding in would take the tap elsewhere)."""
    last = None
    for _ in range(20):
        r = call("GET", f"{S}/element/{el}/rect")["value"]
        if r == last:
            break
        last = r
        time.sleep(0.25)
    return r


def middle(el):
    r = rect(el)
    return r["x"] + r["width"] / 2, r["y"] + r["height"] / 2


def key_middle(source, name):
    """The screen position of a key of our keyboard, or None. WebDriverAgent gives positions inside a third-party
    keyboard from the keyboard's own corner, so add where its holder is: the nearest ancestor away from the top whose
    child, of the same size, claims to be at 0,0."""
    root = ET.fromstring(source.encode())
    parent = {child: p for p in root.iter() for child in p}
    box = lambda e: [int(e.get(k, 0)) for k in ("x", "y", "width", "height")]
    for el in root.iter():
        if name not in (el.get("name"), el.get("label")):
            continue
        x, y, w, h = box(el)
        child = el
        while child in parent:
            p = parent[child]
            if box(child)[:2] == [0, 0] and box(p)[1] > 0 and box(p)[2:] == box(child)[2:]:
                return x + w / 2 + box(p)[0], y + h / 2 + box(p)[1]
            child = p
    return None


def press(x, y, ms):
    call("POST", S + "/actions", {"actions": [{"type": "pointer", "id": "f", "parameters": {"pointerType": "touch"},
         "actions": [{"type": "pointerMove", "duration": 0, "x": round(x), "y": round(y)}, {"type": "pointerDown"},
                     {"type": "pause", "duration": ms}, {"type": "pointerUp"}]}]})


def swipe_left(el):
    r = rect(el)
    y, right = round(r["y"] + r["height"] / 2), round(r["x"] + r["width"] - 20)
    call("POST", S + "/actions", {"actions": [{"type": "pointer", "id": "f", "parameters": {"pointerType": "touch"},
         "actions": [{"type": "pointerMove", "duration": 0, "x": right, "y": y}, {"type": "pointerDown"},
                     {"type": "pointerMove", "duration": 250, "x": right - 140, "y": y}, {"type": "pointerUp"}]}]})


def slide(points, speed=900, hold=0, least=60):
    """One finger down at the first point, still for `hold` ms, through the others at `speed` points a second, and up."""
    steps = [{"type": "pointerMove", "duration": 0, "x": points[0][0], "y": points[0][1]}, {"type": "pointerDown"}]
    if hold:  # not a pause: WebDriverAgent leaves one out when a move follows it
        steps.append({"type": "pointerMove", "duration": hold, "x": points[0][0], "y": points[0][1]})
    for (x0, y0), (x, y) in zip(points, points[1:]):
        ms = round(max(least, ((x - x0) ** 2 + (y - y0) ** 2) ** 0.5 * 1000 / speed))
        steps.append({"type": "pointerMove", "duration": ms, "x": x, "y": y})
    call("POST", S + "/actions", {"actions": [{"type": "pointer", "id": "f", "parameters": {"pointerType": "touch"},
         "actions": steps + [{"type": "pointerUp"}]}]})


def dismiss():
    for _ in range(5):
        try:
            said = call("GET", S + "/alert/text")["value"]
        except LookupError as e:
            if "no such alert" not in str(e):
                raise
            return
        call("POST", S + "/alert/dismiss", {})
        print(" ".join(said.split()))
        time.sleep(1)  # the next one slides in
    sys.exit("questions keep coming on the iPhone's screen")


def main(cmd, what="", *rest):
    secs = float(rest[0]) if rest and cmd in ("tap", "hold", "wait", "text", "seen") else 10
    if cmd in ("tap", "hold"):
        press(*middle(find(what, secs)), 80 if cmd == "tap" else 1200)
    elif cmd == "seen":
        end = time.time() + secs
        while not any(what in (e.get("label") or "") for e in
                      ET.fromstring(call("GET", S + "/source")["value"].encode()).iter()):
            if time.time() > end:
                sys.exit(f"not on the iPhone's screen: {what}")
            time.sleep(0.5)
    elif cmd in ("key", "keyat"):
        end, last = time.time() + 20, None
        while True:
            at = key_middle(call("GET", S + "/source")["value"], what)
            if at and at == last:  # the keyboard has finished sliding in
                break
            if time.time() > end:
                sys.exit(f"no key {what} on the keyboard")
            last = at
            time.sleep(0.3)
        if cmd == "key":
            press(*at, 80)
        else:
            print(*at)
    elif cmd in ("on", "off"):
        el = find(what, 10)
        if call("GET", f"{S}/element/{el}/attribute/value")["value"] != ("1" if cmd == "on" else "0"):
            r = rect(el)
            press(r["x"] + r["width"] - 30, r["y"] + r["height"] / 2, 80)  # a tap mid-row does not flip a switch
    elif cmd == "swipe":
        swipe_left(find(what, 10))
    elif cmd == "path":
        slide([tuple(round(float(n)) for n in p.split(",")) for p in (what, *rest)])
    elif cmd == "held":
        slide([tuple(round(float(n)) for n in p.split(",")) for p in rest], float(what), 600, 10)
    elif cmd == "set":
        call("POST", f"{S}/element/{find(what, 10)}/value", {"value": list(rest[0])})
    elif cmd == "wait":
        find(what, secs)
    elif cmd == "text":
        el = find(what, secs)
        a = [call("GET", f"{S}/element/{el}/attribute/{n}")["value"] for n in ("value", "label")]
        print(a[0] or a[1] or "")
    elif cmd == "where":
        print(*middle(find(what, 10)))
    elif cmd == "launch":
        call("POST", S + "/wda/apps/terminate", {"bundleId": what})
        call("POST", S + "/wda/apps/launch", {"bundleId": what, "arguments": list(rest)})
    elif cmd == "look" and what == "?":
        print(call("GET", S + "/wda/device/info")["value"].get("userInterfaceStyle", "unknown"))
    elif cmd == "look":
        call("POST", "/wda/device/appearance", {"name": what})
    elif cmd == "dismiss":
        dismiss()
    elif cmd == "stop":
        call("POST", S + "/wda/apps/terminate", {"bundleId": what})
    else:
        sys.exit(__doc__)


if len(sys.argv) < 3 and sys.argv[1:] != ["dismiss"]:
    sys.exit(__doc__)
main(*sys.argv[1:])
