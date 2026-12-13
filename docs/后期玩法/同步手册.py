"""Validate proposal references and refresh the offline handbook's embedded data."""
import json
from itertools import combinations_with_replacement
from pathlib import Path

BASE = Path(__file__).resolve().parent
page = BASE / "搭配手册.html"
data = json.loads((BASE / "玩法提案.json").read_text(encoding="utf-8-sig"))


def catalog(key, field="id"):
    items = data[key]
    mapped = {x[field]: x for x in items}
    if len(mapped) != len(items):
        raise ValueError(f"Duplicate {field} in {key}")
    return mapped


heroes = catalog("heroes")
spells = catalog("spells")
levels = catalog("levels")
charms = catalog("charms", "name")
builds = catalog("builds", "name")
elements = sorted({x["element"] for x in spells.values()})
pairs = [tuple(sorted(row["elements"])) for row in data["synergies"]]
if sorted(pairs) != list(combinations_with_replacement(elements, 2)):
    raise ValueError("Expected one rule per element pair")
for spell in spells.values():
    if len(spell["forks"]) != 2:
        raise ValueError(spell["name"])
for h in heroes.values():
    if h["primary"] not in spells:
        raise ValueError(h["id"])
for name, build in builds.items():
    primary = heroes[build["hero"]]["primary"]
    secondary = build["secondary"]
    if primary == secondary or build["map"] not in levels or build["charm"] not in charms:
        raise ValueError(name)
    equipped = [spells[k] for k in (primary, secondary) if k is not None]
    if not any(s["projectile"] for s in equipped) and (
        build["charm"] == "裂纹透镜" or build["card"] in {"回旋弹道", "分裂弹头", "圣光折射"}
    ):
        raise ValueError(name)
    if len({s["element"] for s in equipped}) < 2 and build["card"] in {"元素共鸣", "连锁反应"}:
        raise ValueError(name)

html = page.read_text(encoding="utf-8")
start = '<script type="application/json" id="data">'
prefix, rest = html.split(start, 1)
_, suffix = rest.split("</script>", 1)
payload = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("<", r"\u003c")
page.write_text(prefix + start + payload + "</script>" + suffix, encoding="utf-8")
print(f"OK: {len(builds)} builds, {len(pairs)} pairs, {len(levels)} maps")
