#!/usr/bin/env bash
# daihon-check: dev-everywhere/s2-c1
# def-hash: sha256:b915c242a584e7c55ffb54208a24cd88fc8a832fa2fa39b9c070d26006d2b989
# 4 つのワークフローを作業中のフォルダのまま読み、on.push.branches と on.pull_request.branches を確かめる。
set -u

if ! command -v ruby >/dev/null 2>&1; then
  echo "ruby が無いので YAML を読めない"
  exit 77
fi

files=".github/workflows/quick-start.yml Daihon/.github/workflows/ci.yml Kantoku/.github/workflows/ci.yml Sakka/.github/workflows/ci.yml"
fail=0
for f in ${files}; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  ruby -ryaml -e '
    f = ARGV[0]
    begin
      doc = YAML.safe_load(File.read(f), permitted_classes: [], aliases: true)
    rescue => e
      puts "NG: " + f + " を YAML として読めない: " + e.message.lines.first.to_s.strip
      exit 1
    end
    unless doc.is_a?(Hash)
      puts "NG: " + f + " の中身が対応表ではない"
      exit 1
    end
    # YAML 1.1 では on: が true として読まれることがある
    on = doc.key?("on") ? doc["on"] : doc[true]
    unless on.is_a?(Hash)
      puts "NG: " + f + " の on: が push と pull_request の対応表になっていない（" + on.inspect + "）"
      exit 1
    end
    def to_list(v)
      v.is_a?(Array) ? v.map(&:to_s) : (v.nil? ? nil : [v.to_s])
    end
    ok = true
    push = on["push"]
    pb = push.is_a?(Hash) ? to_list(push["branches"]) : nil
    if pb.nil?
      puts "NG: " + f + " の on.push.branches が無い"
      ok = false
    else
      %w[dev main].each do |b|
        unless pb.include?(b)
          puts "NG: " + f + " の on.push.branches に " + b + " が無い（" + pb.inspect + "）"
          ok = false
        end
      end
      others = pb - %w[dev main]
      unless others.empty?
        puts "NG: " + f + " の on.push.branches にほかのブランチがある（" + others.inspect + "）"
        ok = false
      end
    end
    if on.key?("pull_request")
      pr = on["pull_request"]
      if pr.is_a?(Hash) && pr.key?("branches")
        prb = to_list(pr["branches"]) || []
        %w[dev main].each do |b|
          unless prb.include?(b)
            puts "NG: " + f + " の on.pull_request.branches に " + b + " が無い（" + prb.inspect + "）"
            ok = false
          end
        end
      end
    end
    exit(ok ? 0 : 1)
  ' "${f}" || fail=1
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "4 つとも push の branches が dev と main で、pull_request の branches も条件を満たす"
exit 0
