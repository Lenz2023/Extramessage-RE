"""Check and package drafts in an isolated app. This tool never installs a pack."""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED

from audit import APP, DATA, DRAFTS, ROOT, read, targets

CHAPTERS = ("chapter_01", "chapter_02")
PACK = Path("assets/pak")
SCRIPT = Path("tools/pack_encrypted_assets.py")
WORK = ROOT / "开发文档"
PACK_READER = Path(__file__).with_name("read_story_pack.dart")
SAVE_TYPES = {"choice", "wait", "ending", "day_marker"}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def checksums(folder):
    return {
        p.relative_to(folder).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
        for p in sorted(folder.rglob("*")) if p.is_file()
    }


def decode_pack(folder):
    dart = shutil.which("dart")
    require(dart, "找不到 Dart SDK")
    if os.name == "nt" and Path(dart).suffix.lower() == ".bat":
        sdk_dart = Path(dart).parent / "cache/dart-sdk/bin/dart.exe"
        if sdk_dart.is_file():
            dart = str(sdk_dart)
    out = subprocess.check_output([dart, str(PACK_READER), str(folder)], cwd=APP)
    return json.loads(out)


def by_chapter(payloads):
    return {
        meta["id"]: payloads[meta["storyFile"]]
        for meta in payloads["b01.dat"]["chapters"]
    }


def reachable(story):
    nodes = story["nodes"]
    visited = set()
    pending = [story["entryNode"]]
    while pending:
        node_id = pending.pop()
        if node_id in nodes and node_id not in visited:
            visited.add(node_id)
            pending.extend(targets(nodes[node_id]))
    return visited


def old_save_diff(old, new):
    old_nodes, new_nodes = old["nodes"], new["nodes"]
    old_reachable, new_reachable = reachable(old), reachable(new)
    common = old_nodes.keys() & new_nodes.keys()
    removed = old_nodes.keys() - new_nodes.keys()
    retyped = {key for key in common if old_nodes[key]["type"] != new_nodes[key]["type"]}
    return {
        "removed_node_ids": sorted(removed),
        "removed_reachable_node_ids": sorted(removed & old_reachable),
        "no_longer_reachable_node_ids": sorted((old_reachable & common) - new_reachable),
        "removed_wait_targets": sorted({
            target for node in old_nodes.values() if node["type"] in ("wait", "choice")
            for target in (node.get("next"), node.get("timeoutNext")) if target in removed
        }),
        "changed_node_types": {
            key: [old_nodes[key]["type"], new_nodes[key]["type"]] for key in sorted(retyped)
        },
        "choice_history_conflicts": sorted(
            key for key, node in old_nodes.items() if node["type"] == "choice"
            and (key in removed or key in retyped
                 or node.get("options") != new_nodes[key].get("options"))
        ),
        "changed_resume_nodes": sorted(
            key for key in common
            if old_nodes[key]["type"] in SAVE_TYPES
            and list(targets(old_nodes[key])) != list(targets(new_nodes[key]))
        ),
        "candidate_only_reachable_node_ids": sorted(new_reachable - old_nodes.keys()),
    }


def bundled_asset(asset, roots):
    path = Path(asset)
    return (
        not path.is_absolute() and ".." not in path.parts
        and (APP / path).is_file()
        and (path.as_posix() in roots or path.parent.as_posix() + "/" in roots)
    )


def preflight(chapter_id, source, draft, shipped, known_actions, asset_roots, gallery, terms):
    errors, warnings, placeholders = [], [], []
    nodes, source_nodes = draft["nodes"], source["nodes"]
    live = reachable(draft)
    if draft.get("id") != chapter_id or draft.get("schemaVersion") != "1.0":
        errors.append("章节 ID 或协议版本不符")
    for entry in [draft["entryNode"], *(day["nodeId"] for day in draft["days"])]:
        if entry not in nodes:
            errors.append(f"入口不存在：{entry}")
    for key, node in nodes.items():
        errors.extend(f"目标不存在：{key} → {t}" for t in targets(node) if t not in nodes)
        kind = node["type"]
        if kind in ("capability", "audio", "system_action"):
            action = f"{kind}/{node.get('actionType', '')}"
            if action not in known_actions:
                errors.append(f"客户端未登记能力：{key} {action}")
        if any(re.search(r"待补|待定|\bTODO\b|占位", str(node.get(field, "")), re.I)
               for field in ("text", "title", "label", "fallbackText")):
            placeholders.append({"node": key, "reachable": key in live})
        asset = node.get("asset", "")
        if kind == "voice" and asset:
            asset = asset if asset.startswith("assets/") else "assets/" + asset
            if asset.endswith((".ogg", ".wav")):
                asset = asset[:-4] + ".bin"
        if asset and not bundled_asset(asset, asset_roots):
            errors.append(f"资源未打入客户端：{key} {asset}")
        image_id = node.get("imageId")
        if image_id and (node.get("unlockGallery") or kind == "moment") and image_id not in gallery:
            warnings.append(f"图鉴无对应条目：{key} {image_id}")
        term = node.get("term")
        if kind == "dictionary" and term and term not in terms:
            warnings.append(f"词条目录无对应词条：{key} {term}")
    return {
        "source_nodes": len(source_nodes),
        "candidate_nodes": len(nodes),
        "candidate_reachable": len(live),
        "added": len(nodes.keys() - source_nodes.keys()),
        "removed": len(source_nodes.keys() - nodes.keys()),
        "changed": sum(nodes[key] != source_nodes[key] for key in nodes.keys() & source_nodes.keys()),
        "placeholders": placeholders,
        "errors": errors,
        "warnings": warnings,
        "old_save": old_save_diff(shipped, draft),
    }


def verify_pack(candidate, data):
    manifest = read(data / "manifest.json")
    actual = candidate["b01.dat"]
    expected_manifest = {
        "schemaVersion": manifest["schemaVersion"],
        "gameTitle": manifest["gameTitle"],
        "source": "yishijie_unified",
        "dictionaryFile": "b02.dat",
        "galleryFile": "b03.dat",
        "chapters": [],
    }
    for index, meta in enumerate(manifest["chapters"], 4):
        file_name = f"b{index:02d}.dat"
        expected_manifest["chapters"].append(dict(meta, storyFile=file_name))
        require(candidate[file_name] == read(data / meta["storyFile"]), f"回读不一致：{meta['id']}")
    require(actual == expected_manifest, "章节清单回读不一致")
    require(candidate["b02.dat"] == read(data / manifest["dictionaryFile"]), "词典回读不一致")
    require(candidate["b03.dat"] == read(data / manifest["galleryFile"]), "图鉴回读不一致")
    expected_files = {"b01.dat", "b02.dat", "b03.dat"}
    expected_files.update(chapter["storyFile"] for chapter in actual["chapters"])
    require(candidate.keys() == expected_files, "包包含多余或缺失的文件")


def verify_web(stage, output):
    for name in ("lib", "web"):
        shutil.copytree(APP / name, stage / name)
    for name in ("pubspec.yaml", "pubspec.lock"):
        shutil.copy2(APP / name, stage / name)
    flutter = shutil.which("flutter")
    require(flutter, "找不到 Flutter SDK")
    subprocess.run([flutter, "pub", "get", "--offline"], cwd=stage, check=True)
    subprocess.run([flutter, "build", "web", "--release", "--no-pub",
                    "--no-web-resources-cdn", "--target", "lib/main.dart"], cwd=stage, check=True)
    web = stage / "build/web"
    require(checksums(web / "assets/assets/pak") == checksums(stage / PACK),
            "Flutter 产物中的素材包与候选包不一致")
    require(not (web / "assets/assets/data").exists(), "Flutter 产物包含剧情明文目录")
    require(not any(web.rglob("*_draft.json")), "Flutter 产物包含独立草稿文件")
    shutil.copytree(web, output / "web-演练勿发布")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build-web", action="store_true", help="also build the isolated Flutter Web release")
    args = parser.parse_args()
    protected = [APP / "assets/data", APP / PACK, DRAFTS]
    initial = [checksums(folder) for folder in protected]
    try:
        rehearse(args.build_web, initial)
    finally:
        require(initial == [checksums(folder) for folder in protected], "检测到现场文件变化，请核对")


def rehearse(build_web, initial):
    output = WORK / "发布演练" / datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    output.mkdir(parents=True, exist_ok=False)
    print(f"演练目录：{output}", flush=True)
    manifest = read(DATA / "manifest.json")
    dict_rows = read(DATA / manifest["dictionaryFile"])["entries"]
    gallery_data = read(DATA / manifest["galleryFile"])
    gallery = {entry["id"] for entry in gallery_data["entries"]}
    terms = {entry["term"] for entry in dict_rows}
    known_actions = read(ROOT / "剧情重构/review_tool/protocol/catalog.json")["legacy"]
    asset_config = (APP / "pubspec.yaml").read_text(encoding="utf8")
    asset_roots = re.findall(r"^\s+- (assets/[^\s]+)$", asset_config, re.M)
    sources = {meta["id"]: read(DATA / meta["storyFile"]) for meta in manifest["chapters"]}
    shipped_pack = decode_pack(APP / PACK)
    shipped = by_chapter(shipped_pack)
    drafts = {cid: read(DRAFTS / f"{cid}_draft.json") for cid in CHAPTERS}
    report = {
        "status": "rehearsal",
        "checks": {cid: preflight(cid, sources[cid], drafts[cid], shipped[cid],
                                  known_actions, asset_roots, gallery, terms) for cid in CHAPTERS},
        "shipped_pack_differs_from_source": sorted(
            cid for cid, story in sources.items() if shipped.get(cid) != story
        ),
        "shipped_catalog_differs_from_source": [
            name for name, file_name in (("dictionaryFile", "b02.dat"), ("galleryFile", "b03.dat"))
            if shipped_pack[file_name] != read(DATA / manifest[name])
        ],
        "gallery_declared_count": gallery_data.get("count"),
        "gallery_actual_count": len(gallery_data["entries"]),
    }
    blockers = []
    for cid, result in report["checks"].items():
        blockers.extend(f"{cid} {error}" for error in result["errors"])
        if result["placeholders"]:
            blockers.append(f"{cid} 有待处理的占位内容")
        if any(result["old_save"].values()):
            blockers.append(f"{cid} 需确认旧档兼容策略")
    if report["shipped_pack_differs_from_source"] or report["shipped_catalog_differs_from_source"]:
        blockers.append("现有包与正式源码有漂移，需确认发布范围")
    report["blockers"] = blockers
    report_path = output / "预检报告.json"

    def write_report():
        report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf8")

    write_report()
    with TemporaryDirectory(dir=output, prefix="app-stage-") as temp:
        stage = Path(temp)
        require(stage.parent.resolve() == output.resolve(), "隔离目录异常")
        shutil.copytree(APP / "assets", stage / "assets",
                        ignore=shutil.ignore_patterns("*.tmp"))
        (stage / SCRIPT).parent.mkdir()
        shutil.copy2(APP / SCRIPT, stage / SCRIPT)
        data = stage / "assets/data"
        rollback = output / "正式资源回退快照.zip"
        with ZipFile(rollback, "x", ZIP_DEFLATED) as archive:
            for folder in (data, stage / PACK):
                for file in sorted(folder.rglob("*")):
                    if file.is_file():
                        archive.write(file, file.relative_to(stage).as_posix())

        for meta in manifest["chapters"]:
            cid = meta["id"]
            if cid in drafts:
                shutil.copy2(DRAFTS / f"{cid}_draft.json", data / meta["storyFile"])
                meta.update(stats=drafts[cid]["stats"], daysCount=len(drafts[cid]["days"]))
        (data / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf8")
        subprocess.run([sys.executable, "-B", "-X", "utf8", str(stage / SCRIPT)], cwd=stage, check=True)
        candidate = decode_pack(stage / PACK)
        verify_pack(candidate, data)
        require(by_chapter(candidate) == sources | drafts, "候选剧情与隔离输入不一致")
        report["candidate_pack_sha256"] = checksums(stage / PACK)
        shutil.copytree(stage / PACK, output / "候选素材包-演练勿发布")
        report["pack_round_trip"] = True
        write_report()
        build_error = None
        if build_web:
            try:
                verify_web(stage, output)
                report["web_bundle_verified"] = True
            except (OSError, RuntimeError, subprocess.CalledProcessError) as exc:
                build_error = exc
                report["web_bundle_verified"] = False
        with ZipFile(rollback) as archive:
            for path in (data, stage / PACK):
                for file in path.rglob("*"):
                    if file.is_file() and file.relative_to(stage).as_posix() not in archive.namelist():
                        file.unlink()
            for name in archive.namelist():
                (stage / name).write_bytes(archive.read(name))
        require(checksums(data) == initial[0], "恢复后的正式源码哈希不一致")
        require(checksums(stage / PACK) == initial[1], "恢复后的正式包哈希不一致")
        require(decode_pack(stage / PACK) == shipped_pack, "回退包无法按原样回读")
        report["rollback_verified"] = True
        write_report()
        if build_error is not None:
            raise build_error
    print(f"素材回读及回退通过。发布阻塞项 {len(blockers)} 组。报告：{report_path}")


if __name__ == "__main__":
    main()
