#!/usr/bin/env python3
"""The report scripts/stats.sh prints, from the rows it fetched.

    python3 scripts/stats-report.py <dir with downloads.json, checks.json, usage.json> <days> [today]

Rows are Analytics Engine SQL API answers ({"data": [...]}, numbers maybe as
strings). Days are UTC+8 dates; [today] defaults to today there.
"""

import datetime
import json
import os
import sys
import unicodedata
from collections import Counter, defaultdict

FEATURES = [("turns", "Conversation turns"), ("voice", "Voice input"), ("phone", "Mobile control"), ("share", "Share"), ("gen", "Generation"), ("plugins", "Plugins")]
# v3 (1.0.17 on); 0 in older reports. stats.sh names the call count "calls".
FEATURES_V3 = [("tavern", "Tavern"), ("room", "Companion Cabin"), ("calls", "Calls")]
TOKENS = [("tok_in", "Input"), ("tok_out", "Output")]
MERGED = [f for f, _ in FEATURES + FEATURES_V3 + TOKENS] + ["v"]
ROUTES = [("cn", "Domestic"), ("global", "Overseas"), ("github", "GitHub")]


def load(folder, name):
    try:
        with open(os.path.join(folder, f"{name}.json"), encoding="utf-8") as f:
            return json.load(f).get("data") or []
    except FileNotFoundError:
        return []


def num(value):
    try:
        return float(value)
    except (TypeError, ValueError):
        return 0.0


def shift(day, n):
    return (datetime.date.fromisoformat(day) + datetime.timedelta(days=n)).isoformat()


def width(text):
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in text)


def table(headers, rows):
    """Left-aligned first column, the rest right-aligned; CJK counts double."""
    cells = [[str(c) for c in r] for r in [headers, *rows]]
    widths = [max(width(r[i]) for r in cells) for i in range(len(headers))]
    out = []
    for r in cells:
        parts = []
        for i, c in enumerate(r):
            gap = " " * (widths[i] - width(c))
            parts.append(c + gap if i == 0 or i == len(r) - 1 and not c.replace(",", "").isdigit() else gap + c)
        out.append("  ".join(parts).rstrip())
    return "\n".join(out)


# Fewest installs a model or system must share to be named in the report.
MIN_GROUP = 20


def spread(counter, top=6, unknown="Not reported"):
    total = sum(counter.values())
    if not total:
        return "—"
    items = counter.most_common()
    shown = items[:top]
    rest = sum(n for _, n in items[top:])
    parts = [f"{k or unknown} {round(100 * n / total)}%" for k, n in shown]
    if rest:
        parts.append(f"其他 {round(100 * rest / total)}%")
    return " · ".join(parts)


def fmt(n):
    return f"{int(round(n)):,}"


def main():
    folder, days = sys.argv[1], int(sys.argv[2])
    today = (sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else
             (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=8)).date().isoformat())
    window = [shift(today, -i) for i in range(days - 1, -1, -1)]
    inside = set(window)
    print(f"DSH Go 统计 · {window[0]} – {window[-1]}（UTC+8）")

    # ── Downloads ──
    clicks = defaultdict(float)
    by_route = defaultdict(float)
    by_version = defaultdict(Counter)
    people = defaultdict(set)
    countries = Counter()
    for r in load(folder, "downloads"):
        day = r.get("day")
        if day not in inside:
            continue
        n = num(r.get("n"))
        clicks[day] += n
        by_route[(day, r.get("route"))] += n
        by_version[day][r.get("version") or "?"] += n
        countries[r.get("country") or "XX"] += n
        if r.get("device"):
            people[day].add(r["device"])
    print("Downloads (number of download button clicks; people = unique device codes for the day)")
    rows = []
    for day in window:
        if not clicks[day]:
            continue
        versions = " ".join(f"{v}×{fmt(n)}" for v, n in by_version[day].most_common(3))
        rows.append([day, fmt(clicks[day]), fmt(len(people[day])), *[fmt(by_route[(day, k)]) for k, _ in ROUTES], versions])
    if rows:
        rows.append(["Total", fmt(sum(clicks.values())), "", *[fmt(sum(v for (d, k2), v in by_route.items() if k2 == k)) for k, _ in ROUTES], ""])
        print(table(["Date", "Count", "People", *[label for _, label in ROUTES], "Version"], rows))
        print(f"国家/地区：{spread(countries, top=8, unknown='XX')}")
    else:
        print("(No data)")

    # ── Update checks: near-daily-active ──
    devices = defaultdict(set)
    checks = defaultdict(float)
    app_of = defaultdict(dict)
    for r in load(folder, "checks"):
        day = r.get("day")
        if day not in inside:
            continue
        checks[day] += num(r.get("n"))
        if r.get("device"):
            devices[day].add(r["device"])
            app_of[day][r["device"]] = r.get("app") or ""
    print("Approximate DAU (App checks for updates; only builds with a channel token; same IP and UA count as one device; underestimated under NAT)")
    rows = []
    for day in window:
        if not checks[day]:
            continue
        rows.append([day, fmt(len(devices[day])), fmt(checks[day]), spread(Counter(app_of[day].values()), top=3)])
    print(table(["Date", "Devices", "Check count", "Version (by device)"], rows) if rows else "(No data)")

    # ── The app's own reports ──
    reports = {}
    for r in load(folder, "usage"):
        day, device = r.get("day"), r.get("device")
        if not day or not device:
            continue
        key = (day, device)
        have = reports.get(key)
        if have is None or num(r.get("build")) > num(have.get("build")):
            merged = dict(r)
            if have:
                for f in MERGED:
                    merged[f] = max(num(have.get(f)), num(r.get(f)))
            reports[key] = merged
        else:
            for f in MERGED:
                have[f] = max(num(have.get(f)), num(r.get(f)))
    seen = defaultdict(set)
    for day, device in reports:
        seen[device].add(day)
    print("App stats (since 0.9.9; users can disable; same installation counts only once per day)")
    rows = []
    for day in window:
        today_reports = [v for (d, _), v in reports.items() if d == day]
        if not today_reports:
            continue
        rows.append([day, fmt(len(today_reports)), *[fmt(sum(num(v.get(f)) for v in today_reports)) for f, _ in FEATURES]])
    print(table(["Date", "DAU", *[label for _, label in FEATURES]], rows) if rows else "(No data)")

    # v3: who used the tavern, the room and calls, and the tokens model
    # replies reported. Only v3 reports say; older ones are left out.
    v3_days = []
    for day in window:
        v3 = [v for (d, _), v in reports.items() if d == day and num(v.get("v")) >= 3]
        if v3:
            v3_days.append((day, v3))
    if v3_days:
        print("Tavern, Companion Cabin, Calls (since 1.0.17; devices = number of installations used that day, times = total; only v3 reports count)")
        rows = []
        for day, v3 in v3_days:
            cells = []
            for f, _ in FEATURES_V3:
                cells += [fmt(sum(1 for v in v3 if num(v.get(f)) > 0)), fmt(sum(num(v.get(f)) for v in v3))]
            rows.append([day, fmt(len(v3)), *cells])
        heads = [h for _, label in FEATURES_V3 for h in (f"{label}·台", f"{label}·次")]
        print(table(["Date", "v3 DAU", *heads], rows))
        print("Tokens (only counted when usage is reported in the model reply; no estimation; per user = total ÷ installations with token records)")
        rows = []
        for day, v3 in v3_days:
            spent = [v for v in v3 if num(v.get("tok_in")) + num(v.get("tok_out")) > 0]
            totals = [sum(num(v.get(f)) for v in spent) for f, _ in TOKENS]
            per = [fmt(t / len(spent)) if spent else "—" for t in totals]
            rows.append([day, fmt(len(spent)), *[fmt(t) for t in totals], *per])
        print(table(["Date", "Installations with records", *[f"{label}合计" for _, label in TOKENS], *[f"人均{label}" for _, label in TOKENS]], rows))

    if reports:
        print("7-day retention (share of installations that first appeared on day D and still report on day D+7; an installation not seen in the previous 21 days counts as new, so this is a rough value)")
        rows = []
        for day in window:
            if shift(day, 7) > today:
                continue
            earlier = {shift(day, -i) for i in range(1, 22)}
            new = [d for d, active in seen.items() if day in active and not active & earlier]
            if not new:
                continue
            back = sum(1 for d in new if shift(day, 7) in seen[d])
            rows.append([day, fmt(len(new)), fmt(back), f"{round(100 * back / len(new))}%"])
        print(table(["Date", "New installations", "Day 7", "Retention"], rows) if rows else "(not yet 7 days)")

        latest = {}
        for (day, device), v in reports.items():
            if day in inside and (device not in latest or day > latest[device][0]):
                latest[device] = (day, v)
        print(f"\n分布（窗口内 {fmt(len(latest))} 个安装，各取最近一次上报）")
        for field, label in [("app", "Version"), ("abi", "ABI"), ("maker", "Manufacturer"), ("engine", "Runtime"), ("lang", "Language"), ("sdk", "System API")]:
            values = Counter(str(int(num(v.get(field)))) if field == "sdk" else (v.get(field) or "") for _, v in latest.values())
            print(f"{label}：{spread(values)}")
        # Model and system come from 1.0.15 on. A value fewer than MIN_GROUP
        #installs share would point at too few people: it goes under Other.
        for field, label in [("model", "Device model"), ("rom", "OS version")]:
            values = Counter(v.get(field) for _, v in latest.values() if v.get(field))
            if not values:
                print(f"{label}：—（1.0.15 起才上报）")
                continue
            kept = Counter({k: n for k, n in values.items() if n >= MIN_GROUP})
            kept["Other"] = 0
            small = sum(n for k, n in values.items() if n < MIN_GROUP)
            if small:
                kept["Other"] = small
            else:
                del kept["Other"]
            print(f"{label}（{fmt(sum(values.values()))} 个安装上报）：{spread(kept, top=10)}")


if __name__ == "__main__":
    main()
