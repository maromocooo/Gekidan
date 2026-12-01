#!/usr/bin/env bash
# daihon-check: daemon-control/s2-c1
# def-hash: sha256:13ef9e000f2a8de6c2feeca1e342e1721fe007f7aa8168d3648811e8199ca903
# 動いているデーモン（s1 の続き）に、Daihon/examples/v2 を git にした一時リポジトリの
# 定期の見張りを `kantoku watch --interval 1m --no-model` で載せ、`kantoku status --json` に
# デーモンが引き受けた定期の見張り（間隔 1m・次に走る時刻）が出ることを確かめる。
# 台本の手順は $HOME/Gekidan/.tmp/try-daemon と try-daemon-repo を使うが、前の手順の残りに
# 左右されないよう、ここでは一時ディレクトリを使い、最後に見張りとデーモンを止めて片づける。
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
WORK="$(mktemp -d /tmp/kd-s2c1.XXXXXX)" || skip "一時ディレクトリを作れない"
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

# 台本の手順: 例の台本を git リポジトリにする
cp -R "$EXAMPLE" "$REPO" || fail "台本の例をコピーできない"
git -C "$REPO" init -q || fail "git init が失敗した"
git -C "$REPO" add -A || fail "git add が失敗した"
git -C "$REPO" -c user.name=kantoku-verify -c user.email=verify@example.invalid \
  -c commit.gpgsign=false commit -qm base || fail "git commit が失敗した"

# このチェック: 定期の見張りを載せる
WOUT="$(kantoku watch --root "$REPO" --interval 1m --no-model 2>&1)"
WCODE=$?
printf '%s\n' "$WOUT"
[ "${WCODE}" -eq 0 ] || fail "kantoku watch --interval 1m の終了コードが ${WCODE}（期待は 0）"
printf '%s\n' "$WOUT" | grep -q "デーモン（pid ${DPID}）が定期見張りを引き受けました" \
  || fail "watch の出力に「デーモン（pid ${DPID}）が定期見張りを引き受けました」がない"
printf '%s\n' "$WOUT" | grep -q "次に走る時刻:" || fail "watch の出力に「次に走る時刻」がない"

SJSON="$(kantoku status --root "$REPO" --json 2>/dev/null)"
SCODE=$?
printf '%s\n' "$SJSON"
[ "${SCODE}" -eq 0 ] || fail "kantoku status --json の終了コードが ${SCODE}（期待は 0）"

if command -v node >/dev/null 2>&1; then
  MSG="$(printf '%s' "$SJSON" | DPID="$DPID" node -e '
    let s = "";
    process.stdin.on("data", d => s += d).on("end", () => {
      const bad = m => { console.log(m); process.exit(1); };
      let j;
      try { j = JSON.parse(s); } catch (e) { bad("status --json が JSON として読めない"); }
      const pid = Number(process.env.DPID);
      const p = j.periodic || {};
      if (p.registered !== true) bad("periodic.registered が true でない");
      const ws = p.watches || [];
      const w = ws.find(x => x.owner === "daemon" && x.pid === pid && x.active === true);
      if (!w) bad("デーモン（pid " + pid + "）が持つ有効な定期の見張りがない");
      if (w.interval !== "1m" || w.interval_secs !== 60) bad("間隔が 1m / 60 秒でない: " + w.interval + " / " + w.interval_secs);
      if (w.no_model !== true) bad("no_model が true でない");
      const t = Date.parse(w.next_run_at || "");
      if (!w.next_run_at || isNaN(t)) bad("next_run_at が時刻として読めない: " + w.next_run_at);
      const now = Date.now();
      if (t < now - 120000 || t > now + 180000) bad("next_run_at が今から大きく外れている: " + w.next_run_at);
      if (j.daemon_pid !== pid) bad("daemon_pid が " + j.daemon_pid + "（期待は " + pid + "）");
      console.log("間隔 " + w.interval + "、次に走る時刻 " + w.next_run_at + "、引き受け手 daemon pid " + pid);
    });')" || fail "$MSG"
else
  printf '%s\n' "$SJSON" | grep -Eq '"registered"[[:space:]]*:[[:space:]]*true' || fail "periodic.registered が true でない"
  printf '%s\n' "$SJSON" | grep -Eq '"interval"[[:space:]]*:[[:space:]]*"1m"' || fail "間隔 1m が出ていない"
  printf '%s\n' "$SJSON" | grep -Eq '"owner"[[:space:]]*:[[:space:]]*"daemon"' || fail "引き受け手が daemon になっていない"
  printf '%s\n' "$SJSON" | grep -Eq '"next_run_at"[[:space:]]*:[[:space:]]*"[0-9]{4}-[0-9]{2}-[0-9]{2}T' || fail "next_run_at が出ていない"
  MSG="間隔 1m、次に走る時刻あり、引き受け手 daemon pid ${DPID}"
fi

# デーモンの側にも登録されている
kantoku daemon status --json 2>/dev/null | grep -qF "\"root\": \"${REPO}\"" \
  || fail "daemon status --json の watches にこのリポジトリが登録されていない"

echo "ok: 定期の見張りがデーモンに登録された（${MSG}）"
exit 0
