#!/usr/bin/env bash
# 起動の指定（--settings に渡す JSON）を作る。ユーザーの設定のファイルは書き換えない。
# 使い方: bash mkset.sh <mode> <proj> [added_dir...] > settings.json
#   mode = off | files | files+shell
#     off          … 何も足さない（{}）
#     files        … ファイルの道具の層だけ（--restricted と組で使う。設定は空）
#     files+shell  … それに Bash のサンドボックスを足す（ホームを閉じて、プロジェクト・足すフォルダ・READ_ALLOW の一覧だけ開け直す）
# 環境: READ_ALLOW（空白区切り。既定は Rust と道具の置き場。~ から書く）・NET_ALLOW（空白区切り。既定は空）
set -euo pipefail
MODE=${1:?mode}; PROJ=${2:?proj}; shift 2
READ_ALLOW=${READ_ALLOW-"~/.cargo ~/.rustup ~/Gekidan/.tools"}
NET_ALLOW=${NET_ALLOW-}
GIT_GLOBAL=${GIT_GLOBAL-/dev/null}   # git の全体の設定の代わり（空にすると env を足さない）
# macOS の mktemp はテンプレートなしだと TMPDIR を見ず _CS_DARWIN_USER_TEMP_DIR に作る。そこへの書き込みを開ける（空にすると開けない）
if [ -z "${TMP_WRITE+x}" ]; then
  TMP_WRITE=$( [ "$(uname)" = Darwin ] && getconf DARWIN_USER_TEMP_DIR 2>/dev/null || true )
fi

case "$MODE" in
  off|files) echo '{}'; exit 0;;
  files+shell) ;;
  *) echo "mode: off|files|files+shell" >&2; exit 2;;
esac

python3 - "$PROJ" "$READ_ALLOW" "$NET_ALLOW" "$GIT_GLOBAL" "$TMP_WRITE" "$@" <<'EOF'
import json, sys
proj, read_allow, net_allow, git_global, tmp_write, *added = sys.argv[1:]
allow_read = [proj] + added + read_allow.split()
s = {
  "sandbox": {
    "enabled": True,
    "failIfUnavailable": True,          # 使えなければ起こさない
    "allowUnsandboxedCommands": False,  # dangerouslyDisableSandbox の抜け道を閉じる
    "autoAllowBashIfSandboxed": True,   # 閉じた中のコマンドは確認なしで走る
    "filesystem": {
      "denyRead": ["~/"],               # ホームを閉じる
      "allowRead": allow_read,          # 決めた一覧だけ開け直す（狭いほうが勝つ）
      "allowWrite": [proj] + added + ([tmp_write] if tmp_write else []),
    },
    # 一覧の外は確認を出さずに断る（--permission-prompts none でも断られるが、こちらで決め打ちにする）
    "network": {"allowedDomains": net_allow.split(), "strictAllowlist": True},
  },
}
if git_global:
    # ホームを閉じると git は ~/.gitconfig を読めずに止まる（fatal）。全体の設定を読ませない
    # 全体の除外の既定（~/.config/git/ignore）も読めずに警告が出るので、空にする
    s["env"] = {"GIT_CONFIG_GLOBAL": git_global, "GIT_CONFIG_COUNT": "1",
                "GIT_CONFIG_KEY_0": "core.excludesFile", "GIT_CONFIG_VALUE_0": "/dev/null"}
print(json.dumps(s, ensure_ascii=False, indent=2))
EOF
