#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s1-c4
# def-hash: sha256:1dec4c41e49368a1f1460082d166bd23a77a3ad21f98981a722ce8555eb3659b
# 見本の原本と写し 3 か所の deadline が 8 行とも同じ 2090-01-01 以降の日付で、
# 3 つの差分で変わった行が spikes/ の下の deadline: の行だけであることを確かめる。
set -u
export LC_ALL=C

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

grep -n '^deadline:' \
  Daihon/examples/v2/daihon/spikes/*.md \
  Kantoku/crates/kantoku-cli/tests/fixtures/daihon-v2/daihon/spikes/*.md \
  Kantoku/crates/kantoku-core/tests/fixtures/daihon/v2-example/daihon/spikes/*.md \
  Sakka/tests/fixtures/example-v2/daihon/spikes/*.md > "${d}/grep.txt" 2>"${d}/grep.err"

n="$(grep -c '' "${d}/grep.txt")"
if [ "${n}" != "8" ]; then
  echo "NG: grep の出力が 8 行ではなく ${n} 行"
  fail=1
fi

sed -n 's/^[^:]*:[0-9][0-9]*:deadline:[[:space:]]*//p' "${d}/grep.txt" | sed 's/[[:space:]]*$//' | sort -u > "${d}/dates.txt"
nd="$(grep -c '' "${d}/dates.txt")"
if [ "${nd}" != "1" ]; then
  echo "NG: deadline の日付がそろっていない（${nd} 種類: $(tr '\n' ' ' < "${d}/dates.txt")）"
  fail=1
else
  date="$(cat "${d}/dates.txt")"
  if ! printf '%s\n' "${date}" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then
    echo "NG: deadline の値が日付の形でない: ${date}"
    fail=1
  elif [[ "${date}" < "2090-01-01" ]]; then
    echo "NG: deadline の日付 ${date} が 2090-01-01 より前"
    fail=1
  fi
fi

check_diff() {
  # $1: 名前, 残り: git の引数
  local name="$1"; shift
  local out="${d}/${name}.diff"
  if ! git "$@" > "${out}" 2>"${d}/${name}.err"; then
    echo "NG: ${name} の差分が取れない: $(head -n 1 "${d}/${name}.err")"
    fail=1
    return
  fi
  local bad
  bad="$(awk '
    /^diff --git / { file = $NF; inhunk = 0; next }
    /^@@/ { inhunk = 1; next }
    !inhunk { next }
    /^[+-]/ {
      line = substr($0, 2)
      if (file !~ /\/spikes\// || line !~ /^deadline:/) { print file " :: " $0; exit }
    }
  ' "${out}")"
  if [ -n "${bad}" ]; then
    echo "NG: ${name} の差分に spikes/ の deadline: 以外の変更がある: ${bad}"
    fail=1
  fi
}

check_diff Daihon -C Daihon diff bed8a4a -- examples/v2
check_diff Kantoku -C Kantoku diff 72cceec -- crates/kantoku-cli/tests/fixtures crates/kantoku-core/tests/fixtures
check_diff Sakka -C Sakka diff 6cd81b0 -- tests/fixtures

exit "${fail}"
