#!/usr/bin/env bash
# daihon-check: daemon-control/s2-c2
# def-hash: sha256:6420b3170be77288d454be4ae5d40e8d2c16769153088018f3633ffccd3ef4c2
# 動いているデーモン（s1 の続き）に Daihon/examples/v2 を git にした一時リポジトリの
# 定期の見張り（1m・モデルなし）を載せ（s2-c1 の続き）、`sleep 130` のあと
# `kantoku status --json` で、最後に見張りが走った時刻がこの 2 分ほどの間にあり、
# 走らせたのがデーモン（last_run_by / last_tick_by / trigger = daemon）だと分かることを確かめる。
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
command -v node >/dev/null 2>&1 || skip "node が見つからない（JSON の時刻比較に使う）"
EXAMPLE="$ROOT/Daihon/examples/v2"
[ -d "$EXAMPLE" ] || skip "台本の例 $EXAMPLE がない（Daihon サブモジュールが取れていない）"

# Unix ソケットのパス長の上限（macOS は 104 バイト）に掛からないよう、短い /tmp を使う
WORK="$(mktemp -d /tmp/kd-s2c2.XXXXXX)" || skip "一時ディレクトリを作れない"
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
TREG="$(node -e 'console.log(Date.now())')"
kantoku watch --root "$REPO" --interval 1m --no-model >/dev/null 2>&1 \
  || fail "前提の kantoku watch --interval 1m が失敗した"

# このチェック: sleep 130 のあと status --json を見る
T0="$(node -e 'console.log(Date.now())')"
sleep 130
T1="$(node -e 'console.log(Date.now())')"

SJSON="$(kantoku status --root "$REPO" --json 2>/dev/null)"
SCODE=$?
printf '%s\n' "$SJSON"
[ "${SCODE}" -eq 0 ] || fail "kantoku status --json の終了コードが ${SCODE}（期待は 0）"

MSG="$(printf '%s' "$SJSON" | DPID="$DPID" T0="$T0" T1="$T1" TREG="$TREG" node -e '
  let s = "";
  process.stdin.on("data", d => s += d).on("end", () => {
    const bad = m => { console.log(m); process.exit(1); };
    let j;
    try { j = JSON.parse(s); } catch (e) { bad("status --json が JSON として読めない"); }
    const pid = Number(process.env.DPID);
    const t0 = Number(process.env.T0), t1 = Number(process.env.T1), treg = Number(process.env.TREG);
    // 「この 2 分ほどの間」: sleep の始まり（少し余裕を見て 5 秒前）から status を見た時刻まで
    const inWindow = iso => { const t = Date.parse(iso || ""); return !isNaN(t) && t >= t0 - 5000 && t <= t1 + 5000; };
    if (j.daemon_pid !== pid) bad("daemon_pid が " + j.daemon_pid + "（期待は " + pid + "）");
    const p = j.periodic || {};
    if (p.registered !== true) bad("periodic.registered が true でない");
    const w = (p.watches || []).find(x => x.owner === "daemon" && x.pid === pid && x.active === true);
    if (!w) bad("デーモン（pid " + pid + "）が持つ有効な定期の見張りがない");
    if (!inWindow(w.last_run_at)) bad("periodic の last_run_at がこの 2 分ほどの間にない: " + w.last_run_at);
    if (w.last_run_by !== "daemon") bad("periodic の last_run_by が daemon でない: " + w.last_run_by);
    const t = (j.targets || []).find(x => x.key === (w.key || "all"));
    if (!t) bad("targets に " + (w.key || "all") + " がない");
    if (!inWindow(t.last_tick_at)) bad("targets の last_tick_at がこの 2 分ほどの間にない: " + t.last_tick_at);
    if (t.last_tick_by !== "daemon") bad("targets の last_tick_by が daemon でない: " + t.last_tick_by);
    if (!(t.runs >= 1)) bad("targets の runs が 1 以上でない: " + t.runs);
    const r = t.last_report;
    if (!r) bad("last_report がない（見張りが走った記録がない）");
    if (r.trigger !== "daemon") bad("last_report.trigger が daemon でない: " + r.trigger);
    // 登録直後にデーモンが 1 回目を通しで走らせ、以降の 1 分ごとの見張りは台本が変わっていなければ
    // skipped_unchanged になる。通しの実行（last_report）は登録の後であればよい
    const fin = Date.parse(r.finished_at || "");
    if (isNaN(fin) || fin < treg - 5000 || fin > t1 + 5000) bad("last_report.finished_at が登録の後でない: " + r.finished_at);
    console.log("last_run_at " + w.last_run_at + "（by " + w.last_run_by + "、" + w.last_run_outcome + "）、runs " + t.runs +
      "、last_report.trigger " + r.trigger + "、daemon pid " + pid);
  });')" || fail "$MSG"

echo "ok: 最後の見張りはこの 2 分ほどの間にデーモンが走らせた（${MSG}）"
exit 0
