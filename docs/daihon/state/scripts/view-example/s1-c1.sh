#!/usr/bin/env bash
# daihon-check: view-example/s1-c1
# def-hash: sha256:630b2887557da6d697151ad2ff471e86a8cf3ebcf86ee2c243f838c66d3825bc
# 見本の写しを見張ったあと、scripts/view-example.sh を何も付けずに打つと、
# .quick-start/ の下に 1 枚の HTML が書き出され、その場所が出力に出ることを確かめる。
set -u

ROOT="$(pwd)"

for t in daihon kantoku sakka; do
  command -v "${t}" >/dev/null 2>&1 || { echo "PATH に ${t} がありません（この環境では実行できない）"; exit 77; }
done
command -v python3 >/dev/null 2>&1 || { echo "python3 がありません（この環境では実行できない）"; exit 77; }

mkdir -p "${ROOT}/.tmp"
W="$(mktemp -d "${ROOT}/.tmp/try-viewex.XXXXXX")" || exit 1
B="$(mktemp -d "${ROOT}/.tmp/try-viewex-target.XXXXXX")" || { rm -rf "${W}"; exit 1; }
trap 'rm -rf "${W}" "${B}"' EXIT

mkdir -p "${W}/Daihon/examples" \
  && cp -R scripts "${W}/" \
  && cp -R Daihon/examples/v2 Daihon/examples/sample-project "${W}/Daihon/examples/" \
  || { echo "写しに失敗しました"; exit 1; }

mkdir -p "${B}/release"
for t in daihon kantoku sakka; do
  ln -s "$(command -v "${t}")" "${B}/release/${t}"
done

CARGO_TARGET_DIR="${B}" "${W}/scripts/watch-example.sh" > "${W}/watch-out.txt" 2>&1
CARGO_TARGET_DIR="${B}" "${W}/scripts/view-example.sh" > "${W}/view-out.txt" 2>&1
code=$?
echo "exit=${code}"

fail=0

if [ "${code}" -ne 0 ]; then
  echo "NG: view-example.sh の終了コードが 0 ではありません: ${code}"
  sed 's/^/  view-out| /' "${W}/view-out.txt" | tail -n 20
  fail=1
fi

htmls=""
if [ -d "${W}/.quick-start" ]; then
  htmls="$(find "${W}/.quick-start" -name '*.html')"
fi
n=0
if [ -n "${htmls}" ]; then
  n="$(printf '%s\n' "${htmls}" | wc -l | tr -d ' ')"
fi
if [ "${n}" -ne 1 ]; then
  echo "NG: .quick-start の下の HTML がちょうど 1 つではありません: ${n} 個"
  fail=1
else
  html="${htmls}"
  grep -q 'session-start' "${html}" || { echo "NG: HTML に session-start がありません"; fail=1; }
  grep -q 'session-handoff' "${html}" || { echo "NG: HTML に session-handoff がありません"; fail=1; }
  rel="${html#"${W}/"}"
  case "${rel}" in
    .quick-start/*) ;;
    *) echo "NG: HTML の場所が .quick-start/ で始まりません: ${rel}"; fail=1 ;;
  esac
  if grep -qF -- "${rel}" "${W}/view-out.txt"; then
    echo "OK: view-out.txt に ${rel} を含む行があります"
  else
    echo "NG: view-out.txt に ${rel} を含む行がありません"
    fail=1
  fi
fi

tail_part="$(awk '/==> 見張りが止まったチェック:/ { buf = ""; on = 1 } on { buf = buf $0 "\n" } END { printf "%s", buf }' "${W}/watch-out.txt")"
if [ -z "${tail_part}" ]; then
  echo "NG: watch-out.txt に「==> 見張りが止まったチェック:」の行がありません"
  tail -n 20 "${W}/watch-out.txt" | sed 's/^/  watch-out| /'
  fail=1
elif printf '%s\n' "${tail_part}" | grep -qF 'scripts/view-example.sh'; then
  echo "OK: 見張りの最後の案内に scripts/view-example.sh があります"
else
  echo "NG: 見張りの最後の案内に scripts/view-example.sh を含む行がありません"
  printf '%s\n' "${tail_part}" | sed 's/^/  watch-out| /'
  fail=1
fi

exit "${fail}"
