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


def drawn(ms, steps=12, y0=846, bend=(208, 806), to=(346, 804)):
    """The stroke of SwipeBackPicture.swift: its from, bend and to, at an even pace in `ms`."""
    x0, (x1, y1), (x2, y2) = 196, bend, to
    at = lambda t: (round((1 - t) ** 2 * x0 + 2 * t * (1 - t) * x1 + t * t * x2),
                    round((1 - t) ** 2 * y0 + 2 * t * (1 - t) * y1 + t * t * y2))
    return [(*at(i / steps), 0 if i == 0 else ms // steps) for i in range(steps + 1)]


def even(x0, y0, x1, y1, ms, steps=6):
    return [(round(x0 + (x1 - x0) * i / steps), round(y0 + (y1 - y0) * i / steps), 0 if i == 0 else ms // steps)
            for i in range(steps + 1)]


HIGH = {"bend": (206, 788), "to": (346, 786)}
STROKES = {
    # the first one that was drawn, which rises 60 points: begun at other heights, or in fewer steps
    "high-843": drawn(350, y0=843, **HIGH),
    "high-843-5": drawn(350, steps=5, y0=843, **HIGH),
    "high-846": drawn(350, **HIGH),
    "high-846-5": drawn(350, steps=5, **HIGH),
    "high-849": drawn(350, y0=849, **HIGH),
    "high-846-slow": drawn(900, **HIGH),
    # as "flat" and "up", but in several steps, as the curves are
    "flat-846-steps": even(130, 846, 340, 846, 360),
    "flat-849-steps": even(130, 849, 340, 849, 360),
    "up-846-steps": even(196, 846, 196, 700, 250),
    "drawn": drawn(350),
    "drawn-slow": drawn(900),  # as fast as in the picture
    # up a little, then right, in one curve
    "curve": [(196, 846, 0), (204, 822, 60), (226, 802, 60), (264, 790, 70), (310, 786, 70), (356, 786, 70)],
    "curve-slow": [(196, 846, 0), (204, 822, 130), (226, 802, 130), (264, 790, 150), (310, 786, 150), (356, 786, 150)],
    "curve-low": [(196, 846, 0), (206, 834, 60), (230, 826, 60), (270, 822, 70), (312, 820, 70), (356, 820, 70)],
    "curve-high": [(196, 846, 0), (202, 800, 80), (222, 760, 80), (262, 738, 80), (310, 730, 80), (356, 730, 80)],
    # in one step, which iOS does not take for a swipe from the edge: these say nothing about the gesture
    "flat": [(130, 845, 0), (340, 845, 300)],
    "flat-middle": [(196, 845, 0), (356, 845, 300)],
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
