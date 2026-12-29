"""Which strokes on the home bar go back to the app before, on the test iPhone (393 x 852 points):
  strokes.py FRONT [NAME...]     FRONT: the bundle ID of the app to swipe away from
The phone's lock is held and `ui-15.sh ME up` has run. Each stroke starts in FRONT, opened from Notes, and the app that
is in front afterwards is printed. Points are (x, y, milliseconds to get there).
"""
import json
import sys
import time
import urllib.request

BASE = "http://127.0.0.1:8100"
NOTES = "com.apple.mobilenotes"
STROKES = {
    # up a little, then right, in one curve
    "curve": [(196, 846, 0), (204, 822, 60), (226, 802, 60), (264, 790, 70), (310, 786, 70), (356, 786, 70)],
    "curve-slow": [(196, 846, 0), (204, 822, 130), (226, 802, 130), (264, 790, 150), (310, 786, 150), (356, 786, 150)],
    "curve-low": [(196, 846, 0), (206, 834, 60), (230, 826, 60), (270, 822, 70), (312, 820, 70), (356, 820, 70)],
    "curve-high": [(196, 846, 0), (202, 800, 80), (222, 760, 80), (262, 738, 80), (310, 730, 80), (356, 730, 80)],
    # flat along the bar
    "flat": [(130, 845, 0), (340, 845, 300)],
    "flat-middle": [(196, 845, 0), (356, 845, 300)],
    # only up: goes to the Home Screen, so the stroke must turn right
    "up": [(196, 846, 0), (196, 700, 250)],
}


def call(method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(BASE + path, data, {"Content-Type": "application/json"}, method=method)
    with urllib.request.urlopen(req, timeout=90) as r:
        return json.load(r)


def front():
    return call("GET", "/wda/activeAppInfo")["value"]["bundleId"]


sid = call("GET", "/status").get("sessionId") or call("POST", "/session", {"capabilities": {}})["sessionId"]
S = "/session/" + sid


def activate(app):
    call("POST", S + "/wda/apps/activate", {"bundleId": app})
    time.sleep(2)


def stroke(points):
    steps = [{"type": "pointerMove", "duration": 0, "x": points[0][0], "y": points[0][1]}, {"type": "pointerDown"}]
    steps += [{"type": "pointerMove", "duration": ms, "x": x, "y": y} for x, y, ms in points[1:]]
    call("POST", S + "/actions", {"actions": [{"type": "pointer", "id": "f", "parameters": {"pointerType": "touch"},
                                               "actions": steps + [{"type": "pointerUp"}]}]})


def main():
    app, names = sys.argv[1], sys.argv[2:] or list(STROKES)
    for name in names:
        for _ in range(2):
            activate(NOTES)
            activate(app)
            before = front()
            stroke(STROKES[name])
            time.sleep(2)
            print(f"{name}: {before} -> {front()}", flush=True)


main()
