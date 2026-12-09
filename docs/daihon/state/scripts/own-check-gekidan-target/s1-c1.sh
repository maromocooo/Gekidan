#!/usr/bin/env bash
# daihon-check: own-check-gekidan-target/s1-c1
# def-hash: sha256:a34a50707e5d14d62f395dfc183a2119863256803147c387b7f16daf2f807b83
# gekidan をビルドするチェックの行が、ビルドの前に CARGO_TARGET_DIR を
# リポジトリのルートの target でない自分用の場所に決めているかを読む。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

dir="docs/daihon/scenarios"
self="${dir}/own-check-gekidan-target.md"
if [ ! -d "${dir}" ]; then
  echo "NG: ${dir} が無い"
  exit 1
fi

grep -rnE 'build-gekidan\.sh|準備 G|準備 N' "${dir}" > "${d}/hits.txt"

# チェックの行だけ（このシナリオの詳細を除く）
: > "${d}/checks.txt"
while IFS= read -r l; do
  f="${l%%:*}"
  rest="${l#*:}"
  content="${rest#*:}"
  [ "${f}" = "${self}" ] && continue
  case "${content}" in
    "- [auto]"*|"- [manual"*) printf '%s\n' "${l}" >> "${d}/checks.txt" ;;
  esac
done < "${d}/hits.txt"

# 「CARGO_TARGET_DIR をルートの target でない場所に決めてから build-gekidan.sh を打つ」か
own_target_before_build() {
  local text="$1" before vals v
  case "${text}" in
    *"scripts/build-gekidan.sh"*) ;;
    *) return 1 ;;
  esac
  before="${text%%scripts/build-gekidan.sh*}"
  case "${before}" in
    *CARGO_TARGET_DIR=*) ;;
    *) return 1 ;;
  esac
  vals="$(printf '%s\n' "${before}" | grep -oE 'CARGO_TARGET_DIR=[^ ;`&|)]+' | sed 's/^CARGO_TARGET_DIR=//')"
  [ -n "${vals}" ] || return 1
  while IFS= read -r v; do
    v="${v//\"/}"
    v="${v//\'/}"
    case "${v}" in
      ""|target|./target|target/|./target/) return 1 ;;
      '$ROOT/target'|'${ROOT}/target'|'$ROOT/target/'|'${ROOT}/target/') return 1 ;;
      '$(pwd)/target'|'$(pwd)/target/'|'$PWD/target'|'${PWD}/target') return 1 ;;
    esac
  done <<EOF
${vals}
EOF
  return 0
}

n=0
ng=0
: > "${d}/callers.txt"
while IFS= read -r l; do
  f="${l%%:*}"
  rest="${l#*:}"
  ln="${rest%%:*}"
  content="${rest#*:}"
  op="${content%% → *}"
  builds=0
  case "${op}" in
    *"scripts/build-gekidan.sh"*|*"準備 G"*|*"準備 N"*) builds=1 ;;
  esac
  [ "${builds}" -eq 1 ] || continue
  n=$((n + 1))
  case "${op}" in
    *"scripts/build-gekidan.sh"*)
      # build-gekidan.sh を自分で打つ行（準備 G・準備 N を決める行を含む）
      if ! own_target_before_build "${op}"; then
        echo "NG: ${f}:${ln} は scripts/build-gekidan.sh を打つ前に CARGO_TARGET_DIR をルートの target でない自分用の場所に決めていない"
        ng=1
      fi
      ;;
    *)
      # 準備 G・準備 N を呼ぶ行
      for p in G N; do
        case "${op}" in
          *"準備 ${p}"*) printf '%s\t%s:%s\n' "${p}" "${f}" "${ln}" >> "${d}/callers.txt" ;;
        esac
      done
      case "${op}" in
        *自分用*|*CARGO_TARGET_DIR*) ;;
        *)
          echo "NG: ${f}:${ln} は準備を呼ぶが、自分用の置き場でビルドすることが書いていない"
          ng=1
          ;;
      esac
      ;;
  esac
done < "${d}/checks.txt"

if [ "${n}" -lt 1 ]; then
  echo "NG: gekidan をビルドするチェックの行が 1 つも無い"
  exit 1
fi

# 呼ばれた準備を決めた行が、その書き方になっているか
for p in G N; do
  grep -q "^${p}	" "${d}/callers.txt" || continue
  found=0
  while IFS= read -r l; do
    f="${l%%:*}"
    rest="${l#*:}"
    ln="${rest%%:*}"
    content="${rest#*:}"
    case "${content}" in
      *"「準備 ${p}」"*) ;;
      *) continue ;;
    esac
    found=1
    if ! own_target_before_build "${content}"; then
      echo "NG: 準備 ${p} を決めた行 ${f}:${ln} が CARGO_TARGET_DIR を自分用の場所に決めてからビルドする書き方になっていない"
      ng=1
    fi
  done < "${d}/checks.txt"
  if [ "${found}" -eq 0 ]; then
    echo "NG: 準備 ${p} を呼ぶ行があるが、準備 ${p} を決めた行が見つからない"
    ng=1
  fi
done

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: gekidan をビルドするチェックの行 ${n} 個が、どれも自分用の置き場でビルドする"
exit 0
