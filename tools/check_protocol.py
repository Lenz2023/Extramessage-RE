"""Exercise T03 in Dart and a temporary offline Chromium profile."""
import json
import os
import re
import shutil
import subprocess
import tempfile
from collections import Counter
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parents[1]
REVIEW = ROOT / "剧情重构/review_tool"
PROTOCOL = REVIEW / "protocol"


def read(path):
    return json.loads(path.read_bytes())


def require(test, detail):
    if not test:
        raise ValueError(detail)


def fixtures(catalog):
    samples = read(PROTOCOL / "examples.json")
    rows = []
    for i, case in enumerate(samples["cases"]):
        data = samples["nodes"][case["node"]] | case.get("patch", {})
        rows.append(dict(case, name=f"example-{i+1}", data=data, targets=samples["targets"]))
    for path in sorted((ROOT / "剧情重构/drafts").glob("chapter_0[12]_draft.json")):
        nodes = read(path)["nodes"]
        for key, n in nodes.items():
            kind = n["type"]
            if kind not in ("system_action", "choice", "condition"):
                continue
            edges = [o["next"] for o in n.get("options", [])]
            edges += [n[k] for k in ("timeoutNext", "trueNext", "falseNext", "next") if n.get(k)]
            require(all(k in nodes for k in edges), (key, edges))
            row = dict(name=path.stem + "/" + key, data=n, targets=edges, expectEdges=edges)
            if kind == "condition":
                for case, value in (("unset", {}), ("match", {n["varName"]: n["varValue"]})):
                    rows.append(dict(row, name=row["name"] + "/" + case, vars=value))
            else:
                if kind == "system_action":
                    require("system_action/" + n["actionType"] in catalog["legacy"], key)
                    row["events"] = [{"vibrate": "pulse", "signal_drop": "decrement",
                                      "signal_glitch": "signal.interference"}[n["actionType"]]]
                    row["expect"] = n["next"]
                rows.append(row)
    rows.append(dict(name="legacy-message", targets=["ok"], expect="ok",
                     events=["pulse", "提示"], data=dict(type="system_action",
                     actionType="vibrate", actionParam="提示", text="备用", next="ok")))
    rows.append(dict(name="visual-only", targets=["ok"], expect="ok",
                     events=["signal.interference"], data=dict(type="system_action",
                     actionType="signal_glitch", next="ok")))
    return rows


def original(file, name):
    src = (REVIEW / file).read_text(encoding="utf8")
    begin = src.index("function " + name + "(")
    return src[begin:src.index("\n}", begin)+2]


def compare(rows, dart, web):
    require(len(rows) == len(dart) == len(web), "result count")
    differences = []
    for row, actual, js in zip(rows, dart, web):
        name = row["name"]
        require(actual == js["result"], (name, actual, js["result"]))
        require(actual.get("error") == row.get("error"), (name, actual))
        for field, key in (("expect", "next"), ("expectEdges", "edges"), ("events", "events")):
            if field in row:
                require(actual.get(key) == row[field], (name, field, actual))
        if "edges" in js["old"]:
            require(js["old"]["edges"] == actual["edges"], (name, js["old"]))
        if "next" in js["old"] and js["old"]["next"] != actual["next"]:
            differences.append(name)
    print("Verified:", len(rows), Counter(r["data"]["type"] for r in rows))
    print("Current review condition differences:", len(differences), differences[:12])
    require(not differences, "review drift")


def main():
    catalog = read(PROTOCOL / "catalog.json")
    require(catalog["version"] == "1.1-draft" and not catalog["releaseEnabled"], "unexpected version")
    require(set(catalog["legacy"].values()) <= catalog["capabilities"].keys(), "legacy alias")
    rows = fixtures(catalog)
    flutter = shutil.which("flutter")
    dart = os.getenv("DART_EXE") or str(Path(flutter).parent / "cache/dart-sdk/bin/dart.exe")
    browser = os.getenv("BROWSER_EXE", r"C:\Program Files\Google\Chrome\Application\chrome.exe")
    payload = json.dumps(dict(catalog=catalog, rows=rows), ensure_ascii=True)
    with tempfile.TemporaryDirectory(prefix="story-check-") as folder:
        folder = Path(folder)
        data = folder / "samples.json"
        data.write_text(payload, encoding="ascii")
        dart_out = subprocess.check_output([dart, str(TOOLS / "probe.dart"), str(data)], timeout=45)
        scripts = [original("index.html", "storyLiteral"), original("index.html", "evalCondition"), original("graph.html", "getNodeOutEdges"),
                   (TOOLS / "probe.js").read_text(encoding="utf8")]
        html = folder / "test.html"
        scripts.append("document.body.textContent=encodeURIComponent(JSON.stringify(compareBrowser("
                       + "JSON.parse(" + json.dumps(payload).replace("<", r"\u003c") + "))));")
        html.write_text('<!doctype html><meta charset="utf-8"><body><script>' +
                        "\n".join(scripts) + "</script>", encoding="utf8")
        raw = subprocess.check_output([browser, "--headless", "--no-first-run",
            "--disable-background-networking", "--disable-extensions", "--disable-gpu",
            "--user-data-dir=" + str(folder / "profile"), "--dump-dom", html.as_uri()],
            timeout=60, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        from urllib.parse import unquote
        result = re.search(r"<body>([^<]+)</body>", raw.decode("utf8"))
        require(result, "Browser did not return results")
        compare(rows, json.loads(dart_out), json.loads(unquote(result[1])))


if __name__ == "__main__":
    main()
