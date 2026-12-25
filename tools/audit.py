"""Read-only inventory of story sources. Run with Python 3.10+."""
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "app"
DATA = APP / "assets/data"
DRAFTS = ROOT / "剧情重构/drafts"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def targets(node):
    for key in ("next", "trueNext", "falseNext", "timeoutNext"):
        if node.get(key):
            yield node[key]
    for option in node.get("options", []):
        if option.get("next"):
            yield option["next"]


def scan(path, meta=None):
    story = read(path)
    nodes = story["nodes"]
    errors = []
    edges = {key: list(targets(v)) for key, v in nodes.items()}
    todo = [story["entryNode"]]
    seen = set()
    while todo:
        key = todo.pop()
        if key in seen or key not in nodes:
            continue
        seen.add(key)
        todo.extend(edges[key])
    for key in [story["entryNode"], *(day["nodeId"] for day in story.get("days", []))]:
        if key not in nodes:
            errors.append(f"missing entry {key}")
    for key, links in edges.items():
        errors.extend(f"{key} -> {t}" for t in links if t not in nodes)
    actions = Counter()
    pending = []
    for key, node in nodes.items():
        if node.get("actionType"):
            actions[node["actionType"]] += 1
        if "待补" in node.get("text", ""):
            pending.append(key)
        asset = node.get("asset", "")
        # AudioService._toBinAssetPath maps logical voice names to bundled files.
        if node["type"] == "voice" and asset:
            if not asset.startswith("assets/"):
                asset = "assets/" + asset
            if asset.endswith((".ogg", ".wav")):
                asset = asset[:-4] + ".bin"
        if asset.startswith("assets/") and not (APP / asset).is_file():
            errors.append(f"{key} missing {asset}")
    print(f"{path.stem}: nodes={len(nodes)} reachable={len(seen)} "
          f"unreachable={len(nodes)-len(seen)} pending={len(pending)} actions={dict(actions)}")
    if pending:
        print("  placeholders:", ", ".join(pending))
    for label, source in (("manifest", meta), ("story", story)):
        expected = (source or {}).get("stats", {}).get("nodes")
        if expected is not None and expected != len(nodes):
            print(f"  WARNING {label}.stats.nodes={expected}, actual={len(nodes)}")
    for error in errors:
        print("  ERROR", error)
    return len(errors)


def main():
    manifest = read(DATA / "manifest.json")
    errors = 0
    for item in manifest["chapters"]:
        errors += scan(DATA / item["storyFile"], item)
        if item.get("cover") and not (APP / item["cover"]).is_file():
            print("ERROR missing cover", item["cover"])
            errors += 1
    for path in sorted(DRAFTS.glob("*_draft.json")):
        errors += scan(path)
    for field in ("dictionaryFile", "galleryFile"):
        catalog = read(DATA / manifest[field])
        entries = catalog["entries"]
        print(field, len(entries))
        if catalog.get("count", len(entries)) != len(entries):
            print(f"  WARNING declared count={catalog['count']}, actual={len(entries)}")
        for entry in entries:
            asset = entry.get("asset", "")
            if asset.startswith("assets/") and not (APP / asset).is_file():
                print("ERROR missing", asset)
                errors += 1
    print("pak files:", len(list((APP / "assets/pak").glob("*.dat"))))
    print("Broken references checked above:", errors)
    return int(errors > 0)


if __name__ == "__main__":
    raise SystemExit(main())
