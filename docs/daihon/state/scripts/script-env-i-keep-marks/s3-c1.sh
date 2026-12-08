#!/usr/bin/env bash
# daihon-check: script-env-i-keep-marks/s3-c1
# def-hash: sha256:a8e11887db2bb6802532a93ac869a0be7c7ac7b9ecf3f7e9e2c0f47333345018
# Kantoku/README.md と README.ja.md の、DAIHON_AGENT を外す書き方が作り直しになると書いた段落を確かめる。
set -uo pipefail

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 が無いので確かめられない"
  exit 77
fi
for f in Kantoku/README.md Kantoku/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

python3 -I - <<'PY'
import re
import sys

AG = "DAIHON_AGENT"
IR = "GEKIDAN_INSIDE_RUN"
ENVI = "en" + "v -" + "i"
AG_FORM = AG + '="${' + AG + '-}"'
IR_FORM = IR + '="${' + IR + '-}"'
EXECC = "ex" + "ec -" + "c"

def paragraphs(text):
    return [p for p in re.split(r"\n[ \t]*\n", text) if p.strip()]

def sentences_ja(p):
    return [s for s in re.split(r"。", p) if s.strip()]

def sentences_en(p):
    return [s for s in re.split(r"(?<=[.!?])\s+(?=[A-Z`])", p) if s.strip()]

def common(sents):
    ng = []
    if not any(ENVI in s and AG_FORM in s and IR_FORM in s for s in sents):
        ng.append(ENVI + " と " + AG_FORM + " と " + IR_FORM + " を含む文が無い")
    if not any("perl" in s and EXECC in s for s in sents):
        ng.append("perl と " + EXECC + " を含む文が無い")
    return ng

def check_ja(p):
    sents = sentences_ja(p)
    ng = common(sents)
    if not any(ENVI in s and "両方" in s and re.search(r"作り直しにな(りません|らない)", s) for s in sents):
        ng.append("2 つの印を両方渡す " + ENVI + " は作り直しにならないという文が無い")
    return ng

def check_en(p):
    sents = sentences_en(p)
    ng = common(sents)
    if not any(ENVI in s and re.search(r"\bboth\b", s) and "mark" in s
               and re.search(r"\b(not|never)\s+(be\s+)?rebuilt\b|isn't rebuilt", s) for s in sents):
        ng.append("both marks を渡す " + ENVI + " は rebuilt されないという英語の文が無い")
    return ng

def pick(path, is_ja, checker):
    text = open(path, encoding="utf-8").read()
    if is_ja:
        cands = [p for p in paragraphs(text) if AG in p and "外す" in p and "作り直し" in p]
    else:
        cands = [p for p in paragraphs(text) if AG in p and "rebuilt" in p and re.search(r"\bdrop", p)]
    if not cands:
        return ["DAIHON_AGENT を外す書き方が作り直しになると書いた段落が見つからない"]
    best = None
    for p in cands:
        ng = checker(p)
        if not ng:
            return []
        if best is None or len(ng) < len(best):
            best = ng
    return best

fails = []
for ng in pick("Kantoku/README.ja.md", True, check_ja):
    fails.append("README.ja.md の段落に、" + ng)
for ng in pick("Kantoku/README.md", False, check_en):
    fails.append("README.md の段落に、" + ng)

# README.md のコードブロックの外にひらがな・カタカナが無いこと
kana = re.compile("[ぁ-ゟ゠-ヿ]")
in_code = False
for no, line in enumerate(open("Kantoku/README.md", encoding="utf-8").read().split("\n"), 1):
    if re.match(r"^[ \t]*(```|~~~)", line):
        in_code = not in_code
        continue
    if not in_code and kana.search(line):
        fails.append("README.md の " + str(no) + " 行目（コードブロックの外）にひらがなかカタカナがある")
        break

if fails:
    for m in fails:
        print("NG: " + m)
    sys.exit(1)
print("ok: 両方の README の段落に必要な文があり、README.md のコードブロックの外にかなは無い")
PY
