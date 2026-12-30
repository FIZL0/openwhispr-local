"""R5b: a model of a day of dictating, and how many takes would open the app for a given keep-alive time."""


def t(clock):
    h, m = clock.split(":")
    return int(h) * 60 + int(m)


# Invented days: clusters of replies with gaps between, as messaging and notes go. Not anyone's data.
DAYS = {
    "light (10 takes)": "08:10 08:12 09:45 12:05 12:06 12:40 15:30 18:20 18:23 21:50",
    "normal (30 takes)": "07:40 07:41 07:43 08:15 09:02 09:03 09:30 10:10 10:11 10:14 11:05 11:50 12:20 12:21 12:23 "
    "12:50 13:30 14:05 14:06 15:00 15:45 15:47 16:30 17:40 17:41 18:30 19:55 19:57 21:10 22:30",
    "heavy (60 takes)": " ".join(
        f"{m // 60:02d}:{m % 60:02d}" for start in range(t("07:30"), t("22:30"), 45) for m in (start, start + 1, start + 3)),
}
WINDOWS = [5, 15, 30, 60, 120, 24 * 60]

for name, day in DAYS.items():
    takes = [t(c) for c in day.split()]
    opens = [1 + sum(1 for a, b in zip(takes, takes[1:]) if b - a > w) for w in WINDOWS]
    print(name, len(takes), dict(zip(WINDOWS, opens)))
