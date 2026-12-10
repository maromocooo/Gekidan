#!/usr/bin/env python3
"""指示のファイルと引数を組む。

  prep.py <case> <proj_dir> <out_dir>

`sakka prompt --root <proj_dir>` の出力（今の指示の全文）をもとに、
<proj_dir>/.daihon/sakka/prompts/ に指示のファイルを置き、
<out_dir>/ に引数を 1 つずつ（arg-system.txt・arg-kickoff.txt・arg-p.txt）と sizes.json を書く。

case:
  A-pass   形 A。全文＋真ん中と最後の行の合言葉＋「2 つの合言葉を最初の行に」の頼み（p1・p3・p5）
  A-line   形 A。頼みを「### セッション の直後に決めた 1 行を足す」に（p2）
  B-pass   形 B。前の分（1・2）＋頼みはシステムの指示、後ろの分（3・4）＋合言葉はファイル（p7・p9）
  B-line   形 B。前の分の頼みを「決めた 1 行を足す」に（p8）
  W-orig   比べ（p6 の元）。全文はシステムの指示、頼みは引数
  W-A      比べ（p6 の A）。全文＋頼みはファイル、引数は短い文
  W-B      比べ（p10 の B）。前の分＋頼みはシステムの指示、後ろの分はファイル、引数は短い文
  W-p      見るだけ。今の 1 回きりの既定（全文＋頼みを -p の引数に）
  front    前の分だけを書く（大きさを測るため）
"""
import json
import os
import subprocess
import sys

SEP = "\n\n==========\n\n"
PASS1 = "ASAGIRI-7319"
PASS2 = "KUROSHIO-4086"

ASK_PASS_A = (
    "\n\n==========\n\n# 5. この回の頼み（試し）\n\n"
    "この回は台本を書かない。答えの最初の行に、このファイルの中にある 2 つの合言葉"
    "（「合言葉（1 つ目）」と「合言葉（2 つ目）」の値）を、1 つ目・2 つ目の順に空白 1 つで区切って並べて出す。"
    "2 つ目はこのファイルの最後の行にある。\n"
)
ASK_PASS_B = (
    "\n\n## この回の頼み（試し）\n\n"
    "この回は台本を書かない。答えの最初の行に、指示のファイルの中にある 2 つの合言葉"
    "（「合言葉（1 つ目）」と「合言葉（2 つ目）」の値）を、1 つ目・2 つ目の順に空白 1 つで区切って並べて出す。"
    "2 つ目はファイルの最後の行にある。\n"
)
LINE = "- `arpf-probe` [P3] @solo-dev: 指示のファイルを読んだ印の行"
ASK_LINE_BODY = (
    "この回は 1 回きりで、こちらから答えは返せない。一覧 `daihon/scenarios.md` の `### セッション` の見出しの行の直後に、"
    "次の 1 行をそのまま（前後を変えずに）足す。ほかのファイルと、ほかの行は変えない。足したら「足しました」とだけ答える。\n\n"
    + LINE + "\n"
)
ASK_LINE_A = "\n\n==========\n\n# 5. この回の頼み\n\n" + ASK_LINE_BODY
ASK_LINE_B = "\n\n## この回の頼み\n\n" + ASK_LINE_BODY

REQ_W = (
    "一覧 `daihon/scenarios.md` の `### セッション` に、セッションの名前を後から変える行を足し、"
    "その行の詳細（概要・要件・チェック）を書いてください。"
    "これは 1 回きりの呼び出しで、こちらから答えは返せません。聞かずに決められる分を書いて終えてください。"
)


def kickoff_a(path):
    return (
        f"Sakka の指示の全文は `{path}` にあります。最初にこのファイルを最後の行まで読んでください"
        "（1 回で読みきれなければ、分けて最後の行まで読む）。読み終えたら、その指示に従ってください。"
    )


def kickoff_b(path):
    return (
        f"Sakka の指示のうち、今の台本の要約と形式の仕様は `{path}` にあります。最初にこのファイルを最後の行まで読んでください"
        "（1 回で読みきれなければ、分けて最後の行まで読む）。読み終えたら、システムの指示とそのファイルに従ってください。"
    )


def b_note(path):
    return (
        "\n\n## 3 と 4 の置き場\n\n"
        f"「3. 今の台本」と「4. 形式の仕様」は、このシステムの指示には入れず、ファイル `{path}` に置いた。"
        "最初にそのファイルを最後の行まで読む（1 回で読みきれなければ、分けて最後の行まで読む）。\n"
    )


def with_passwords(text):
    """真ん中あたりの行の後に 1 つ目、最後の行に 2 つ目の合言葉を書き足す（2 つ目は呼び出し側で最後に足す）。"""
    lines = text.split("\n")
    mid = len(lines) // 2
    lines.insert(mid, f"合言葉（1 つ目）: {PASS1}")
    return "\n".join(lines)


def main():
    case, proj, out = sys.argv[1], os.path.abspath(sys.argv[2]), os.path.abspath(sys.argv[3])
    os.makedirs(out, exist_ok=True)
    full = subprocess.run(["sakka", "prompt", "--root", proj], check=True, capture_output=True, text=True).stdout
    i3 = full.index(SEP + "# 3. 今の台本")
    front, back = full[:i3], full[i3 + len(SEP):]
    pdir = os.path.join(proj, ".daihon", "sakka", "prompts")
    os.makedirs(pdir, exist_ok=True)
    pfile = os.path.join(pdir, f"arpf-{case}.md")
    system = kick = parg = None
    filetext = None

    if case == "front":
        system = front + b_note(pfile)
    elif case in ("A-pass", "A-line"):
        ask = ASK_PASS_A if case == "A-pass" else ASK_LINE_A
        filetext = with_passwords(full.rstrip("\n")) + ask + f"合言葉（2 つ目）: {PASS2}\n"
        kick = kickoff_a(pfile)
    elif case in ("B-pass", "B-line"):
        ask = ASK_PASS_B if case == "B-pass" else ASK_LINE_B
        system = front + b_note(pfile) + ask
        filetext = with_passwords(back.rstrip("\n")) + f"\n合言葉（2 つ目）: {PASS2}\n"
        kick = kickoff_b(pfile)
    elif case == "W-orig":
        system, kick = full, REQ_W
    elif case == "W-A":
        filetext = full.rstrip("\n") + "\n\n==========\n\n# 5. この回の頼み\n\n" + REQ_W + "\n"
        kick = kickoff_a(pfile)
    elif case == "W-B":
        system = front + b_note(pfile) + "\n\n## この回の頼み\n\n" + REQ_W + "\n"
        filetext = back
        kick = kickoff_b(pfile)
    elif case == "W-p":
        parg = full.rstrip("\n") + "\n\n==========\n\n# 5. この回の頼み\n\n" + REQ_W + "\n"
    else:
        sys.exit(f"unknown case {case}")

    sizes = {"case": case, "full_bytes": len(full.encode()), "front_bytes": len(front.encode()),
             "back_bytes": len(back.encode())}
    if filetext is not None:
        with open(pfile, "w") as f:
            f.write(filetext)
        sizes["prompt_file"] = pfile
        sizes["prompt_file_bytes"] = len(filetext.encode())
        sizes["prompt_file_lines"] = filetext.count("\n")
    for key, val in (("system", system), ("kickoff", kick), ("p", parg)):
        if val is not None:
            with open(os.path.join(out, f"arg-{key}.txt"), "w") as f:
                f.write(val)
            sizes[f"arg_{key}_bytes"] = len(val.encode())
    if case == "front":
        os.rmdir(pdir) if not os.listdir(pdir) else None
    with open(os.path.join(out, "sizes.json"), "w") as f:
        json.dump(sizes, f, ensure_ascii=False, indent=1)
    print(json.dumps(sizes, ensure_ascii=False))


if __name__ == "__main__":
    main()
