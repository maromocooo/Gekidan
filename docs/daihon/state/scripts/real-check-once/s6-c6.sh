#!/usr/bin/env bash
# daihon-check: real-check-once/s6-c6
# def-hash: sha256:73b9be982e757491448a84d613417a71b71b9bc3584bcd99e27be84726229eb0
# 自動のチェック（s1-c2）と無い先行調査（s2-c2）への spike の補助行は形式エラーになり、
# daihon spec の 15.6 と Sakka の consult.md の「条件を受け入れて続行」に spike の補助行が書かれている。
set -u

root="${PWD}"
export PATH="${root}/.tools/bin:${root}/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

for t in daihon kantoku jq perl git sed awk grep; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "SKIP: ${t} が見つからない"
    exit 77
  fi
done
src="${root}/Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  echo "SKIP: Daihon/examples/v2 が無い"
  exit 77
fi
consult="${root}/Sakka/skills/sakka/reference/consult.md"
if [ ! -f "${consult}" ]; then
  echo "SKIP: Sakka/skills/sakka/reference/consult.md が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-realonce-done"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1

# s6-c5 までの下準備（s1-c1 を通してから、先行調査 notify-permission につなぐ）
git init -q && git add -A && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base || { echo "NG: 下準備（git）に失敗"; exit 1; }
daihon check done-notify s1-c1 --pass >/dev/null || { echo "NG: 下準備（daihon check done-notify s1-c1 --pass）に失敗"; exit 1; }
perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md || { echo "NG: 下準備（perl）に失敗"; exit 1; }
kantoku manual --root . > manual.txt 2>&1 || true
daihon view --out page.html >/dev/null 2>&1 || true

# このチェックの操作
md="daihon/scenarios/done-notify.md"
perl -0pi -e 's/(s1-c2: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/; s/(s2-c2: 実機で .*\n  - covers: r1\n)/$1  - spike: no-such-spike\n/' "${md}" || { echo "NG: perl に失敗"; exit 1; }
grep -q -- '- spike: no-such-spike' "${md}" || { echo "NG: 下準備で s2-c2 に spike の補助行を入れられなかった"; exit 1; }
daihon validate > validate.txt 2>&1
vcode=$?
daihon spec > spec.txt 2>&1
scode=$?

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1. daihon validate は終了コード 1
if [ "${vcode}" -ne 1 ]; then
  ng "daihon validate の終了コードが ${vcode}（1 であるべき）"
fi

# チェック行から次のチェック行の手前までの行番号の範囲
range_of() {
  awk -v id="$1" '
    /^- \[/ { if (start && !end) end = NR - 1; if ($0 ~ ("\\] " id ": ")) start = NR }
    END { if (start && !end) end = NR; print start, end }
  ' "${md}"
}
# 指すエラーの行（done-notify.md の範囲内の行番号か、シナリオとチェックの id を含む）
errors_for() {
  id="$1"; set -- $(range_of "${id}"); s="$1"; e="$2"
  grep 'エラー' validate.txt | awk -v s="${s}" -v e="${e}" -v id="${id}" '
    {
      hit = 0
      if (match($0, /done-notify\.md:[0-9]+/)) {
        n = substr($0, RSTART, RLENGTH); sub(/.*:/, "", n); n += 0
        if (n >= s && n <= e) hit = 1
      }
      if (index($0, "done-notify") && index($0, id)) hit = 1
      if (hit) print
    }'
}

# 2. s1-c2（自動のチェックには書けない）を指すエラーが 1 件
e1="$(errors_for s1-c2)"
n1="$(printf '%s' "${e1}" | grep -c 'エラー')"
if [ "${n1}" -ne 1 ]; then
  ng "done-notify の s1-c2 を指すエラーが ${n1} 件（1 件であるべき）"
fi
if [ -n "${e1}" ] && ! printf '%s\n' "${e1}" | grep -Eq 'manual|auto|自動|人の確認|人が'; then
  ng "s1-c2 のエラーが、自動のチェックには spike を書けないことを指していない: ${e1}"
fi

# 3. s2-c2（無い先行調査）を指すエラーが 1 件
e2="$(errors_for s2-c2)"
n2="$(printf '%s' "${e2}" | grep -c 'エラー')"
if [ "${n2}" -ne 1 ]; then
  ng "done-notify の s2-c2 を指すエラーが ${n2} 件（1 件であるべき）"
fi
if [ -n "${e2}" ] && ! printf '%s\n' "${e2}" | grep -Eq 'no-such-spike|先行調査.*(無|な|存在)|(無|な|存在).*先行調査'; then
  ng "s2-c2 のエラーが、無い先行調査を指していない: ${e2}"
fi

# 4. daihon spec の 15.6 に spike の補助行の書き方と、定義のハッシュに入らないこと
if [ "${scode}" -ne 0 ]; then
  ng "daihon spec の終了コードが ${scode}"
fi
awk '
  /^### 15\.6/ { insec = 1; print; next }
  insec && /^##/ { insec = 0 }
  insec { print }
' spec.txt > spec-15-6.txt
if [ ! -s spec-15-6.txt ]; then
  ng "daihon spec に 15.6 が無い"
else
  grep -Eq -- '- spike: ?<|- spike: [a-z]' spec-15-6.txt || ng "daihon spec の 15.6 に spike の補助行の書き方（- spike: …）が無い"
  grep -q 'ハッシュ' spec-15-6.txt && grep 'ハッシュ' spec-15-6.txt | grep -Eq '入らない|入れない|含めない|含まない|含まれない|使わない|影響しない|変わらない' \
    || ng "daihon spec の 15.6 に、spike の補助行が定義のハッシュに入らないことが書かれていない"
fi

# 5. consult.md の「条件を受け入れて続行」に、条件を確かめる人の確認へ spike の補助行を書くこと
awk '
  /^#/ { insec = 0 }
  /条件を受け入れて続行/ { print; if ($0 ~ /^#/) insec = 1; next }
  insec { print }
' "${consult}" > consult-accept.txt
if [ ! -s consult-accept.txt ]; then
  ng "consult.md に「条件を受け入れて続行」が無い"
elif ! grep 'spike' consult-accept.txt | grep -Eq '人の確認|manual|土台|チェック'; then
  if ! { grep -q 'spike' consult-accept.txt && grep -Eq '人の確認|manual|土台' consult-accept.txt; }; then
    ng "consult.md の「条件を受け入れて続行」に、条件を確かめる人の確認へ spike の補助行を書くことが無い"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- daihon validate（終了コード ${vcode}） ---"
  cat validate.txt
  echo "--- daihon spec の 15.6 の spike・ハッシュの行 ---"
  grep -E 'spike|ハッシュ|補助行' spec-15-6.txt
  echo "--- consult.md の「条件を受け入れて続行」 ---"
  cat consult-accept.txt
  exit 1
fi
echo "OK"
exit 0
