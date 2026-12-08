#!/usr/bin/env bash
# daihon-check: stuck-once-until-triaged/s3-c1
# def-hash: sha256:2b8011a647f72417be3a7cd5081ba9b8742350f501691ef568615d8f7df8f517
# 修正ループの詰まりは、仕分けていない見張りの「止まっている」の発見があっても止めない。
# 試験台の写し・偽の sample-cli・偽の開発役は、毎回新しい一時フォルダに作る。
set -u

root="$(pwd)"

kantoku_bin=""
if [ -x "${root}/Kantoku/target/release/kantoku" ]; then
  kantoku_bin="${root}/Kantoku/target/release/kantoku"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  kantoku_bin="${HOME}/Gekidan/.tools/bin/kantoku"
elif command -v kantoku >/dev/null 2>&1; then
  kantoku_bin="$(command -v kantoku)"
fi
if [ -z "${kantoku_bin}" ]; then
  echo "kantoku の実行ファイルが見つからないので、この環境では確かめられない"
  exit 77
fi
for tool in jq git; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "${tool} が無いので、この環境では確かめられない"
    exit 77
  fi
done

example=""
if [ -d "${root}/Daihon/examples/v2/daihon" ]; then
  example="${root}/Daihon/examples/v2"
elif [ -d "${HOME}/Gekidan/Daihon/examples/v2/daihon" ]; then
  example="${HOME}/Gekidan/Daihon/examples/v2"
fi
if [ -z "${example}" ]; then
  echo "試験台 Daihon/examples/v2 が見つからないので、この環境では確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

work="${d}/try-stuck-once-fix"
bin="${d}/stuck-once-bin"
mkdir -p "${bin}"

cp -R "${example}" "${work}" || { echo "NG: 試験台を写せない"; exit 1; }
cd "${work}" || { echo "NG: 写した試験台に入れない"; exit 1; }
git init -q \
  && git add -A \
  && git -c user.name=kantoku-check -c user.email=kantoku-check@example.invalid commit -qm base \
  || { echo "NG: 写した試験台を git に入れられない"; exit 1; }
mkdir -p .kantoku
printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 0}}' > .kantoku/notices.json

# s1-c1 と同じ偽の sample-cli
printf '#!/bin/sh\nexit 1\n' > "${bin}/sample-cli"
chmod +x "${bin}/sample-cli"

# 見張りを待たずに 2 回続けて（session-start に見張りの「止まっている」の発見が 1 つできる）
PATH="${bin}:${PATH}" "${kantoku_bin}" watch --root . --once --scenario session-start --force --no-model > "${d}/watch1.log" 2>&1
PATH="${bin}:${PATH}" "${kantoku_bin}" watch --root . --once --scenario session-start --force --no-model > "${d}/watch2.log" 2>&1

# 偽の開発役: 製品は何も変えず、要約と「原因: 台本」の行を出す
cat > "${bin}/worker.sh" <<'EOF'
#!/bin/sh
cat >/dev/null
echo 'KANTOKU_SUMMARY: s1-c1 の期待が試験台の sample-cli と食い違う'
echo 'KANTOKU_CAUSE: 台本（食い違うチェック: s1-c1）'
EOF

PATH="${bin}:${PATH}" "${kantoku_bin}" fix --root . --scenario session-start --yes --no-model --max-retries 3 \
  --worker "cmd:sh ${bin}/worker.sh" > "${d}/fix.log" 2>&1
fix_code=$?

fail=0

if ! grep -q '台本の側.*止め' "${d}/fix.log"; then
  echo "NG: kantoku fix が、開発役が台本の側の食い違いと報告したので止めたことを出さない（終了コード ${fix_code}）"
  fail=1
fi

last="$(grep -v '^[[:space:]]*$' "${d}/fix.log" | tail -n 1)"
case "${last}" in
  *"merge しない"*) ;;
  *)
    echo "NG: kantoku fix の最後の行が「merge しない」でない: ${last}"
    fail=1
    ;;
esac

found="$(jq -r 'select(.kind == "stuck" and .scenario == "session-start") | "\(.id) \(.from) \(has("kantoku_fix_stop"))"' daihon/state/findings/*.json 2>/dev/null)"
n_found="$(printf '%s\n' "${found}" | grep -c .)"
n_watcher_false="$(printf '%s\n' "${found}" | awk '$2 == "watcher" && $3 == "false"' | grep -c .)"
n_true="$(printf '%s\n' "${found}" | awk '$3 == "true"' | grep -c .)"
if [ "${n_found}" -ne 2 ] || [ "${n_watcher_false}" -ne 1 ] || [ "${n_true}" -ne 1 ]; then
  echo "NG: session-start の stuck の発見が「watcher で false」1 行と「true」1 行の 2 行でない: $(printf '%s' "${found}" | tr '\n' '|')"
  fail=1
fi

n_notice="$(jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl 2>/dev/null | wc -l | tr -d ' ')"
if [ "${n_notice}" != "2" ]; then
  echo "NG: 詰まりの知らせが 2 件でない: ${n_notice} 件"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- fix の出力 ---"
  cat "${d}/fix.log"
  exit 1
fi
echo "kantoku fix は台本の側と報告されて止め、最後は「merge しない」。stuck の発見は watcher/false と true の 2 つ、知らせは 2 件"
exit 0
