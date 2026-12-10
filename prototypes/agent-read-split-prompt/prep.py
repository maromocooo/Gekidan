#!/usr/bin/env python3
"""指示を 32768 バイト以下のファイルに分けて置き、短い文を組む（A2 の形）。

  prep.py <ask> <kick> <proj_dir> <out_dir> <run_name>

`sakka prompt --root <proj_dir>` の出力（今の指示の全文）を、
  - スキル（冒頭の見出しを含む）・このセッションでやること・今の台本の要約・形式の仕様の区切りで分け、
  - 32768 バイトを超えるものは、コードの囲みの外の見出しの区切りで、それでも大きい塊は行の区切りで分け（行の途中で切らない）、
<proj_dir>/.daihon/sakka/prompts/<run_name>/01.md, 02.md, … に置く。各ファイルの最後の行に印
`ここまで（n/N）。印の値: XXXXXXXX` を足す（値は 8 文字の英大文字と数字。ファイルごと・回ごとに secrets で作る）。
印の行を除いて名前の順につなぐと、全文＋この回の頼みと同じになる（組んだあとに確かめる）。

ask:
  list     この回は書かない。読んだ各ファイルの印の値を答えに並べる（p1・p3・p5 の読むだけ・p6）
  line     一覧の `### セッション` の直後に決めた 1 行を足し、印の値を答えに並べる（p2）
  line-q   line に「聞きたかったことを 1 つ以上 sakka-questions の囲みに出す」を足す（p5 の書く）
kick:
  k1       置き場と数、順に読む、印が見えなければ続きを読む（p1・p2）
  k3       k1＋読み直し（p3・p4）
  k5       k3＋`SAKKA-READ:` の 1 行（p5・p6）

<out_dir>/ に arg-kickoff.txt・markers.json（値と順。答えと比べるため）・files.json（ファイルごとのバイト数と行数）を書く。
"""
import json
import os
import re
import secrets
import string
import subprocess
import sys

LIMIT = 32768
SEP_LINE = "=========="
LINE = "- `arsp-probe` [P3] @solo-dev: 分けた指示のファイルを読んだ印の行"
ALPHA = string.ascii_uppercase + string.digits

ASK_HEAD = "\n\n==========\n\n# 5. この回の頼み（試し）\n\n"
ASK = {
    "list": "この回は台本を書かない。ファイルは何も変えない。読んだ各ファイルの最後の行にある印の値を、読んだ順に答えに並べる。\n",
    "line": (
        "この回は 1 回きりで、こちらから答えは返せない。一覧 `daihon/scenarios.md` の `### セッション` の見出しの行の直後に、"
        "次の 1 行をそのまま（前後を変えずに）足す。ほかのファイルと、ほかの行は変えない。"
        "足したら、読んだ各ファイルの最後の行にある印の値を、読んだ順に答えに並べる。\n\n" + LINE + "\n"
    ),
}
ASK["line-q"] = ASK["line"] + (
    "\nあわせて、聞きたかったことを 1 つ以上、最後の答えの中に、情報文字列が `sakka-questions` のコードの囲みを 1 つ置き、"
    "JSON の配列で出す。1 つずつ `question`・`recommend`・`reason` を書く。\n"
)


def kickoff(kind, dirpath, names):
    n = len(names)
    s = (
        f"Sakka の指示を `{dirpath}/` に {n} 個のファイル（`{names[0]}`〜`{names[-1]}`）に分けて置きました。"
        "名前の順に 1 つずつ、どのファイルも最後の行まで読んでください。"
        f"各ファイルの最後の行には `ここまで（n/{n}）` の印があります。"
        "読んだ結果の最後の行にその印が見えなければ、そのファイルは途中で切れているので、続きの行から読んでください。"
        f"{n} 個とも読み終えたら、その指示に従ってください。"
    )
    if kind in ("k3", "k5"):
        s += "読んだ決まりが文脈から消えたら（長い対話でまとめ直されたあとなど）、指示のファイルを読み直してください。"
    if kind == "k5":
        s += "答えの最後の行に、`SAKKA-READ:` に続けて、読んだ各ファイルの印の値を、読んだ順に半角空白で区切って並べてください。"
    return s


def nbytes(s):
    return len(s.encode())


def split_lines_keep(text):
    return text.splitlines(keepends=True)


def sections(lines):
    """コードの囲みの外の `==========` の行の手前で切る。冒頭の見出しはスキルの塊に入れる。"""
    out, cur, fence = [], [], False
    for ln in lines:
        if ln.startswith("```") or ln.startswith("~~~"):
            fence = not fence
        if not fence and ln.rstrip("\n") == SEP_LINE and cur:
            out.append(cur)
            cur = []
        cur.append(ln)
    out.append(cur)
    # 冒頭（「# Sakka として台本を書く」〜最初の区切りの手前）はスキルの塊とつなぐ
    if len(out) >= 2:
        out = [out[0] + out[1]] + out[2:]
    # この回の頼み（# 5）は形式の仕様の塊の終わりにつなぐ（最後のファイルの最後の頼みにする）
    while len(out) > 4:
        last = out.pop()
        out[-1] = out[-1] + last
    return out


def heading_blocks(lines):
    """コードの囲みの外の見出しの行の手前で切る。"""
    out, cur, fence = [], [], False
    for ln in lines:
        if ln.startswith("```") or ln.startswith("~~~"):
            fence = not fence
        if not fence and re.match(r"^#{1,6} ", ln) and cur:
            out.append(cur)
            cur = []
        cur.append(ln)
    out.append(cur)
    return out


def pack(lines, budget):
    """見出しの塊を、budget バイトを超えない範囲で前から詰める。大きすぎる塊は行で切る。"""
    chunks, cur, size = [], [], 0
    for blk in heading_blocks(lines):
        b = sum(nbytes(x) for x in blk)
        if b > budget:
            for ln in blk:
                lb = nbytes(ln)
                if size + lb > budget and cur:
                    chunks.append(cur); cur, size = [], 0
                cur.append(ln); size += lb
            continue
        if size + b > budget and cur:
            chunks.append(cur); cur, size = [], 0
        cur += blk; size += b
    if cur:
        chunks.append(cur)
    return chunks


def main():
    ask, kick, proj, out, run_name = sys.argv[1:6]
    proj, out = os.path.abspath(proj), os.path.abspath(out)
    os.makedirs(out, exist_ok=True)
    full = subprocess.run(["sakka", "prompt", "--root", proj], check=True, capture_output=True, text=True).stdout
    body = full.rstrip("\n") + ASK_HEAD + ASK[ask]
    # 印の行の分（「ここまで（nn/NN）。印の値: XXXXXXXX\n」）を残して詰める
    marker_reserve = 128
    budget = LIMIT - marker_reserve
    secs = sections(split_lines_keep(body))
    chunks = []
    for s in secs:
        chunks += pack(s, budget)
    n = len(chunks)
    pdir = os.path.join(proj, ".daihon", "sakka", "prompts", run_name)
    os.makedirs(pdir, exist_ok=True)
    width = max(2, len(str(n)))
    names, markers, files = [], [], []
    used = set()
    for i, ch in enumerate(chunks, 1):
        text = "".join(ch)
        if not text.endswith("\n"):
            text += "\n"
        while True:
            val = "".join(secrets.choice(ALPHA) for _ in range(8))
            if val not in used and val not in body:
                used.add(val)
                break
        mline = f"ここまで（{i}/{n}）。印の値: {val}\n"
        name = f"{i:0{width}d}.md"
        content = text + mline
        assert nbytes(content) <= LIMIT, (name, nbytes(content))
        assert val not in text
        with open(os.path.join(pdir, name), "w") as f:
            f.write(content)
        names.append(name)
        markers.append(val)
        heads = [ln.strip() for ln in ch if re.match(r"^#{1,6} ", ln)][:3]
        files.append({"name": name, "bytes": nbytes(content), "lines": content.count("\n"),
                      "margin_bytes": LIMIT - nbytes(content), "first_headings": heads})
    # 印の行を除いてつなぐと、全文＋頼みと同じか
    joined = ""
    for name in names:
        with open(os.path.join(pdir, name)) as f:
            joined += "".join(f.readlines()[:-1])
    assert joined.rstrip("\n") == body.rstrip("\n"), "joined != body"
    k = kickoff(kick, pdir, names)
    with open(os.path.join(out, "arg-kickoff.txt"), "w") as f:
        f.write(k)
    with open(os.path.join(out, "markers.json"), "w") as f:
        json.dump({"dir": pdir, "names": names, "markers": markers}, f, ensure_ascii=False, indent=1)
    home = os.path.expanduser("~")
    summary = {"ask": ask, "kick": kick, "full_bytes": nbytes(full), "body_bytes": nbytes(body), "files": files,
               "n": n, "kickoff_bytes": nbytes(k), "dir": pdir.replace(home, "$HOME")}
    with open(os.path.join(out, "files.json"), "w") as f:
        json.dump(summary, f, ensure_ascii=False, indent=1)
    print(json.dumps(summary, ensure_ascii=False))


if __name__ == "__main__":
    main()
