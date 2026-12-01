#!/usr/bin/env bash
# daihon-check: validate-script/s2-c2
# def-hash: sha256:32abcdec58a052606098701daa16e17eb2153591c5547ec9f60cb9059cc72fbb
# Re-run script for: a scenario with no persona must stop daihon validate
#
# Exit codes: 0 = passed, 77 = cannot run here, other = failed.
# Run from the repository root. Works in a temp dir and cleans up.
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v daihon >/dev/null 2>&1 || { echo "daihon not found" >&2; exit 77; }
command -v perl   >/dev/null 2>&1 || { echo "perl not found" >&2; exit 77; }

SRC="Daihon/examples/v2"
[ -d "$SRC" ] || SRC="$HOME/Gekidan/Daihon/examples/v2"
[ -f "$SRC/daihon/scenarios.md" ] || { echo "example v2 not found" >&2; exit 77; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c2.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT

WORK="$TMP/try-validate"
cp -R "$SRC" "$WORK" || exit 77
cd "$WORK" || exit 77

# Precondition: the example has session-start with @solo-dev
grep -q '`session-start`.* @solo-dev:' daihon/scenarios.md || { echo "precondition: session-start @solo-dev line missing" >&2; exit 1; }

perl -pi -e 's/ \@solo-dev:/:/ if /session-start/' daihon/scenarios.md

LINE="$(grep -n '^- `session-start`' daihon/scenarios.md | head -n1 | cut -d: -f1)"
[ -n "$LINE" ] || { echo "session-start list line not found after edit" >&2; exit 1; }
if grep -q '^- `session-start`.*@solo-dev' daihon/scenarios.md; then
  echo "edit did not remove persona" >&2; exit 1
fi

OUT="$(daihon validate 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

if [ "$CODE" -ne 1 ]; then
  echo "FAIL: expected exit code 1, got $CODE" >&2
  exit 1
fi

if ! printf '%s\n' "$OUT" | grep -E "^daihon/scenarios\.md:${LINE}: " | grep -q 'エラー'; then
  echo "FAIL: no error pointing to daihon/scenarios.md:${LINE} (session-start)" >&2
  exit 1
fi

if ! printf '%s\n' "$OUT" | grep -E "^daihon/scenarios\.md:${LINE}: " | grep -q 'session-start'; then
  echo "FAIL: error at line ${LINE} does not mention session-start" >&2
  exit 1
fi

echo "PASS: exit 1 with error at daihon/scenarios.md:${LINE} for session-start"
exit 0
