#!/usr/bin/env bash
# daihon-check: sakka-agent-mark/s3-c1
# def-hash: sha256:4e10ef0329a5e6b95783eeba46def4bb6f9c94cba11c79f563e843e67cbc90a1
# Sakka の README（英語・日本語）の、SAKKA_PROMPT_FILE を含む行のある段落に
# DAIHON_AGENT・sakka-agent・daihon check・daihon approve があるかを確かめる。
set -u

ng=0
for f in Sakka/README.md Sakka/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    ng=1
    continue
  fi
  # 空行で区切られた段落のうち、SAKKA_PROMPT_FILE を含む段落を取り出す（区切りは NUL）
  paras="$(awk 'BEGIN{RS=""} index($0, "SAKKA_PROMPT_FILE") > 0 {printf "%s%c", $0, 0}' "${f}" | tr '\0' '\036')"
  if [ -z "${paras}" ]; then
    echo "NG: ${f} に SAKKA_PROMPT_FILE を含む段落が無い"
    ng=1
    continue
  fi
  # SAKKA_PROMPT_FILE を含む段落のどれか 1 つに 4 つとも揃っていればよい
  found=0
  missing_report=""
  IFS=$'\036'
  for p in ${paras}; do
    missing=""
    for w in "DAIHON_AGENT" "sakka-agent" "daihon check" "daihon approve"; do
      case "${p}" in
        *"${w}"*) ;;
        *) missing="${missing} ${w}," ;;
      esac
    done
    if [ -z "${missing}" ]; then
      found=1
      break
    fi
    missing_report="${missing}"
  done
  unset IFS
  if [ "${found}" -ne 1 ]; then
    echo "NG: ${f} の SAKKA_PROMPT_FILE を含む段落に次が無い:${missing_report%,}"
    ng=1
  fi
done

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: 2 つの README の SAKKA_PROMPT_FILE の段落に DAIHON_AGENT・sakka-agent・daihon check・daihon approve がある"
exit 0
