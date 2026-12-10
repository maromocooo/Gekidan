#!/usr/bin/env bash
# daihon-check: ci-catch-failure/s2-c1
# def-hash: sha256:295aaa98a867fa73b48455e861c6f273a8ca977a8695ad9bcdb1ab7c45415cdb
#
# 偽の cargo（引数と FAILED の行を出して 101 で終わる）を PATH の先頭に置き、
# Daihon・Sakka・Kantoku の ci.yml で cargo の出力を流しているステップを
# GitHub Actions と同じシェルの形で走らせ、どれも 0 でない終了コードで終わり、
# 出力に `::error` で始まる行があるかを確かめる。
set -u

root="$(pwd)"

if ! command -v ruby >/dev/null 2>&1 || ! ruby -ryaml -e '1' >/dev/null 2>&1; then
  echo "YAML を読むための ruby（yaml つき）が無いので、この環境では確かめられない" >&2
  exit 77
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

mkdir -p "${W}/fakebin" "${W}/steps"
cat > "${W}/fakebin/cargo" <<'EOF'
#!/bin/sh
echo "fake cargo $*"
echo "test result: FAILED. 0 passed; 1 failed"
exit 101
EOF
chmod +x "${W}/fakebin/cargo"

# ステップを取り出す。1 行に 1 つ: repo<TAB>job<TAB>kind(prep|target)<TAB>shell<TAB>file<TAB>name
list="${W}/steps.tsv"
if ! ruby -ryaml -e '
  out_dir = ARGV.shift
  n = 0
  ARGV.each do |repo|
    path = File.join(repo, ".github/workflows/ci.yml")
    unless File.file?(path)
      STDERR.puts "missing #{path}"
      exit 2
    end
    wf = YAML.load_file(path)
    wf_shell = ((wf["defaults"] || {})["run"] || {})["shell"]
    (wf["jobs"] || {}).each do |job_id, job|
      job_shell = ((job["defaults"] || {})["run"] || {})["shell"] || wf_shell
      pending = []  # 道具のファイルを書く準備のステップ（後ろに対象のステップがあるときだけ走らせる）
      (job["steps"] || []).each do |st|
        run = st["run"]
        next unless run.is_a?(String)
        shell = (st["shell"] || job_shell || "").to_s
        lines = run.lines.reject { |l| l.strip.start_with?("#") }
        pipes_cargo = lines.any? { |l| l =~ /\bcargo\b[^|]*\|(?!\|)/ }
        # 道具のファイル（.sh など）を $RUNNER_TEMP に書くステップ
        writes_tool = !pipes_cargo && lines.any? { |l| l =~ />>?\s*"?\$\{?RUNNER_TEMP\}?\/[^"\s]*\.(sh|bash)\b/ }
        next unless pipes_cargo || writes_tool
        name = (st["name"] || "(no name)").to_s.gsub(/[\t\n]/, " ")
        if writes_tool
          pending << [run, shell, name]
          next
        end
        (pending + [[run, shell, name, :target]]).each do |prun, pshell, pname, kind|
          n += 1
          f = File.join(out_dir, format("%03d.sh", n))
          File.write(f, prun)
          puts [repo, job_id, kind == :target ? "target" : "prep", pshell.empty? ? "-" : pshell, f, pname].join("\t")
        end
        pending = []
      end
    end
  end
' "${W}/steps" Daihon Sakka Kantoku > "${list}"; then
  echo "NG: ci.yml を読めなかった"
  exit 1
fi

total=0
bad=0
for repo in Daihon Sakka Kantoku; do
  rcount=0
  while IFS=$'\t' read -r r job kind shell file name; do
    [ "${r}" = "${repo}" ] || continue
    jt="${W}/run/${r}/${job}"
    mkdir -p "${jt}/tmp"
    : > "${jt}/env"; : > "${jt}/summary"; : > "${jt}/output"
    case "${shell}" in
      -)    cmd=(bash --noprofile --norc -e "${file}") ;;
      bash) cmd=(bash --noprofile --norc -eo pipefail "${file}") ;;
      sh)   cmd=(sh -e "${file}") ;;
      *'{0}'*)
        spec="${shell//\{0\}/${file}}"
        # shellcheck disable=SC2206
        cmd=(${spec}) ;;
      *)
        # shellcheck disable=SC2206
        cmd=(${shell} "${file}") ;;
    esac
    out="${W}/out-$(basename "${file}" .sh).log"
    (
      cd "${root}/${r}" || exit 99
      env RUNNER_TEMP="${jt}/tmp" GITHUB_ENV="${jt}/env" GITHUB_STEP_SUMMARY="${jt}/summary" \
        GITHUB_OUTPUT="${jt}/output" CARGO_TERM_COLOR=never PATH="${W}/fakebin:${PATH}" \
        "${cmd[@]}"
    ) > "${out}" 2>&1
    code=$?
    if [ "${kind}" = "prep" ]; then
      if [ "${code}" -ne 0 ]; then
        echo "NG: ${r} の ${job} の準備のステップ「${name}」が終了コード ${code} で落ちた"
        bad=$((bad + 1))
      fi
      continue
    fi
    total=$((total + 1))
    rcount=$((rcount + 1))
    has_err=no
    grep -q '^::error' "${out}" && has_err=yes
    echo "${r} / ${job} / ${name}: exit=${code} ::error=${has_err}"
    if [ "${code}" -eq 0 ]; then
      echo "NG: ${r} の「${name}」（${job}）が、cargo が 101 で落ちても終了コード 0 で終わった"
      bad=$((bad + 1))
    fi
    if [ "${has_err}" != yes ]; then
      echo "NG: ${r} の「${name}」（${job}）の出力に ::error で始まる行が無い"
      bad=$((bad + 1))
    fi
  done < "${list}"
  echo "${repo}: cargo の出力を流しているステップ ${rcount} 個"
done

echo "合計: ${total} 個"
if [ "${total}" -lt 7 ]; then
  echo "NG: cargo の出力を流しているステップが 3 つのファイルで合わせて ${total} 個しかない（7 つ以上のはず）"
  bad=$((bad + 1))
fi

[ "${bad}" -eq 0 ] || exit 1
exit 0
