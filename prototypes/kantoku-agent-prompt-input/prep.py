#!/usr/bin/env python3
"""大きな頼みの文を組む（先行調査 kantoku-agent-prompt-input）。

  prep.py stdin <out_dir>                         p1: 文を <out_dir>/prompt.txt に書く（標準入力で渡す）
  prep.py split <out_dir> <proj_dir> <run_name>   p2: 同じ形の文を <proj_dir>/.kantoku/prompts/<run_name>/01.md… に分けて置き、
                                                  短い文を <out_dir>/arg-kickoff.txt に書く

文の形:
  1 行め      `印 A: XXXXXXXX`（回ごとに secrets で作る 8 文字）
  真ん中      ふくらませる行（ASCII の決まった形の行。文全体が 200000 バイトを超えるまで）
  最後の行    「答えの最後の行に、印 A の値とこの行の印 B の値を…並べる」頼みと `印 B: YYYYYYYY`

p2 の分け方と印の形は先行調査 agent-read-split-prompt と同じ: 1 つ 32768 バイト以下、行の途中で切らない、
各ファイルの最後の行に `ここまで（n/N）。印の値: ZZZZZZZZ`（回ごと・ファイルごとに違う値）を足す。
印の行を除いて名前の順につなぐと元の文と同じになることを確かめる。

<out_dir>/markers.json に印の値（A・B・ファイルごとの値と名前の順）、<out_dir>/files.json にバイト数を書く。
"""
import json
import os
import secrets
import string
import sys

LIMIT = 32768
MIN_TOTAL = 200_000
ALPHA = string.ascii_uppercase + string.digits


def nb(s):
    return len(s.encode())


def val(used):
    while True:
        v = "".join(secrets.choice(ALPHA) for _ in range(8))
        if v not in used:
            used.add(v)
            return v


def filler(i):
    # 印の値と同じ 8 文字の英大文字・数字の並びが偶然できないよう、小文字と記号だけで作る
    return (f"filler line {i:05d}: this line only makes the request larger; it carries no instruction. "
            f"lorem ipsum dolor sit amet, consectetur adipiscing elit -- row {i:05d} end.\n")


def build(used):
    a, b = val(used), val(used)
    head = f"印 A: {a}\n"
    tail = ("これが頼みの最後の行です。答えの最後の行に、1 行めの印 A の値と、この行の印 B の値を、この順に半角空白で区切って並べてください"
            f"（ほかの文字は付けない）。印 B: {b}\n")
    lines, i, size = [head], 1, nb(head) + nb(tail)
    while size <= MIN_TOTAL:
        ln = filler(i)
        lines.append(ln)
        size += nb(ln)
        i += 1
    lines.append(tail)
    text = "".join(lines)
    assert nb(text) > MIN_TOTAL
    assert text.count(a) == 1 and text.count(b) == 1
    return text, lines, a, b


def kickoff(pdir, names):
    n = len(names)
    return (
        f"頼みの文を `{pdir}/` に {n} 個のファイル（`{names[0]}`〜`{names[-1]}`）に分けて置きました。"
        "名前の順に 1 つずつ、どのファイルも最後の行まで読んでください。"
        f"各ファイルの最後の行には `ここまで（n/{n}）。印の値: …` の印があります。"
        "読んだ結果の最後の行にその印が見えなければ、そのファイルは途中で切れているので、続きの行から読んでください。"
        f"{n} 個とも読み終えたら、つないだ文の頼みに従ってください。"
        "ただし、答えの最後の行には、読んだ各ファイルの印の値を名前の順に半角空白で区切って並べてください（ほかの文字は付けない）。"
        "文の中の頼みで「最後の行」に並べるように言われたもの（印 A と印 B）は、その 1 つ手前の行に書いてください。"
    )


def main():
    mode, out = sys.argv[1], os.path.abspath(sys.argv[2])
    os.makedirs(out, exist_ok=True)
    used = set()
    text, lines, a, b = build(used)
    info = {"mode": mode, "text_bytes": nb(text), "text_lines": len(lines), "marker_A": a, "marker_B": b}
    if mode == "stdin":
        with open(os.path.join(out, "prompt.txt"), "w") as f:
            f.write(text)
        json.dump({"A": a, "B": b}, open(os.path.join(out, "markers.json"), "w"), indent=1)
        json.dump(info, open(os.path.join(out, "files.json"), "w"), ensure_ascii=False, indent=1)
        print(json.dumps(info, ensure_ascii=False))
        return
    assert mode == "split"
    proj, run_name = os.path.abspath(sys.argv[3]), sys.argv[4]
    budget = LIMIT - 128  # 印の行の分を残す
    chunks, cur, size = [], [], 0
    for ln in lines:
        if size + nb(ln) > budget and cur:
            chunks.append(cur)
            cur, size = [], 0
        cur.append(ln)
        size += nb(ln)
    chunks.append(cur)
    n = len(chunks)
    pdir = os.path.join(proj, ".kantoku", "prompts", run_name)
    os.makedirs(pdir, exist_ok=True)
    width = max(2, len(str(n)))
    names, marks, files = [], [], []
    for i, ch in enumerate(chunks, 1):
        body = "".join(ch)
        v = val(used)
        assert v not in text
        content = body + f"ここまで（{i}/{n}）。印の値: {v}\n"
        assert nb(content) <= LIMIT
        name = f"{i:0{width}d}.md"
        with open(os.path.join(pdir, name), "w") as f:
            f.write(content)
        names.append(name)
        marks.append(v)
        files.append({"name": name, "bytes": nb(content), "lines": content.count("\n")})
    joined = ""
    for name in names:
        with open(os.path.join(pdir, name)) as f:
            joined += "".join(f.readlines()[:-1])
    assert joined == text, "joined != text"
    k = kickoff(pdir, names)
    with open(os.path.join(out, "arg-kickoff.txt"), "w") as f:
        f.write(k)
    json.dump({"A": a, "B": b, "dir": pdir, "names": names, "markers": marks},
              open(os.path.join(out, "markers.json"), "w"), indent=1)
    home = os.path.expanduser("~")
    info.update({"n": n, "files": files, "kickoff_bytes": nb(k), "dir": pdir.replace(home, "$HOME")})
    json.dump(info, open(os.path.join(out, "files.json"), "w"), ensure_ascii=False, indent=1)
    print(json.dumps(info, ensure_ascii=False))


if __name__ == "__main__":
    main()
