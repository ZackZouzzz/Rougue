"""Run the offline Godot suite on a project copy with a separate user:// directory."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import uuid


ROOT = Path(__file__).resolve().parents[1]
# Explicit list so new network and interactive tests cannot start unattended.
CASES = [name + "_smoke" for name in """
m0 m1_1 m1_2 m1_3 m2_1 m2_2 m3_1 m3_2 m4_1 m4_2 m4_3
m6_1 m6_2 m6_3 m6_4 m7_bridge m7 m8_mine m8_1 m8_2 m8_3 m8_4 m8_5
m9_1 m9_2 m9_3 m9_4 m10_1 m10_1_1 m10_1_2 m10_1_3 m10_2_1 m10_2_2 m10_2_3 m10_2_4
m11_1 m11_2 m11_3 m11_4 m11_5 m11_6 m11_7 m11_8 m12_1 m12_2 m12_4 m12_5 m12_6 m12_7 m12_8 m13_1 m13_2
battle_spells crystal_pickup difficulty entrance ios_font landscape menu_loadouts
menu_navigation scene_polish solo_language android_touch beacon_ember profile_recovery expedition_ui upgrade_touch
watch_recovery weekly_recovery contract_path map_recovery trip_recovery
""".split()] + ["beacon_ember_hud"]
# Long simulations require an explicit selection. Keep the default smoke suite fast.
PLAYTHROUGHS = ["m9_3_playthrough", "m11_7_watch", "m12_1_playthrough", "m12_2_playthrough"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path, help="Godot 4.8 console executable")
    parser.add_argument("logs", type=Path, help="New output directory")
    parser.add_argument("--only", nargs="+", choices=CASES + PLAYTHROUGHS)
    args = parser.parse_args()
    godot = args.godot.resolve(strict=True)
    logs = args.logs.resolve()
    logs.mkdir(parents=True, exist_ok=False)
    cases = args.only or CASES
    env = {k: v for k, v in os.environ.items() if not k.startswith("ROUGUE_")}
    failures = []
    with tempfile.TemporaryDirectory(prefix="rougue-solo-") as directory:
        project = Path(directory)
        for folder in ("game", "tests"):
            shutil.copytree(ROOT / folder, project / folder)
        shutil.copy2(ROOT / "game_config.json", project)
        user_dir = "rougue-test-" + uuid.uuid4().hex
        settings = (ROOT / "project.godot").read_text(encoding="utf-8-sig").replace(
            "[application]", f'[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="{user_dir}"', 1)
        config = project / "project.godot"
        # Font data is generated on first import. Enable the real theme before testing.
        config.write_text(re.sub(r"(?m)^theme/custom_font=.*$", "", settings), encoding="utf8")
        (project / "isolation.gd").write_text(
            'extends SceneTree\nfunc _initialize():\n'
            '\tvar dir := ProjectSettings.globalize_path("user://").trim_suffix("/").get_file()\n'
            '\tprint("Isolated ", dir)\n'
            f'\tquit(0 if dir == "{user_dir}" else 1)\n', encoding="utf8")

        def run(name, options, expected):
            with (logs / (name + ".log")).open("wb") as output:
                try:
                    result = subprocess.run([str(godot), "--headless", "--path", str(project), *options],
                                            cwd=project, env=env, stdout=output, stderr=subprocess.STDOUT,
                                            timeout=1200 if name in PLAYTHROUGHS else 180,
                                            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
                except subprocess.TimeoutExpired:
                    print("TIMEOUT", name, flush=True)
                    return False
            text = (logs / (name + ".log")).read_text(encoding="utf8", errors="replace")
            # M11.5 deliberately saves to an absent folder to verify rollback.
            warnings = re.findall(r"^WARNING: (.*)$", text, re.MULTILINE)
            rollback = (name == "m11_5_smoke" and warnings == ["Could not save the player profile."]
                        and "_ledger (res://tests/m11_5_smoke.gd:" in text)
            ok = (result.returncode == 0 and expected in text and (not warnings or rollback)
                  and not re.search(r"ERROR:|FAIL \|", text))
            print("PASS" if ok else "FAIL", name, result.returncode, flush=True)
            return ok

        if not run("import", ["--import"], "Godot Engine v4.8."):
            return 1
        config.write_text(settings, encoding="utf8")
        if not run("isolation", ["--script", "res://isolation.gd"], "Isolated " + user_dir):
            return 1
        for name in cases:
            limit = "500000" if name in PLAYTHROUGHS else ("50000" if name in ("m12_5_smoke", "m12_6_smoke", "m12_7_smoke") else "20000")
            options = ["--fixed-fps", "60", "--quit-after", limit, "--script", f"res://tests/{name}.gd"]
            if not run(name, options, "finished with 0 failure"):
                failures.append(name)
    print(f"Completed {len(cases)} cases, {len(failures)} failed", *failures)
    return int(bool(failures))


if __name__ == "__main__":
    raise SystemExit(main())
