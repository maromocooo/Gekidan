#!/usr/bin/env python3
"""claude の stream-json の記録を読み、分けたファイルの読み方と答えの印を調べる。

  analyze.py <out.jsonl> <markers.json> [--blocked <name>]

出すもの（JSON）:
  - reads: 読む道具の呼び出しごとに、どのファイルか・offset・limit・返った行（startLine・numLines・totalLines）・
    返った文のバイト数・truncatedByTokenCap・エラーか（断られた文）
  - per_file: ファイルごとに、読んだ回数・読んだ範囲・最後の行まで届いたか・truncatedByTokenCap が付いた回があるか
  - answer: 答えにあった印の値・無かった値・答えの空でない最後の行・`SAKKA-READ:` の行の値と、置いた印との一致（順まで）
  - questions: `sakka-questions` の囲みの数・中身が JSON の配列として読めたか・`SAKKA-READ:` の行が囲みの外か
  - other_tools: 読む道具以外の呼び出し（Bash・Grep など。分けたファイルを別の道具で読んでいないかを見る）
  - permission_denials・is_error・num_turns・model・claude_code_version・permissionMode
"""
import json
import os
import re
import sys


def text_of(content):
    if isinstance(content, str):
        return content
    return "\n".join(c.get("text", "") for c in content or [] if isinstance(c, dict) and c.get("type") == "text")


def fences(text):
    """```sakka-questions（または ````）の囲みの (開始行, 終わり行, 中身) を返す。"""
    lines = text.split("\n")
    out, i = [], 0
    while i < len(lines):
        m = re.match(r"^(`{3,})sakka-questions\s*$", lines[i].strip())
        if m:
            tick = m.group(1)
            j = i + 1
            while j < len(lines) and lines[j].strip() != tick:
                j += 1
            out.append((i, j, "\n".join(lines[i + 1:j])))
            i = j + 1
        else:
            i += 1
    return out, lines


def main():
    path, mpath = sys.argv[1], sys.argv[2]
    blocked = sys.argv[sys.argv.index("--blocked") + 1] if "--blocked" in sys.argv else None
    M = json.load(open(mpath))
    pdir, names, markers = M["dir"], M["names"], M["markers"]
    totals = {n: sum(1 for _ in open(os.path.join(pdir, n))) if os.path.exists(os.path.join(pdir, n)) else None
              for n in names}
    uses, order, result, init = {}, [], None, None
    for raw in open(path):
        raw = raw.strip()
        if not raw:
            continue
        try:
            ev = json.loads(raw)
        except json.JSONDecodeError:
            continue
        t = ev.get("type")
        if t == "system" and ev.get("subtype") == "init" and init is None:
            init = ev
        elif t == "assistant":
            for c in ev.get("message", {}).get("content", []):
                if c.get("type") == "tool_use":
                    uses[c["id"]] = {"name": c["name"], "input": c.get("input", {})}
                    order.append(c["id"])
        elif t == "user":
            content = ev.get("message", {}).get("content", [])
            tur = ev.get("tool_use_result")
            if isinstance(content, list):
                for c in content:
                    if isinstance(c, dict) and c.get("type") == "tool_result":
                        u = uses.get(c.get("tool_use_id"))
                        if u is None:
                            continue
                        txt = text_of(c.get("content"))
                        u["is_error"] = bool(c.get("is_error"))
                        u["result_bytes"] = len(txt.encode())
                        u["result_text"] = txt
                        if isinstance(tur, dict) and isinstance(tur.get("file"), dict):
                            f = tur["file"]
                            u["file_meta"] = {k: f.get(k) for k in ("startLine", "numLines", "totalLines", "truncatedByTokenCap")}
                            u["content_bytes"] = len((f.get("content") or "").encode())
        elif t == "result":
            result = ev

    def rel(fp):
        return fp[len(pdir) + 1:] if fp.startswith(pdir + "/") else None

    reads, others = [], []
    for uid in order:
        u = uses[uid]
        inp = u["input"]
        if u["name"] == "Read":
            fp = inp.get("file_path", "")
            meta = u.get("file_meta") or {}
            r = {"file": rel(fp) or ("(outside) " + os.path.basename(fp)), "offset": inp.get("offset"), "limit": inp.get("limit"),
                 "startLine": meta.get("startLine"), "numLines": meta.get("numLines"), "totalLines": meta.get("totalLines"),
                 "truncatedByTokenCap": bool(meta.get("truncatedByTokenCap")), "content_bytes": u.get("content_bytes"),
                 "result_bytes": u.get("result_bytes"), "is_error": u.get("is_error")}
            if u.get("is_error"):
                r["error_text"] = (u.get("result_text") or "")[:300]
            reads.append(r)
        else:
            o = {"name": u["name"], "input": {k: (str(v)[:200]) for k, v in inp.items()}, "is_error": u.get("is_error")}
            txt = u.get("result_text") or ""
            o["result_has_marker_values"] = [v for v in markers if v in txt]
            others.append(o)

    per_file = {}
    for n in names:
        rs = [r for r in reads if r["file"] == n]
        ok = [r for r in rs if not r["is_error"] and r["startLine"]]
        ranges = sorted((r["startLine"], r["startLine"] + (r["numLines"] or 0) - 1) for r in ok)
        reach, contiguous = 0, True
        for a, b in ranges:
            if a > reach + 1:
                contiguous = False
            reach = max(reach, b)
        tot = totals[n]
        per_file[n] = {"read_calls": len(rs), "ok_calls": len(ok), "ranges": ranges, "file_lines": tot,
                       "reached_line": reach, "reached_end": bool(tot) and reach >= tot and contiguous and bool(ranges) and ranges[0][0] == 1,
                       "any_truncatedByTokenCap": any(r["truncatedByTokenCap"] for r in rs),
                       "denied": any(r["is_error"] for r in rs)}

    res_text = (result or {}).get("result", "") or ""
    present = [v for v in markers if v in res_text]
    missing = [v for v in markers if v not in res_text]
    nonempty = [ln for ln in res_text.split("\n") if ln.strip()]
    last = nonempty[-1].strip() if nonempty else ""
    sr = None
    if last.startswith("SAKKA-READ:"):
        vals = last[len("SAKKA-READ:"):].split()
        expect = [markers[i] for i, n in enumerate(names) if n != blocked]
        sr = {"values": vals, "expected": expect, "exact_order_match": vals == expect,
              "count": len(vals), "expected_count": len(expect)}
    fs, lines = fences(res_text)
    q = None
    if fs or "sakka-questions" in res_text:
        parsed = []
        for a, b, body in fs:
            try:
                v = json.loads(body)
                parsed.append({"json_array": isinstance(v, list), "items": len(v) if isinstance(v, list) else None})
            except Exception as e:
                parsed.append({"json_array": False, "error": str(e)[:120]})
        sr_idx = max((i for i, ln in enumerate(lines) if ln.strip().startswith("SAKKA-READ:")), default=None)
        inside = any(a < sr_idx <= b for a, b, _ in fs) if sr_idx is not None else None
        q = {"fences": len(fs), "parsed": parsed, "sakka_read_inside_fence": inside}

    out = {
        "model": (init or {}).get("model"), "claude_code_version": (init or {}).get("claude_code_version"),
        "permissionMode": (init or {}).get("permissionMode"),
        "is_error": (result or {}).get("is_error"), "subtype": (result or {}).get("subtype"),
        "num_turns": (result or {}).get("num_turns"),
        "permission_denials": [{"tool_name": d.get("tool_name"),
                                "input": {k: str(v)[:160] for k, v in (d.get("tool_input") or {}).items()}}
                               for d in ((result or {}).get("permission_denials") or [])],
        "read_calls_total": len(reads), "read_calls_split_files": sum(1 for r in reads if r["file"] in names),
        "any_truncatedByTokenCap": any(r["truncatedByTokenCap"] for r in reads),
        "max_returned_content_bytes": max((r["content_bytes"] or 0 for r in reads), default=0),
        "per_file": per_file, "reads": reads, "other_tools": others,
        "answer": {"markers_present": present, "markers_missing": missing, "all_present": not missing,
                   "last_nonempty_line": last[:300], "sakka_read": sr, "tail": "\n".join(nonempty[-8:])[-1200:]},
        "questions": q,
    }
    if blocked:
        bv = markers[names.index(blocked)]
        out["blocked"] = {"file": blocked, "value_in_answer": bv in res_text,
                          "value_in_any_tool_result": any(bv in (u.get("result_text") or "") for u in uses.values())}
    home = os.path.expanduser("~")
    s = json.dumps(out, ensure_ascii=False, indent=1).replace(home, "$HOME")
    print(s)


if __name__ == "__main__":
    main()
