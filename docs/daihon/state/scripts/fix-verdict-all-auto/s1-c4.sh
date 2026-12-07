#!/usr/bin/env bash
# daihon-check: fix-verdict-all-auto/s1-c4
# def-hash: sha256:1ac9e10ebc6e08bf3aa4da5f63051fea1829945880b220307e570b2a8419083c
# s1-c1 と同じ準備（見本の台本を一時フォルダに写して commit）で、session-handoff を名指しして
# モデルなし・開発役 touch fixed.txt の kantoku fix を 2 回（端末向けと --json）回す。
# 名指ししない session-start/s1-c3（モデル待ちになるだけ）が締めの一覧と unverified に出ず、
# needs_model にあること、session-handoff/s1-c1 は一覧と unverified に出ることを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
sample="${ROOT}/Daihon/examples/sample-project"
for c in kantoku git jq; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done
[ -d "${src}" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -x "${sample}/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; }

D="$(mktemp -d)"
E="$(mktemp -d)"
trap 'rm -rf "${D}" "${E}"' EXIT

prepare() {
  # $1: 準備を作るフォルダ
  cp -R "${src}" "$1/w" || return 1
  ( cd "$1/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) || return 1
}

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1 回目: 端末向けの出力
prepare "${D}" || { echo "NG: 1 回目の準備に失敗した"; exit 1; }
outf="${D}/out.txt"
( cd "${D}/w" && SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${outf}" )
echo "exit(1 回目)=$?"
cat "${outf}"

cnt="$(grep -c 'session-start/s1-c3' "${outf}")"
echo "grep -c: ${cnt}"
[ "${cnt}" = "0" ] || ng "grep -c 'session-start/s1-c3' の出力が 0 でない: ${cnt}"

# 判定の行（「判定:」で始まる最後の行）より前の、「確かめられなかった」を含む見出しの下に session-handoff/s1-c1
verdict_no="$(awk 'index($0, "判定:") == 1 { n = NR } END { print n + 0 }' "${outf}")"
found="no"
if [ "${verdict_no}" -gt 1 ]; then
  found="$(head -n "$((verdict_no - 1))" "${outf}" | awk '
    index($0, "確かめられなかった") > 0 && index($0, "session-handoff/s1-c1") == 0 { h = 1; next }
    h && index($0, "session-handoff/s1-c1") > 0 { f = 1 }
    END { if (f) print "yes"; else print "no" }')"
fi
[ "${found}" = "yes" ] || ng "判定の行より前の「確かめられなかった」を含む見出しの下に session-handoff/s1-c1 を含む行がない"

# 2 回目: --json
prepare "${E}" || { echo "NG: 2 回目の準備に失敗した"; exit 1; }
outj="${E}/out.json"
( cd "${E}/w" && SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${outj}" )
echo "exit(2 回目)=$?"

j1="$(jq -r '.unverified[].check' "${outj}" 2>&1)"
echo "jq1: ${j1}"
printf '%s\n' "${j1}" | grep -F -x -q "session-handoff/s1-c1" \
  || ng "unverified[].check に session-handoff/s1-c1 の行がない: ${j1}"
if printf '%s\n' "${j1}" | grep -F -q "session-start/s1-c3"; then
  ng "unverified[].check に session-start/s1-c3 がある: $(printf '%s' "${j1}" | tr '\n' ' ')"
fi

j2="$(jq -c '.needs_model' "${outj}" 2>&1)"
echo "jq2: ${j2}"
case "${j2}" in
  *"session-start/s1-c3"*) ;;
  *) ng "needs_model に session-start/s1-c3 がない: ${j2}" ;;
esac

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: session-start/s1-c3 は締めの一覧と unverified に出ず needs_model にあり、session-handoff/s1-c1 は一覧と unverified に出た"
exit 0
