#!/usr/bin/env bash
# daihon-check: status-spike-decisions/s2-c2
# def-hash: sha256:28f61a78a2efa16626c2d212459ca07f4eee2366b2c917e37b4959787e934333
# 準備 P と選び終えた 2 つの発見を置いた写しを登録し、gekidan status の判断に notify-permission-b だけが残り、
# 写しの git status --porcelain が空であることを確かめる
set -u

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない" >&2
  exit 77
fi

ROOT="$(pwd)"

# 1. ビルド（gekidan-status の s2-c1 と同じく、置き場は自分用の .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
if [ ! -f scripts/build-gekidan.sh ]; then
  echo "NG: scripts/build-gekidan.sh が無い（入口をビルドできない）"
  exit 1
fi
build_out="$(scripts/build-gekidan.sh 2>&1; echo "exit=$?")"
build_exit="$(printf '%s\n' "${build_out}" | tail -n 1)"
if [ "${build_exit}" != "exit=0" ]; then
  printf '%s\n' "${build_out}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が ${build_exit} で終わった（exit=0 でない）"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: ${G} が実行できる形で無い"
  exit 1
fi
if [ ! -x "${ROOT}/.tools/bin/daihon" ]; then
  echo "NG: .tools/bin/daihon が無い（ビルドされていない）"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home"

# 2. 見本の写しと準備 P
cp -R "${ROOT}/Daihon/examples/v2" "${D}/a" || { echo "NG: 見本を写せない"; exit 1; }
S="${D}/a/daihon/spikes"
ST="${D}/a/daihon/state/spikes"
sed 's/^deadline:.*/deadline: 2000-01-01/' "${S}/global-hotkey.md" > "${D}/gh.md" \
  && mv "${D}/gh.md" "${S}/global-hotkey.md" || { echo "NG: global-hotkey.md の期限を書き換えられない"; exit 1; }
grep -q '^deadline: 2000-01-01$' "${S}/global-hotkey.md" || { echo "NG: global-hotkey.md の deadline 行が見つからない"; exit 1; }
sed 's/^id: notify-permission$/id: notify-permission-b/' "${S}/notify-permission.md" > "${S}/notify-permission-b.md" \
  || { echo "NG: notify-permission-b.md を作れない"; exit 1; }
grep -q '^id: notify-permission-b$' "${S}/notify-permission-b.md" || { echo "NG: notify-permission-b.md の id 行を書き換えられない"; exit 1; }
jq '.spike="notify-permission-b" | .result="no_go" | del(.conditions) | .criteria.p1="unmet"' \
  "${ST}/notify-permission.json" > "${ST}/notify-permission-b.json" \
  || { echo "NG: notify-permission-b.json を作れない"; exit 1; }

# 3. commit の前に、s1-c2 の (b) と同じ 2 つの発見を置く
fd="${D}/a/daihon/state/findings"
mkdir -p "${fd}"
cat > "${fd}/f-20261211-pick-1.json" <<'JSON'
{"daihon":2,"id":"f-20261211-pick-1","at":"2026-12-11T09:00:00+09:00","from":"human","kind":"other","summary":"続け方を選んだ","spike":"notify-permission","choice":"done-notify を見送る","spike_result":"2026-12-01T15:00:00+09:00"}
JSON
cat > "${fd}/f-20261211-pick-2.json" <<'JSON'
{"daihon":2,"id":"f-20261211-pick-2","at":"2026-12-11T09:01:00+09:00","from":"human","kind":"other","summary":"期限を延ばす","spike":"global-hotkey","choice":"期限を延ばす","spike_result":"deadline:2000-01-01"}
JSON

( cd "${D}/a" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

# 4. 登録と status
"${G}" project add "${D}/a" --name app-a > "${D}/add.txt" 2>&1 \
  || { echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" "${G}" status --json > "${D}/st.json" 2> "${D}/st.err"
code=$?
echo "exit=${code}"
porcelain="$(git -C "${D}/a" status --porcelain 2>&1)"
pcode=$?

fail=0
ng() { echo "NG: $1"; fail=1; }

J="${D}/st.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  echo "NG: gekidan status --json の出力が JSON として読めない（exit=${code}）: $(head -c 300 "${D}/st.err" | tr '\n' ' ')"
  exit 1
fi

JQ_DEF='def W: [.projects[]? | select(.name == "app-a") | .waiting[]?];'

jq -e '[.projects[]? | select(.name == "app-a")] | length > 0' "${J}" >/dev/null \
  || ng "projects に app-a が無い"

got="$(jq -c "${JQ_DEF} [W[] | select((.id // \"\") | tostring | startswith(\"spike:\")) | {id, kind}]" "${J}")"
want='[{"id":"spike:notify-permission-b","kind":"decision"}]'
if [ "${got}" != "${want}" ]; then
  ng "app-a の waiting の id が spike: で始まる要素が spike:notify-permission-b（kind=decision）の 1 つだけでない: ${got}"
fi

if [ "${pcode}" -ne 0 ]; then
  ng "git status --porcelain が失敗した（exit=${pcode}）: $(printf '%s' "${porcelain}" | head -c 300 | tr '\n' ' ')"
elif [ -n "${porcelain}" ]; then
  ng "git status --porcelain の出力が空でない: $(printf '%s' "${porcelain}" | head -c 300 | tr '\n' ' ')"
fi

exit "${fail}"
