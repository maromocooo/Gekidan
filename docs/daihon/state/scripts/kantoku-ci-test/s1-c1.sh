#!/usr/bin/env bash
# daihon-check: kantoku-ci-test/s1-c1
# def-hash: sha256:30cd4d3a38ea58378ffb0755f76c8daf32bc2a9e08c430cc533c724e248f4d4f
# Kantoku の CI の設定に、ubuntu-latest の job で 3 つのクレートの cargo test を走らせる手順があるかを確かめる。
set -u

f="Kantoku/.github/workflows/ci.yml"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 手順（steps の「- 」で始まる塊）ごとに、属する job・その job の runs-on・
# cargo test の行・continue-on-error の有無を書き出す。
# 出力: STEP <job> <runs-on> <coe:0|1> <ttrue:0|1> <cargo test の行を連結したもの>
awk '
function flush() {
  if (in_step && has_test) {
    gsub(/\t/, " ", tests)
    printf "STEP\t%s\t%s\t%d\t%d\t%s\n", job, "", coe, ttrue, tests
  }
  in_step = 0; has_test = 0; coe = 0; ttrue = 0; tests = ""
}
{
  line = $0
  # 行頭の空白の数
  match(line, /^ */); ind = RLENGTH
  if (line ~ /^[^ #]/) { flush(); in_jobs = (line ~ /^jobs:/); job = ""; next }
  if (!in_jobs) next
  if (line ~ /^[ ]*$/ || line ~ /^[ ]*#/) next
  if (ind == 2 && line ~ /^  [A-Za-z0-9_-]+:/) {
    flush()
    job = line; sub(/^  /, "", job); sub(/:.*/, "", job)
    step_ind = -1
    next
  }
  if (job == "") next
  if (ind == 4 && line ~ /^    runs-on:/) {
    v = line; sub(/^    runs-on:[ ]*/, "", v); sub(/[ ]+#.*$/, "", v); gsub(/["\047]/, "", v)
    printf "RUNSON\t%s\t%s\n", job, v
  }
  if (line ~ /^[ ]*- / && (step_ind < 0 || ind == step_ind) && ind >= 6) {
    flush()
    in_step = 1; step_ind = ind
  } else if (in_step && ind <= 4) {
    flush()
  }
  if (in_step) {
    if (line ~ /continue-on-error[ ]*:/) coe = 1
    if (line ~ /cargo[ ]+(\+[^ ]+[ ]+)?test/) {
      has_test = 1
      tests = tests " " line
      if (line ~ /\|\|[ ]*true/) ttrue = 1
    }
  }
}
END { flush() }
' "${f}" > "${d}/steps.tsv"

ubuntu_jobs="$(awk -F'\t' '$1 == "RUNSON" && $3 == "ubuntu-latest" { print $2 }' "${d}/steps.tsv")"
if [ -z "${ubuntu_jobs}" ]; then
  echo "NG: runs-on: ubuntu-latest の job が無い"
  exit 1
fi

ok_job=""
reasons=""
for j in ${ubuntu_jobs}; do
  awk -F'\t' -v j="${j}" '$1 == "STEP" && $2 == j' "${d}/steps.tsv" > "${d}/job-${j}.tsv"
  if [ ! -s "${d}/job-${j}.tsv" ]; then
    reasons="${reasons} [${j}: cargo test を走らせる手順が無い]"
    continue
  fi
  bad=""
  if awk -F'\t' '$4 == 1 { found = 1 } END { exit !found }' "${d}/job-${j}.tsv"; then
    bad="${bad} continue-on-error がある;"
  fi
  if awk -F'\t' '$5 == 1 { found = 1 } END { exit !found }' "${d}/job-${j}.tsv"; then
    bad="${bad} cargo test の行に || true がある;"
  fi
  cut -f6 "${d}/job-${j}.tsv" > "${d}/tests-${j}.txt"
  for p in kantoku-cli kantoku-core kantoku-judge; do
    if ! grep -Eq -- "-p[ ]+${p}([^A-Za-z0-9_-]|$)" "${d}/tests-${j}.txt"; then
      bad="${bad} -p ${p} が無い;"
    fi
  done
  if [ -z "${bad}" ]; then
    ok_job="${j}"
    break
  fi
  reasons="${reasons} [${j}:${bad}]"
done

fail=0
if [ -z "${ok_job}" ]; then
  echo "NG: ubuntu-latest の job に条件を満たす cargo test の手順が無い:${reasons}"
  fail=1
fi
if grep -Eq '(^|[^A-Za-z0-9_])sudo([^A-Za-z0-9_]|$)' "${f}"; then
  echo "NG: ${f} に sudo がある"
  fail=1
fi
if grep -Eq '(^|[^A-Za-z0-9_])apt([^A-Za-z0-9_]|$)' "${f}"; then
  echo "NG: ${f} に apt がある"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: job ${ok_job} の cargo test に -p kantoku-cli・-p kantoku-core・-p kantoku-judge があり、continue-on-error・|| true・sudo・apt が無い"
exit 0
