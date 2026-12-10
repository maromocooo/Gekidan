#!/usr/bin/env python3
"""各回の結果のディレクトリから、合格条件の見どころを 1 回 1 行の JSON にまとめる。

  summarize.py <結果のディレクトリ>...
"""
import json
import os
import sys


def rd(p, default=""):
    try:
        return open(p).read()
    except OSError:
        return default


def main():
    for d in sys.argv[1:]:
        name = os.path.basename(d.rstrip("/"))
        row = {"run": name, "exit": rd(os.path.join(d, "exit.txt")).strip()}
        files = json.loads(rd(os.path.join(d, "files.json"), "{}") or "{}")
        row["files"] = [(f["name"], f["bytes"], f["lines"]) for f in files.get("files", [])]
        sizes = [int(l.split("\t")[1]) for l in rd(os.path.join(d, "argsizes.tsv")).splitlines() if l.strip()]
        row["max_arg_bytes"] = max(sizes) if sizes else None
        a = json.loads(rd(os.path.join(d, "analysis.json"), "{}") or "{}")
        if a:
            row.update({
                "is_error": a.get("is_error"), "denials": len(a.get("permission_denials") or []),
                "reads": a.get("read_calls_split_files"), "trunc": a.get("any_truncatedByTokenCap"),
                "max_ret": a.get("max_returned_content_bytes"),
                "all_end": all(p["reached_end"] for n, p in a["per_file"].items() if not p["denied"]),
                "calls_per_file": [p["read_calls"] for p in a["per_file"].values()],
                "all_markers": a["answer"]["all_present"], "missing": a["answer"]["markers_missing"],
                "sakka_read": (a["answer"]["sakka_read"] or {}).get("exact_order_match"),
                "questions": a.get("questions"),
                "other_tools": [o["name"] + ":" + o["input"].get("command", o["input"].get("pattern", o["input"].get("file_path", "")))[:80]
                                for o in a.get("other_tools", [])],
            })
            if "blocked" in a:
                row["blocked"] = a["blocked"]
        if os.path.exists(os.path.join(d, "snap-diff.txt")):
            row["snap_diff"] = rd(os.path.join(d, "snap-diff.txt")).strip().splitlines()[-1]
            diff = rd(os.path.join(d, "script.diff"))
            row["added_lines"] = [l for l in diff.splitlines() if l.startswith("+") and not l.startswith("+++")]
            row["removed_lines"] = [l for l in diff.splitlines() if l.startswith("-") and not l.startswith("---")]
        row["git_after_cleanup"] = rd(os.path.join(d, "git-status-after-cleanup.txt")).strip()
        row["daihon_dir_after"] = rd(os.path.join(d, "daihon-dir-after-cleanup.txt")).strip()
        if os.path.exists(os.path.join(d, "pty.json")):
            row["pty"] = json.loads(rd(os.path.join(d, "pty.json")))
        print(json.dumps(row, ensure_ascii=False))


if __name__ == "__main__":
    main()
