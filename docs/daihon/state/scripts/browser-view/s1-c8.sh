#!/usr/bin/env bash
# daihon-check: browser-view/s1-c8
# def-hash: sha256:cc9ee0edababd57f718b6008ba3ebd689eb2913df0c04e780aa56b159882f119
# 見本の台本ではじめてページを書き出し、「前回見たときからの変更」に比べる相手が無いと出て、
# 一覧に変更の印（追加・変更・見送った・戻した）の付いた行が無いことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからない" >&2
  exit 77
fi

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/try-view-c8.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2/." "${d}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${d}" || exit 1
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base \
  || { echo "NG: 写した見本を commit できない"; exit 1; }

if ! daihon view --out view.html >out.log 2>&1; then
  echo "NG: daihon view --out view.html が失敗した: $(tr '\n' ' ' < out.log)"
  exit 1
fi
sed -e 's/<[^>]*>/ /g' view.html > view.txt

fail=0

# 「前回見たときからの変更」の欄（見出しから「進み具合」まで）
changes="$(awk '/前回見たときからの変更/ {on=1} on && /進み具合/ {exit} on {print}' view.txt)"
if [ -z "${changes}" ]; then
  echo "NG: view.txt に「前回見たときからの変更」の欄が無い"
  fail=1
else
  if ! printf '%s\n' "${changes}" | grep -q 'はじめて'; then
    echo "NG: 「前回見たときからの変更」に、はじめて開いたことが出ない"
    fail=1
  fi
  if ! printf '%s\n' "${changes}" | grep -Eq '比べる相手が(ありません|無い|ない|ありませ)'; then
    echo "NG: 「前回見たときからの変更」に、比べる相手が無いことが出ない"
    fail=1
  fi
fi

# 一覧の行に付く変更の印（daihon-core の mark_tag と同じ形の span）
n="$(grep -Eo '<span class="tag t-(add|chg|dec)">(追加|変更|見送った|戻した)</span>' view.html | wc -l | tr -d ' ')"
if [ "${n}" != "0" ]; then
  echo "NG: 一覧に変更の印の付いた行が ${n} 個ある"
  fail=1
fi

# 文字にしたページでも、一覧の行の末尾に印の語が付いていない
# （一覧は見出し「シナリオ」から見出し「ペルソナ」の前まで）
list="$(awk '/^[[:space:]]*シナリオ[[:space:]]*$/ {on=1} on && /^[[:space:]]*ペルソナ[[:space:]]*$/ {exit} on {print}' view.txt)"
if ! printf '%s\n' "${list}" | grep -q 'session-start'; then
  echo "NG: view.txt にシナリオの一覧が見つからない"
  fail=1
fi
marked="$(printf '%s\n' "${list}" \
  | grep -E '(^|[[:space:]])(追加|変更|見送った|戻した)[[:space:]]*$' || true)"
if [ -n "${marked}" ]; then
  echo "NG: 一覧に変更の印の付いた行がある: $(printf '%s' "${marked}" | tr -s ' ' | head -1)"
  fail=1
fi

exit "${fail}"
