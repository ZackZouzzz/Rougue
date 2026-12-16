"""Replay 50 Easy touch routes and 120 Wastes encounters on an imported Godot project."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
SEEDS = (9413, 3202, 8042, 1729, 251216, 112358, 47815, 76543, 30317, 222229)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    engine = args.godot.resolve(strict=True)
    env = {k: v for k, v in os.environ.items() if not k.startswith("ROUGUE_")}
    jobs = [("m12_3_circle", {"CIRCLE_SEED": seed, "CIRCLE_ROUTE": route}, 1)
            for seed in SEEDS for route in range(5)]
    jobs += [("beacon_ember_playthrough", {"EMBER_DIFFICULTY": mode, "EMBER_HOLDOUT": group},
              36 if group else 24) for mode in ("normal", "hard") for group in (0, 1)]

    def replay(job):
        script, params, expected = job
        overrides = {"ROUGUE_" + k: str(v) for k, v in params.items()}
        with tempfile.TemporaryDirectory() as temp:
            result = subprocess.run(
                [engine, "--headless", "--fixed-fps", "60", "--log-file", Path(temp) / "game.log",
                 "--script", f"res://tests/{script}.gd"],
                cwd=ROOT, env={**env, **overrides}, timeout=180, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, encoding="utf-8", errors="replace",
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        lines = result.stdout.splitlines()
        rows = [json.loads(line.split(" ", 1)[1]) for line in lines if line.startswith(("CIRCLE ", "ROUTE "))]
        if result.returncode or "ERROR:" in result.stdout or len(rows) != expected:
            raise RuntimeError(f"{params}\n{result.stdout[-1200:]}")
        return rows

    with ThreadPoolExecutor(max_workers=4) as pool:
        rows = [row for group in pool.map(replay, jobs) for row in group]
    with args.output.open("x", encoding="utf8") as file:
        json.dump(rows, file, ensure_ascii=False, indent=1)
    print(f"Recorded {len(rows)} runs in {args.output}")


if __name__ == "__main__":
    main()
