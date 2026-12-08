#!/usr/bin/env bash
# daihon-check: linux-leftover-check/s3-c1
# def-hash: sha256:34a6f658753ec03543c2c92ee1dffa5fa777249f1c7a568a295b32720c4922b7
# Kantoku の CI で、ubuntu-latest の job の cargo test の手順が
# --no-fail-fast と 3 つの -p をそろえ、continue-on-error も || true も無いかを見る。
set -u

f="Kantoku/.github/workflows/ci.yml"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi
if ! command -v ruby >/dev/null 2>&1; then
  echo "ruby が無いので YAML を読めない（この環境では確かめられない）"
  exit 77
fi

ruby -ryaml -e '
path = ARGV[0]
begin
  doc = YAML.safe_load(File.read(path), aliases: true)
rescue => e
  puts "NG: #{path} を YAML として読めない: #{e.message}"
  exit 1
end
jobs = (doc.is_a?(Hash) && doc["jobs"].is_a?(Hash)) ? doc["jobs"] : {}
ubuntu = jobs.select do |_, j|
  next false unless j.is_a?(Hash)
  r = j["runs-on"]
  r == "ubuntu-latest" || (r.is_a?(Array) && r.include?("ubuntu-latest"))
end
if ubuntu.empty?
  puts "NG: runs-on: ubuntu-latest の job が無い"
  exit 1
end
reasons = []
found = false
ubuntu.each do |jname, j|
  steps = j["steps"].is_a?(Array) ? j["steps"] : []
  steps.each_with_index do |s, i|
    next unless s.is_a?(Hash) && s["run"].is_a?(String)
    lines = s["run"].lines.map(&:strip).reject { |l| l.start_with?("#") }
    # cargo test を起こす行（行頭、または ; & | ( ! if then time の後ろの cargo test）。
    # echo の文字列の中の「cargo test」は数えない。
    cmds = lines.select { |l| l =~ /(^|[;&|(!]|\b(if|then|time|exec)\s)\s*cargo(\s+\+\S+)?\s+test(\s|$)/ }
    next if cmds.empty?
    found = true
    label = "job #{jname} の手順 #{s["name"] || (i + 1)}"
    probs = []
    no_nff = cmds.reject { |c| c =~ /(^|\s)--no-fail-fast(\s|$)/ }
    probs << "cargo test のコマンドに --no-fail-fast が無い" unless no_nff.empty?
    %w[kantoku-cli kantoku-core kantoku-judge].each do |p|
      unless cmds.any? { |c| c =~ /(^|\s)-p\s+#{Regexp.escape(p)}(\s|$)/ }
        probs << "cargo test のコマンドに -p #{p} が無い"
      end
    end
    probs << "手順に continue-on-error がある" if s.key?("continue-on-error")
    probs << "cargo test の行に || true がある" if cmds.any? { |c| c =~ /\|\|\s*true/ }
    if probs.empty?
      puts "OK: #{label}: #{cmds.join(" / ")}"
      exit 0
    end
    reasons << "#{label}: #{probs.join("、")}"
  end
end
unless found
  puts "NG: ubuntu-latest の job に cargo test を走らせる手順が無い"
  exit 1
end
puts "NG: 条件を満たす cargo test の手順が無い（#{reasons.join(" ／ ")}）"
exit 1
' "${f}"
code=$?
exit "${code}"
