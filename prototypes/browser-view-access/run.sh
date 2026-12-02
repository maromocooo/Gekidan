#!/bin/bash
# browser-view-access の先行調査を再現する。
# リポジトリのルートで: bash prototypes/browser-view-access/run.sh
# ~/.ssh や sshd の設定は書き換えない。known_hosts は $HOME/Gekidan/.tmp/ の下に作る。
set -u

PORT=18787
FWD=18788
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$HOME/Gekidan/.tmp/browser-view-access"
KNOWN="$HOME/Gekidan/.tmp/browser-view-access-known-hosts"
mkdir -p "$TMP"

SERVER_PID=""
SSH_PID=""
cleanup() {
  [ -n "$SSH_PID" ] && kill "$SSH_PID" 2>/dev/null && wait "$SSH_PID" 2>/dev/null
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null && wait "$SERVER_PID" 2>/dev/null
  SSH_PID=""; SERVER_PID=""
}
trap cleanup EXIT INT TERM

result() { echo "RESULT $1 $2"; }

# --- p1: 127.0.0.1 だけで待ち受ける ---
python3 -I "$HERE/server.py" "$PORT" 2>"$TMP/server.log" &
SERVER_PID=$!
for _ in $(seq 1 50); do
  lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1 && break
  sleep 0.1
done
echo "== p1: lsof -nP -iTCP:$PORT -sTCP:LISTEN"
LSOF="$(lsof -nP -iTCP:$PORT -sTCP:LISTEN)"
echo "$LSOF"
LISTEN_LINES="$(echo "$LSOF" | tail -n +2 | grep -c LISTEN)"
if [ "$LISTEN_LINES" = "1" ] && echo "$LSOF" | grep -q "127.0.0.1:$PORT (LISTEN)" \
   && ! echo "$LSOF" | grep -qE "\*:$PORT|\[::\]:$PORT"; then
  result p1 met
else
  result p1 unmet
fi

# --- p2: 127.0.0.1 から読める ---
echo "== p2: curl http://127.0.0.1:$PORT/"
BODY2="$(curl -s --max-time 5 "http://127.0.0.1:$PORT/")"
echo "$BODY2"
if echo "$BODY2" | grep -q BVA-PROTOTYPE-OK; then result p2 met; else result p2 unmet; fi

# --- p3: 自分自身への ssh -L ごしに読める ---
echo "== p3: ssh -N -L $FWD:127.0.0.1:$PORT localhost"
ssh -N -L "$FWD:127.0.0.1:$PORT" \
  -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
  -o UserKnownHostsFile="$KNOWN" -o ExitOnForwardFailure=yes \
  localhost 2>"$TMP/ssh.log" &
SSH_PID=$!
UP=0
for _ in $(seq 1 50); do
  if ! kill -0 "$SSH_PID" 2>/dev/null; then break; fi
  if lsof -nP -iTCP:"$FWD" -sTCP:LISTEN -a -p "$SSH_PID" >/dev/null 2>&1; then UP=1; break; fi
  sleep 0.2
done
if [ "$UP" = "1" ]; then
  BODY3="$(curl -s --max-time 5 "http://127.0.0.1:$FWD/")"
  echo "$BODY3"
  if [ -n "$BODY3" ] && [ "$BODY3" = "$BODY2" ]; then result p3 met; else result p3 unmet; fi
else
  echo "ssh が転送を張れなかった（鍵なしでは通らない、など）:"
  sed 's/^/  /' "$TMP/ssh.log"
  result p3 untested
fi
[ -n "$SSH_PID" ] && kill "$SSH_PID" 2>/dev/null; wait "$SSH_PID" 2>/dev/null; SSH_PID=""

# --- p4: LAN の IP からは読めない ---
FAIL4=0; TRIED=0
for IF in $(ifconfig -l); do
  IP="$(ipconfig getifaddr "$IF" 2>/dev/null)" || continue
  [ -z "$IP" ] && continue
  case "$IP" in 127.*) continue;; esac
  TRIED=$((TRIED+1))
  echo "== p4: curl http://<$IF の IP>:$PORT/"
  BODY4="$(curl -s --max-time 5 "http://$IP:$PORT/")"; RC=$?
  echo "  curl exit=$RC body_bytes=${#BODY4}"
  if [ "$RC" != "7" ] || [ -n "$BODY4" ]; then FAIL4=1; fi
done
if [ "$TRIED" = "0" ]; then result p4 untested
elif [ "$FAIL4" = "0" ]; then result p4 met
else result p4 unmet; fi

# --- 後始末 ---
cleanup
sleep 0.3
echo "== 後始末: ポートの残り"
if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1 || lsof -nP -iTCP:"$FWD" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "ポートが残っている"; exit 1
else
  echo "$PORT と $FWD は空いた"
fi
