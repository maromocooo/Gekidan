#!/usr/bin/env bash
# daihon-check: inside-run-mark/s2-c3
# def-hash: sha256:ac1a2362cb17ed564c876b38ee023e751f00a7f4b71846184bf7b5c616eda8bd
# 順番待ちの口（--enqueue・--dequeue）は GEKIDAN_INSIDE_RUN があるときだけ断り、DAIHON_AGENT だけなら受け付ける

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が付いた環境なので確かめられない（${GEKIDAN_INSIDE_RUN}）"
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

if ! { cp -R Daihon/examples/v2 "${D}/w" && cd "${D}/w" && git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base; }; then
  echo "NG: 見本の写しと git の準備ができない"
  exit 1
fi

export PATH="${ROOT}/.tools/bin:${PATH}"

fail=0

out_a="$(DAIHON_AGENT=secretary-x kantoku fix --enqueue session-start 2>&1; echo "exit=$?")"
out_b="$(GEKIDAN_INSIDE_RUN=kantoku-fix kantoku fix --dequeue session-start 2>&1; echo "exit=$?")"
out_c="$(DAIHON_AGENT=secretary-x kantoku fix --dequeue session-start 2>&1; echo "exit=$?")"
out_d="$(DAIHON_AGENT=kantoku-developer GEKIDAN_INSIDE_RUN=kantoku-fix kantoku fix --enqueue session-start 2>&1; echo "exit=$?")"
out_q="$(kantoku fix --queue --json 2>&1)"

printf '%s\n' "--- (a)" "${out_a}" "--- (b)" "${out_b}" "--- (c)" "${out_c}" "--- (d)" "${out_d}" "--- queue" "${out_q}"

code_of() { printf '%s\n' "$1" | sed -n 's/^exit=\([0-9]*\)$/\1/p' | tail -n 1; }

ca="$(code_of "${out_a}")"
cb="$(code_of "${out_b}")"
cc="$(code_of "${out_c}")"
cd_="$(code_of "${out_d}")"

if [ "${ca}" != "0" ]; then echo "NG: (a) の終了コードが 0 でない（exit=${ca}）"; fail=1; fi
if [ "${cc}" != "0" ]; then echo "NG: (c) の終了コードが 0 でない（exit=${cc}）"; fail=1; fi
if [ -z "${cb}" ] || [ "${cb}" = "0" ]; then echo "NG: (b) の終了コードが 0 でない値でない（exit=${cb}）"; fail=1; fi
if [ -z "${cd_}" ] || [ "${cd_}" = "0" ]; then echo "NG: (d) の終了コードが 0 でない値でない（exit=${cd_}）"; fail=1; fi
if ! printf '%s\n' "${out_b}" | grep -q 'GEKIDAN_INSIDE_RUN'; then echo "NG: (b) の出力に GEKIDAN_INSIDE_RUN が無い"; fail=1; fi
if ! printf '%s\n' "${out_d}" | grep -q 'GEKIDAN_INSIDE_RUN'; then echo "NG: (d) の出力に GEKIDAN_INSIDE_RUN が無い"; fail=1; fi
if printf '%s\n' "${out_q}" | grep -q 'session-start'; then echo "NG: 最後の --queue --json に session-start の項目がある"; fail=1; fi
if [ -e daihon/state/fix-queue.json ]; then echo "NG: daihon/state/fix-queue.json がある"; fail=1; fi

exit "${fail}"
