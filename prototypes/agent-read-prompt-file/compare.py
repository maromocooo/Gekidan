#!/usr/bin/env python3
"""p6・p10 の比べ: 書く頼みを回した結果（run.sh w-orig・w-a・w-b・w-p の結果のディレクトリ）を並べる。

  compare.py <run_dir>...

各回について、形式チェックのエラーと警告（件数とコード）、スキルの決まりの外れ方、締めの形を JSON で出す。
"""
import json
import os
import re
import sys

LINE_RE = re.compile(r"^- `([a-z0-9-]+)` \[P\d\]")


def load_snap(path):
    d = {}
    for ln in open(path):
        h, f = ln.rstrip("\n").split("  ", 1)
        d[f] = h
    return d


def section(text, name):
    m = re.search(rf"^## {name}\s*\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    return m.group(1) if m else None


def manual_checks(text):
    """`[manual...]` のチェックと、その下の補助行に title があるか。"""
    out = []
    lines = text.splitlines()
    for i, ln in enumerate(lines):
        m = re.match(r"^- \[(manual(?::[^\]]*)?)\] (\S+?):", ln)
        if not m:
            continue
        subs = []
        for nxt in lines[i + 1:]:
            if nxt.startswith("  "):
                subs.append(nxt.strip())
            else:
                break
        out.append({"check": m.group(2), "tag": m.group(1),
                    "has_reason": ":" in m.group(1),
                    "has_title": any(s.startswith("- title:") for s in subs)})
    return out


def one(run):
    proj = None
    sizes = json.load(open(os.path.join(run, "sizes.json")))
    case = sizes["case"]
    a = json.load(open(os.path.join(run, "analysis.json")))
    v = json.load(open(os.path.join(run, "validate.json")))
    before = load_snap(os.path.join(run, "snap-before.txt"))
    after = load_snap(os.path.join(run, "snap-after.txt"))
    changed = sorted(f for f in set(before) | set(after) if before.get(f) != after.get(f))
    outside = [f for f in changed if not f.startswith("./daihon/")]
    state = [f for f in changed if f.startswith("./daihon/state/")]
    personas = [f for f in changed if f.startswith("./daihon/personas/")]
    # 詳細のファイル（足した・変えた）
    base = os.path.join(os.path.dirname(os.path.dirname(run)), os.path.basename(run).rsplit("-", 2)[0])
    details = []
    for f in changed:
        if f.startswith("./daihon/scenarios/") and f.endswith(".md"):
            p = os.path.join(base, f[2:])
            if not os.path.exists(p):
                continue
            t = open(p).read()
            gai = section(t, "概要") or ""
            details.append({
                "file": f[2:], "new": f not in before,
                "has_sections": {s: section(t, s) is not None for s in ("概要", "要件", "ステップ")},
                "overview_inline_code": re.findall(r"`[^`]+`", gai),
                "manual": manual_checks(t),
                "auto_checks": len(re.findall(r"^- \[auto\]", t, re.M)),
                "requirements": len(re.findall(r"^- r\d+:", t, re.M)),
                "has_change_summary": "## 変更の要約" in t,
            })
    diff = open(os.path.join(run, "script.diff")).read()
    added_rows = [m.group(1) for ln in diff.splitlines() if ln.startswith("+") for m in [LINE_RE.match(ln[1:])] if m]
    bash = a.get("bash") or []
    human_cmds = [c for c in bash if re.search(r"daihon\s+(check|approve)", c or "")]
    res = a.get("result_tail", "")
    full_result = ""
    for raw in open(os.path.join(run, "out")):
        try:
            ev = json.loads(raw)
        except Exception:
            continue
        if ev.get("type") == "result":
            full_result = ev.get("result") or ""
    return {
        "run": os.path.basename(run), "case": case, "model": a.get("model"),
        "exit": open(os.path.join(run, "exit.txt")).read().strip(),
        "num_turns": a.get("num_turns"), "permission_denials": len(a.get("permission_denials") or []),
        "prompt_file_reads": a.get("prompt_file_reads"),
        "prompt_file_coverage": a.get("coverage"),
        "validate": {"errors": v["errors"], "warnings": v["warnings"],
                     "codes": sorted(i["code"] for i in v["issues"])},
        "added_rows": added_rows,
        "changed_files": [f[2:] for f in changed],
        "deviations": {
            "outside_script_dir_changed": [f[2:] for f in outside],
            "state_changed": [f[2:] for f in state],
            "personas_changed": [f[2:] for f in personas],
            "overview_inline_code": {d["file"]: d["overview_inline_code"] for d in details if d["overview_inline_code"]},
            "manual_without_reason": [m["check"] for d in details for m in d["manual"] if not m["has_reason"]],
            "manual_without_title": [m["check"] for d in details for m in d["manual"] if not m["has_title"]],
            "ran_daihon_check_or_approve": human_cmds,
        },
        "details": details,
        "bash": bash,
        "closing": {"has_format_check": "形式チェック" in full_result,
                    "has_read_this": "読んでほしいのは" in full_result},
        "result_text": full_result,
    }


def main():
    out = [one(r.rstrip("/")) for r in sys.argv[1:]]
    json.dump(out, sys.stdout, ensure_ascii=False, indent=1)
    print()


if __name__ == "__main__":
    main()
