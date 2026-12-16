"""Check m5_stress diagnostics and split measured frame time by simulation window."""
import argparse
import csv
import json
import math
from pathlib import Path


def percentile(values, fraction=0.95):
    if not values:
        return None
    return sorted(values)[math.ceil(len(values) * fraction) - 1] / 1000


def summarize(rows):
    steps = [r for r in rows if r["steps"]]
    drawn = [r for r in rows if r["draw_us"] >= 0]
    long_frames = [r for r in rows if r["frame_us"] > 100000]
    wall = sum(r["frame_us"] for r in rows)
    return {
        "frames": len(rows),
        "wall_s": round(wall / 1e6, 3),
        "last_tick": rows[-1]["tick"],
        "drops": rows[-1]["drops"],
        "frame_p95_ms": percentile([r["frame_us"] for r in rows]),
        "max_ms": max(r["frame_us"] for r in rows) / 1000,
        "frames_over_16_7_ms": sum(r["frame_us"] > 16700 for r in rows),
        "frames_over_100_ms": len(long_frames),
        "long_frame_wall_pct": round(100 * sum(r["frame_us"] for r in long_frames) / wall, 2),
        "focused_frames": sum(r["focused"] for r in rows),
        "window_modes": sorted({r["window_mode"] for r in rows}),
        "multi_step_frames": sum(r["steps"] > 1 for r in rows),
        "physics_frames": len(steps),
        "physics_batch_p95_ms": percentile([r["physics_batch_us"] for r in steps]),
        "max_step_p95_ms": percentile([r["max_step_us"] for r in steps]),
        "drawn_frames": len(drawn),
        "before_draw_p95_ms": percentile([r["before_draw_us"] for r in drawn]),
        "draw_p95_ms": percentile([r["draw_us"] for r in drawn]),
        "other_p95_ms": percentile([
            r["frame_us"] - r["before_draw_us"] - r["draw_us"] - r["physics_batch_us"] for r in drawn
        ]),
    }


def analyze(path):
    report = json.loads(path.read_text(encoding="utf8"))
    with Path(str(path) + ".us.csv").open(encoding="utf8") as source:
        frames = [int(row["frame_us"]) for row in csv.DictReader(source)]
    with Path(str(path) + ".trace.csv").open(encoding="utf8") as source:
        rows = [{k: int(v) for k, v in row.items()} for row in csv.DictReader(source)]
    if not rows or len(rows) != report["frames"] or frames != [r["frame_us"] for r in rows]:
        raise ValueError("Missing or inconsistent frame samples")
    for p in [50, 95, 99]:
        if not math.isclose(percentile(frames, p / 100), report[f"p{p}_ms"], abs_tol=1e-6):
            raise ValueError(f"P{p} does not match the raw intervals")
    prev = None
    end_tick = (report["requested_seconds"] + report["warmup_seconds"]) * 60
    windows = {}
    for r in rows:
        if prev is not None and r["tick"] - prev != r["steps"]:
            raise ValueError(f"Physics step mismatch at tick {r['tick']}")
        if not 0 <= r["max_step_us"] <= r["physics_batch_us"] <= r["frame_us"]:
            raise ValueError("Invalid physics timing")
        prev = r["tick"]
        # The final tick of each 30 s segment belongs to that segment.
        segment = max(0, (min(prev, end_tick) - report["warmup_seconds"] * 60 - 1) // 1800)
        windows.setdefault(segment, []).append(r)
    if report["complete"] != (prev >= end_tick) or prev != round(report["simulated_seconds"] * 60):
        raise ValueError("Inconsistent simulation duration")
    full = (report["complete"] and report["requested_seconds"] == 120
            and report["release"] and report["display"] == "Windows" and report["vsync_disabled"]
            and report["physics_hz"] == 60 and report["spawn_seed"] == 9413
            and report["warmup_seconds"] == 2 and rows[0]["tick"] - rows[0]["steps"] < 120 <= rows[0]["tick"]
            and any(row["draw_us"] >= 0 for row in rows)
            and rows[-1]["tick"] >= 7320 and report["resolution"] == "(1920, 1080)"
            and report["max_bolts"] == 300 and report["max_enemies"] == 200)
    return {"run": report, "full_workload": full,
            "met_frame_budget": report["p95_ms"] <= 16.7 if full else None,
            "overall": summarize(rows),
            "by_simulation_30s": [summarize(group) for group in windows.values()],
            "slowest": sorted(rows, key=lambda row: -row["frame_us"])[:5]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("result", type=Path, help="ROUGUE_STRESS_RESULT JSON path")
    print(json.dumps(analyze(parser.parse_args().result), indent=2))
