#!/usr/bin/env python3
"""Summarise --compare-refresh JSON, or print exact nominal cadence without a capture."""
import argparse
import json
import math
from fractions import Fraction
from pathlib import Path
from statistics import mean

RATES = {"24": Fraction(24), "23976": Fraction(24000, 1001), "25": Fraction(25),
         "30": Fraction(30), "2997": Fraction(30000, 1001), "50": Fraction(50),
         "60": Fraction(60), "5994": Fraction(60000, 1001)}
HZ = (72, 120)


def fps(card):
    return f"{float(RATES[card]):.3f}".rstrip("0").rstrip(".")


def cadence(card, hz):
    """Complete cycle of integer holds and RMS error from the ideal frame period."""
    ratio = hz / RATES[card]
    low, extra = divmod(ratio.numerator, ratio.denominator)
    holds = {low: ratio.denominator - extra}
    if extra:
        holds[low + 1] = extra
    p = extra / ratio.denominator
    return holds, 1000 * math.sqrt(p * (1 - p)) / hz


def ideal():
    lines = ["## Calculated cadence", "",
             "Each entry gives refreshes per picture × number of pictures in one exact cycle, "
             "then RMS frame duration error in milliseconds. Assumes every refresh is available.", "",
             "| Source fps | 72 Hz | 120 Hz |", "|---|---|---|"]
    for card in RATES:
        row = [fps(card)]
        for hz in HZ:
            holds, rms = cadence(card, hz)
            text = ", ".join(f"{n} × {count}" for n, count in holds.items())
            row.append(f"{text} · {rms:.2f} ms")
        lines.append("| " + " | ".join(row) + " |")
    return lines


def counter_delta(row, name):
    a, b = row["prior"], row["after"]
    if name not in a or name not in b or b[name] < a[name]:
        return None
    return b[name] - a[name]


def compositor(row):
    if not row["prior"] or not row["after"]:
        return None
    dt = counter_delta(row, "us")
    total = counter_delta(row, "frame_presents")
    if not dt or not total:
        return None
    # Calls bracket the playback sample. Don't infer a display rate from
    # the number of draws, which can be half the compositor rate.
    reproj = counter_delta(row, "reprojected_frames")
    return {"hz": total * 1e6 / dt, "drops": counter_delta(row, "dropped_frames"),
            "reprojection": None if reproj is None else 100 * reproj / total,
            "submits": counter_delta(row, "frame_submits"), "total": total}


def power(samples):
    # Current while charging mixes external supply and battery charging.
    if len(samples) < 2 or any(s.get("status") != "Discharging" or not s.get("power_w") for s in samples):
        return None
    return mean(s["power_w"] for s in samples)


def draws(ticks, card):
    start = ticks[0][0]
    last_change = start
    gaps, holds = [], []
    skipped = 0
    for (t0, i0), (t1, i1) in zip(ticks, ticks[1:]):
        if t1 <= t0 or i1 < i0 or i0 < 0:
            raise ValueError("non-monotonic draw times or card indices")
        gaps.append((t1 - t0) / 1000)
        if i1 != i0:
            skipped += i1 - i0 - 1
            if last_change != start:  # Discard the incomplete hold at each edge.
                holds.append((t1 - last_change) / 1000)
            last_change = t1
    if not holds:
        raise ValueError("no complete picture holds")
    period = 1000 / float(RATES[card])
    return {"hz": len(gaps) * 1e6 / (ticks[-1][0] - start), "skipped": skipped,
            "max_gap": max(gaps), "rms": math.sqrt(mean((d - period) ** 2 for d in holds)),
            "p95": sorted(holds)[math.ceil(len(holds) * 0.95) - 1]}


def fmt(value, precision=1):
    return "—" if value is None else f"{value:.{precision}f}"


def render(data):
    desktop = data["desktop"]
    lines = ["# Refresh comparison", "", f"{data['date_utc']} UTC · {data['room']} · "
             f"{data['seconds']:g} s per card", ""]
    if desktop:
        lines += ["Desktop frame caps only. These data cannot establish headset behaviour.", ""]
    else:
        lines += ["OpenXR rates, app draw callbacks and SteamVR counter differences. "
                  "Power is mean battery draw while discharging.", ""]
    expected = {(card, hz) for card in RATES for hz in HZ}
    actual = {(r["card"], r["hz"]) for r in data["rows"]}
    if not data["complete"] or actual != expected or len(data["rows"]) != len(expected):
        lines += ["**Incomplete run.** " + (data.get("error") or "Missing or duplicate samples."), ""]
    lines += ["## Drawn motion cards", "",
              "Draws are app callbacks per second. Hold error is RMS deviation from the source period. "
              "Skips count missing card indices. Presents and reprojections come from the compositor. "
              "A dash means no valid measurement.", "",
              "| fps | Target Hz | Draws/s | Hold error ms | P95 hold ms | Skips | Presents/s | Reprojected % | Drops | W |",
              "|---|---|---|---|---|---|---|---|---|---|"]
    watts = {}
    for row in sorted(data["rows"], key=lambda r: (RATES[r["card"]], r["hz"])):
        card, hz = row["card"], row["hz"]
        draw = draws(row["ticks"], card)
        vr = {} if desktop else compositor(row) or {}
        w = None if desktop else power(row["battery"])
        if w is not None:
            watts[card, hz] = w
        cols = [fps(card), str(hz), fmt(draw["hz"]), fmt(draw["rms"], 2), fmt(draw["p95"]),
                str(draw["skipped"]), fmt(vr.get("hz")), fmt(vr.get("reprojection")),
                fmt(vr.get("drops"), 0), fmt(w, 2)]
        lines.append("| " + " | ".join(cols) + " |")
    if set(watts) == expected and data["complete"]:
        delta = mean(watts[c, 120] - watts[c, 72] for c in RATES)
        lines += ["", f"Mean paired battery difference at 120 Hz relative to 72 Hz is {delta:+.2f} W."]
    lines += ["", "## Rate changes", "",
              "Time to first observation sustained for 500 ms, and the longest gap between draw callbacks. "
              "Neither directly measures optical blackout.", ""]
    for switch in data["switches"]:
        if not switch["from"] or switch["from"] == switch["to"]:
            continue
        times = [switch["start_us"]] + [p[0] for p in switch["ticks"]] + [switch["end_us"]]
        longest = max(b - a for a, b in zip(times, times[1:])) / 1000
        reached = switch["reached_us"]
        wait = "unconfirmed" if reached is None else f"{(reached - times[0])/1000:.1f} ms to stable rate"
        lost = "interrupted" if switch["focus_or_play_lost"] else "continuous"
        timed_out = None if desktop else counter_delta(switch, "frame_presents_timed_out")
        lines.append(f"- {switch['from']} → {switch['to']} Hz · {wait} · {longest:.1f} ms maximum gap "
                     f"· focus/playback {lost} · timed-out presents {fmt(timed_out, 0)}")
    return "\n".join(lines + [""] + ideal()) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", nargs="?", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    text = render(json.loads(args.capture.read_text(encoding="utf-8"))) if args.capture else "\n".join(ideal()) + "\n"
    if args.out:
        args.out.write_text(text, encoding="utf-8")
    else:
        print(text, end="")


if __name__ == "__main__":
    main()
