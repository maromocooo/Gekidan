#!/usr/bin/env bash
# daihon-check: daemon-control/s2-c3
# def-hash: sha256:0a8218ecac4b61b73778fc31e00103531ed832fc7cb6ee9aa41eb818f3801d14
# 動いているデーモン（s1 の続き）に Daihon/examples/v2 を git にした一時リポジトリの
# 定期の見張り（1m・モデルなし）を載せ（s2-c1 の続き）、`kantoku watch --root <repo> --stop` の
# あと `kantoku status --root <repo> --json` で、定期の見張りが登録されていない
# （periodic.registered = false、watches が空）と出ることを確かめる。
# 台本の手順は $HOME/Gekidan/.tmp/try-daemon と try-daemon-repo を使うが、前の手順の残りに
# 左右されないよう、ここでは一時ディレクトリを使い、最後にデーモンを止めて片づける。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

skip() { echo "skip: $1" >&2; exit 77; }
fail() { echo "failed: $1" >&2; exit 1; }

command -v kantoku >/dev/null 2>&1 || skip "kantoku コマンドが見つからない"
command -v git >/dev/null 2>&1 || skip "git が見つからない"
EXAMPLE="$ROOT/Daihon/examples/v2"
[ -d "$EXAMPLE" ] || skip "台本の例 $EXAMPLE がない（Daihon サブモジュールが取れていない）"

# Unix ソケットのパス長の上限（macOS は 104 バイト）に掛からないよう、短い /tmp を使う
WORK="$(mktemp -d /tmp/kd-s2c3.XXXXXX)" || skip "一時ディレクトリを作れない"
# macOS の /tmp は /private/tmp への symlink。kantoku は実パスで登録するので合わせる
WORK="$(cd "$WORK" && pwd -P)"

mkdir -p "${WORK}/state" "${WORK}/LaunchAgents"
export KANTOKU_STATE_DIR="${WORK}/state"
export KANTOKU_DB_PATH="${WORK}/kantoku.db"
# 本物の launchd の登録には触らない（plist は一時ディレクトリ、launchctl は呼ばない）
export KANTOKU_LAUNCH_AGENTS_DIR="${WORK}/LaunchAgents"
export KANTOKU_LAUNCHCTL=none
REPO="${WORK}/repo"

PIDS=""
cleanup() {
  kantoku watch --root "${REPO}" --stop >/dev/null 2>&1 || true
  kantoku daemon stop >/dev/null 2>&1 || true
  if [ -f "${WORK}/state/kantokud.pid" ]; then
    p="$(tr -dc '0-9' < "${WORK}/state/kantokud.pid")"
    [ -n "$p" ] && PIDS="${PIDS} $p"
  fi
  for p in ${PIDS} $(pgrep -f "daemon run .*${WORK}" 2>/dev/null); do
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "$p" 2>/dev/null || break
      sleep 0.3
    done
    kill "$p" 2>/dev/null || true
  done
  rm -rf "${WORK}"
}
trap cleanup EXIT

# 前提（s1）: デーモンを起動して pid を得る
kantoku daemon start >/dev/null 2>&1 || fail "前提の kantoku daemon start が失敗した"
DJSON="$(kantoku daemon status --json 2>/dev/null)" || fail "前提の daemon status --json の終了コードが 0 でない"
DPID="$(printf '%s\n' "$DJSON" | sed -nE 's/.*"pid"[[:space:]]*:[[:space:]]*([0-9]+).*/\1/p' | head -n1)"
[ -n "${DPID}" ] || fail "前提の daemon status --json に pid が出ていない"
PIDS="${PIDS} ${DPID}"

# 前提（s2-c1）: 例の台本を git リポジトリにして、定期の見張りを載せる
cp -R "$EXAMPLE" "$REPO" || fail "台本の例をコピーできない"
git -C "$REPO" init -q || fail "git init が失敗した"
git -C "$REPO" add -A || fail "git add が失敗した"
git -C "$REPO" -c user.name=kantoku-verify -c user.email=verify@example.invalid \
  -c commit.gpgsign=false commit -qm base || fail "git commit が失敗した"
kantoku watch --root "$REPO" --interval 1m --no-model >/dev/null 2>&1 \
  || fail "前提の kantoku watch --interval 1m が失敗した"
PRE="$(kantoku status --root "$REPO" --json 2>/dev/null)" || fail "前提の status --json が失敗した"
printf '%s\n' "$PRE" | tr -d '\n ' | grep -q '"registered":true' \
  || fail "前提: --stop の前に定期の見張りが登録されていない（比べる意味がない）"

# このチェック: 定期の見張りを外して、status --json を見る
WOUT="$(kantoku watch --root "$REPO" --stop 2>&1)"
WCODE=$?
printf '%s\n' "$WOUT"
[ "${WCODE}" -eq 0 ] || fail "kantoku watch --stop の終了コードが ${WCODE}（期待は 0）"

SJSON="$(kantoku status --root "$REPO" --json 2>/dev/null)"
SCODE=$?
printf '%s\n' "$SJSON"
[ "${SCODE}" -eq 0 ] || fail "kantoku status --json の終了コードが ${SCODE}（期待は 0）"

if command -v node >/dev/null 2>&1; then
  MSG="$(printf '%s' "$SJSON" | node -e '
    let s = "";
    process.stdin.on("data", d => s += d).on("end", () => {
      const bad = m => { console.log(m); process.exit(1); };
      let j;
      try { j = JSON.parse(s); } catch (e) { bad("status --json が JSON として読めない"); }
      const p = j.periodic;
      if (!p || typeof p !== "object") bad("status --json に periodic がない");
      if (p.registered !== false) bad("periodic.registered が false でない: " + p.registered);
      const ws = p.watches || [];
      if (ws.length !== 0) bad("periodic.watches が空でない: " + JSON.stringify(ws));
      console.log("periodic.registered=false、watches 0 件");
    });')" || fail "$MSG"
else
  FLAT="$(printf '%s' "$SJSON" | tr -d '\n ')"
  printf '%s' "$FLAT" | grep -q '"registered":false' || fail "periodic.registered が false でない"
  printf '%s' "$FLAT" | grep -q '"watches":\[\]' || fail "periodic.watches が空でない"
  MSG="periodic.registered=false、watches 0 件"
fi

# デーモンの側からも外れている
kantoku daemon status --json 2>/dev/null | grep -qF "\"root\": \"${REPO}\"" \
  && fail "daemon status --json の watches にまだこのリポジトリが残っている"

# 人向けの表示でも「登録されていません」と出る
kantoku status --root "$REPO" 2>/dev/null | grep -q "定期の見張り: 登録されていません" \
  || fail "kantoku status の表示に「定期の見張り: 登録されていません」がない"

echo "ok: 定期の見張りが登録されていないと出た（${MSG}）"
exit 0
