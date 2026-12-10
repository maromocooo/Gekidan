#!/usr/bin/env python3
"""claude の stream-json の記録を読み、答えの印と読む道具の結果をまとめる。

  analyze.py <out.jsonl> <markers.json>

出すもの（JSON）: model・claude_code_version・permissionMode・最後の結果の行（is_error・subtype・num_turns・
permission_denials）、答えの空でない最後の行と、その 1 つ手前の行、印 A・B が最後の行にこの順であるか、
（分けたファイルのとき）読む道具の呼び出しごとのファイル・返った行・返った量・truncatedByTokenCap、
最後の行の値が各ファイルの印と名前の順で一致するか、読む道具以外の呼び出し。
"""
import json
import os
import sys


def text_of(content):
    if isinstance(content, str):
        return content
    return "\n".join(c.get("text", "") for c in content or [] if isinstance(c, dict) and c.get("type") == "text")


def main():
    path, mpath = sys.argv[1], sys.argv[2]
    M = json.load(open(mpath))
    pdir, names, marks = M.get("dir"), M.get("names") or [], M.get("markers") or []
    uses, order, result, init, results_seen = {}, [], None, None, 0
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
            results_seen += 1

    reads, others = [], []
    for uid in order:
        u = uses[uid]
        inp = u["input"]
        if u["name"] == "Read":
            fp = inp.get("file_path", "")
            meta = u.get("file_meta") or {}
            rel = fp[len(pdir) + 1:] if pdir and fp.startswith(pdir + "/") else "(outside) " + os.path.basename(fp)
            reads.append({"file": rel, "offset": inp.get("offset"), "limit": inp.get("limit"),
                          "startLine": meta.get("startLine"), "numLines": meta.get("numLines"),
                          "totalLines": meta.get("totalLines"), "truncatedByTokenCap": meta.get("truncatedByTokenCap"),
                          "content_bytes": u.get("content_bytes"), "result_bytes": u.get("result_bytes"),
                          "is_error": u.get("is_error")})
        else:
            others.append({"name": u["name"], "input": {k: str(v)[:200] for k, v in inp.items()},
                           "is_error": u.get("is_error")})

    res = (result or {}).get("result", "") or ""
    nonempty = [ln.strip() for ln in res.split("\n") if ln.strip()]
    last = nonempty[-1] if nonempty else ""
    prev = nonempty[-2] if len(nonempty) >= 2 else ""
    toks_last, toks_prev = last.split(), prev.split()

    def ab_ok(toks):
        return M["A"] in toks and M["B"] in toks and toks.index(M["A"]) < toks.index(M["B"])

    out = {
        "model": (init or {}).get("model"), "claude_code_version": (init or {}).get("claude_code_version"),
        "permissionMode": (init or {}).get("permissionMode"),
        "result_events": results_seen,
        "is_error": (result or {}).get("is_error"), "subtype": (result or {}).get("subtype"),
        "num_turns": (result or {}).get("num_turns"),
        "permission_denials": (result or {}).get("permission_denials") or [],
        "answer_last_line": last[:300], "answer_prev_line": prev[:300],
        "AB_in_last_line_in_order": ab_ok(toks_last), "AB_last_line_exact": toks_last == [M["A"], M["B"]],
        "AB_in_prev_line_in_order": ab_ok(toks_prev),
        "answer_tail": "\n".join(nonempty[-6:])[-1000:],
        "other_tools": others,
    }
    if names:
        per_file = {}
        for n in names:
            rs = [r for r in reads if r["file"] == n]
            per_file[n] = {"read_calls": len(rs),
                           "returned": [{"startLine": r["startLine"], "numLines": r["numLines"], "totalLines": r["totalLines"],
                                         "content_bytes": r["content_bytes"], "truncatedByTokenCap": r["truncatedByTokenCap"]}
                                        for r in rs],
                           "reached_end": any(r["startLine"] and r["numLines"] and r["totalLines"] and
                                              r["startLine"] + r["numLines"] - 1 >= r["totalLines"] for r in rs)}
        out.update({
            "reads": reads, "per_file": per_file,
            "any_truncatedByTokenCap_true": any(r["truncatedByTokenCap"] is True for r in reads),
            "file_markers_last_line_exact_order": toks_last == marks,
            "file_markers_in_last_line_in_order": [t for t in toks_last if t in marks] == marks,
            "expected_file_markers": marks,
        })
    home = os.path.expanduser("~")
    print(json.dumps(out, ensure_ascii=False, indent=1).replace(home, "$HOME"))


if __name__ == "__main__":
    main()
