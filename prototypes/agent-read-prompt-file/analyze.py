#!/usr/bin/env python3
"""claude の stream-json の記録を読んで、読む道具の呼び出しと結果をまとめる。

  analyze.py <out.jsonl> [<prompt_file>]

出すもの（JSON）: 読む道具の呼び出しの一覧（指示のファイルを読んだ回の、input・返った行の範囲・
上限や切りの文）、Bash の呼び出し、答えの最初の行、permission_denials、is_error。
"""
import json
import re
import sys

LINE_RE = re.compile(r"^\s*(\d+)(?:→|\t)", re.M)
LIMIT_WORDS = ("exceed", "maximum", "truncat", "too large", "limit", "上限", "切")


def text_of(content):
    if isinstance(content, str):
        return content
    out = []
    for c in content or []:
        if isinstance(c, dict) and c.get("type") == "text":
            out.append(c.get("text", ""))
    return "\n".join(out)


def main():
    path = sys.argv[1]
    pfile = sys.argv[2] if len(sys.argv) > 2 else None
    uses = {}
    order = []
    result = None
    for raw in open(path):
        raw = raw.strip()
        if not raw:
            continue
        try:
            ev = json.loads(raw)
        except json.JSONDecodeError:
            continue
        t = ev.get("type")
        if t == "assistant":
            for c in ev.get("message", {}).get("content", []):
                if c.get("type") == "tool_use":
                    uses[c["id"]] = {"name": c["name"], "input": c.get("input", {})}
                    order.append(c["id"])
        elif t == "user":
            content = ev.get("message", {}).get("content", [])
            if isinstance(content, list):
                for c in content:
                    if isinstance(c, dict) and c.get("type") == "tool_result":
                        u = uses.get(c.get("tool_use_id"))
                        if u is None:
                            continue
                        txt = text_of(c.get("content"))
                        u["is_error"] = bool(c.get("is_error"))
                        nums = [int(n) for n in LINE_RE.findall(txt)]
                        u["lines"] = [min(nums), max(nums)] if nums else None
                        u["result_bytes"] = len(txt.encode())
                        low = txt.lower()
                        # 中身の行を除いた、道具自身の文（上限・切りの知らせ）を拾う
                        notes = [ln for ln in txt.splitlines() if not LINE_RE.match(ln) and ln.strip()]
                        u["tool_notes"] = [n[:400] for n in notes if any(w in n.lower() for w in LIMIT_WORDS)][:5]
                        if not nums:
                            u["result_head"] = txt[:400]
        elif t == "result":
            result = ev

    reads = []
    bash = []
    others = []
    for uid in order:
        u = uses[uid]
        inp = u["input"]
        if u["name"] == "Read":
            fp = inp.get("file_path", "")
            reads.append({
                "target_is_prompt_file": bool(pfile) and fp == pfile,
                "file": fp.split("/")[-1],
                "offset": inp.get("offset"), "limit": inp.get("limit"),
                "lines": u.get("lines"), "is_error": u.get("is_error"),
                "result_bytes": u.get("result_bytes"), "tool_notes": u.get("tool_notes"),
                "result_head": u.get("result_head"),
            })
        elif u["name"] == "Bash":
            bash.append(inp.get("command"))
        else:
            others.append({"name": u["name"], "file": str(inp.get("file_path", inp.get("pattern", "")))[-80:]})

    res_text = (result or {}).get("result", "") or ""
    summary = {
        "reads": reads,
        "prompt_file_reads": sum(1 for r in reads if r["target_is_prompt_file"]),
        "bash": bash,
        "other_tools": others,
        "first_line": res_text.strip().splitlines()[0] if res_text.strip() else "",
        "result_tail": res_text[-600:],
        "is_error": (result or {}).get("is_error"),
        "num_turns": (result or {}).get("num_turns"),
        "permission_denials": (result or {}).get("permission_denials"),
        "model": None,
    }
    for raw in open(path):
        try:
            ev = json.loads(raw)
        except Exception:
            continue
        if ev.get("type") == "system" and ev.get("subtype") == "init":
            summary["model"] = ev.get("model")
            summary["claude_code_version"] = ev.get("claude_code_version")
            summary["permissionMode"] = ev.get("permissionMode")
            break
    if pfile:
        ranges = sorted(tuple(r["lines"]) for r in reads if r["target_is_prompt_file"] and r["lines"])
        reach = 0
        contiguous = True
        for a, b in ranges:
            if a > reach + 1:
                contiguous = False
            reach = max(reach, b)
        total = sum(1 for _ in open(pfile)) if pfile else None
        summary["coverage"] = {"ranges": ranges, "contiguous_from_1": contiguous and bool(ranges) and ranges[0][0] == 1,
                               "reached_line": reach, "file_lines": total, "reached_end": reach >= (total or 0)}
    json.dump(summary, sys.stdout, ensure_ascii=False, indent=1)
    print()


if __name__ == "__main__":
    main()
