#!/usr/bin/env python3
"""擬似端末の生の出力から、制御の並びを除いて読める文字だけを出す（だいたいの画面）。

  screen.py <raw>
"""
import re
import sys

raw = open(sys.argv[1], "rb").read().decode("utf-8", "replace")
# カーソルを右に動かす並びは空白に、他の CSI・OSC・単独の ESC の並びは消す
raw = re.sub(r"\x1b\[(\d*)C", lambda m: " " * int(m.group(1) or 1), raw)
raw = re.sub(r"\x1b\][^\x07\x1b]*(\x07|\x1b\\)", "", raw)
raw = re.sub(r"\x1b\[[0-9;?<>=]*[ -/]*[@-~]", " ", raw)
raw = re.sub(r"\x1b[()][0-9A-Za-z]|\x1b[=>78DEHMNOc]", "", raw)
raw = raw.replace("\r", "\n")
lines = [ln.rstrip() for ln in raw.split("\n")]
out = []
for ln in lines:
    if ln.strip() and (not out or out[-1] != ln):
        out.append(ln)
print("\n".join(out))
