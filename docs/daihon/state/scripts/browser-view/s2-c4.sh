#!/usr/bin/env bash
# daihon-check: browser-view/s2-c4
# def-hash: sha256:6e9a65f1c4b226fa5afea01a2013771dc6d8ebcaeab158dfc91a657794a6c3b3
#
# s1-c1 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html`）と、s2-c1・s2-c3・s2-c2 の操作を台本の定義どおりに踏んでから、
# s2-c4 の操作（台本ディレクトリの shasum を控え → `daihon view --out view4.html` → もう一度控えて diff → ls -A .daihon）を行う。
# 確かめること: diff が何も出さない（台本ディレクトリは変わらない）、.daihon の下に見た時点の記録がある。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for cmd in git daihon perl shasum diff find sed sort; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "この環境では実行できない: ${cmd} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "この環境では実行できない: Daihon/examples/v2 が無い" >&2
  exit 77
fi

d="$(mktemp -d)" || exit 77
trap 'rm -rf "${d}"' EXIT

D="${d}/try-view"
mkdir -p "${D}" && cp -R "${ROOT}/Daihon/examples/v2/." "${D}" || { echo "NG: 見本を一時ディレクトリに写せない"; exit 1; }
cd "${D}" || { echo "NG: 一時ディレクトリに入れない"; exit 1; }

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（s1-c1）
if ! { git init -q && ${G} add -A && ${G} commit -qm base && daihon view --out view.html >/dev/null && sed -e 's/<[^>]*>/ /g' view.html > view.txt; }; then
  echo "NG: 下ごしらえ（s1-c1 の git init・commit・daihon view --out view.html）に失敗した"
  exit 1
fi

# 下ごしらえ（s2-c1 の操作。commit はしない）
if ! { sleep 3 &&
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' >/dev/null &&
  daihon view --out view.html --visit-gap 2s >/dev/null &&
  sed -e 's/<[^>]*>/ /g' view.html > view.txt; }; then
  echo "NG: 下ごしらえ（s2-c1 の perl・daihon check・daihon view --visit-gap 2s）に失敗した"
  exit 1
fi

# 下ごしらえ（s2-c3 の操作）
if ! { daihon view --out view2.html --visit-gap 2s >/dev/null && sed -e 's/<[^>]*>/ /g' view2.html > view2.txt; }; then
  echo "NG: 下ごしらえ（s2-c3 の daihon view --out view2.html --visit-gap 2s）に失敗した"
  exit 1
fi

# 下ごしらえ（s2-c2 の操作）
if ! { sleep 3 &&
  daihon view --out view3.html --visit-gap 2s >/dev/null &&
  daihon view --since HEAD --out since.html >/dev/null &&
  sed -e 's/<[^>]*>/ /g' view3.html > view3.txt &&
  sed -e 's/<[^>]*>/ /g' since.html > since.txt; }; then
  echo "NG: 下ごしらえ（s2-c2 の daihon view --visit-gap 2s・daihon view --since HEAD）に失敗した"
  exit 1
fi

# s2-c4 の操作
if ! (cd daihon && find . -type f -exec shasum {} + | sort) > before.txt; then
  echo "NG: 台本ディレクトリの shasum（出す前）を取れない"
  exit 1
fi
if ! daihon view --out view4.html >/dev/null; then
  echo "NG: daihon view --out view4.html が失敗した"
  exit 1
fi
if ! (cd daihon && find . -type f -exec shasum {} + | sort) > after.txt; then
  echo "NG: 台本ディレクトリの shasum（出した後）を取れない"
  exit 1
fi
if [ ! -s before.txt ]; then
  echo "NG: 台本ディレクトリのファイルの shasum が 1 つも取れない"
  exit 1
fi

fail=0

diff_out="$(diff before.txt after.txt)"
diff_rc=$?
if [ "${diff_rc}" -ne 0 ] || [ -n "${diff_out}" ]; then
  echo "NG: ページを出す前後で台本ディレクトリが変わった（diff: $(printf '%s' "${diff_out}" | head -5 | tr '\n' ' ')）"
  fail=1
else
  echo "OK: diff が何も出さない（ページを出しても台本ディレクトリは変わらない）"
fi

if [ ! -d .daihon ]; then
  echo "NG: .daihon が無く、見た時点の記録が無い"
  fail=1
else
  ls_out="$(ls -A .daihon | tr '\n' ' ')"
  # 見た時点の記録: .gitignore とロックのファイルを除いた、中身のあるファイルが .daihon の下にある
  rec="$(find .daihon -type f -size +0c ! -name '.gitignore' ! -name '*.lock' -print | head -1)"
  if [ -z "${rec}" ]; then
    echo "NG: .daihon の下に見た時点の記録が無い（ls -A .daihon: ${ls_out}）"
    fail=1
  else
    echo "OK: .daihon の下に見た時点の記録がある（ls -A .daihon: ${ls_out}）"
  fi
fi

exit "${fail}"
