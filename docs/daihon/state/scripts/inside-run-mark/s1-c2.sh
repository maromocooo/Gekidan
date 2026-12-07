#!/usr/bin/env bash
# daihon-check: inside-run-mark/s1-c2
# def-hash: sha256:bfe18700202f130d789523cd39479a99d2eebc7fe0187c483bf78f9cb21908d2
# Sakka が起動するエージェントに GEKIDAN_INSIDE_RUN が付く（親にあればその値のまま）

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が付いた環境なので確かめられない"
  exit 77
fi

ROOT="$(pwd)"
W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: ${ROOT}/.tools/bin/sakka が無い"
  exit 1
fi

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" \
  && cd "${W}/app" \
  && git init -q && git add -A \
  && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 見本の準備に失敗した"; exit 1; }

cat > "${W}/agent.sh" <<EOF
#!/bin/sh
echo "inside=\${GEKIDAN_INSIDE_RUN:-} agent=\${DAIHON_AGENT:-}" >> "${W}/env.txt"
exit 0
EOF

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
終わったセッションを片づけたい
EOF

export PATH="${ROOT}/.tools/bin:${PATH}"

SAKKA_AGENT_CMD="sh ${W}/agent.sh" sakka write --root . --no-commit < /dev/null > "${W}/out1.txt" 2>&1
echo "write: exit=$?"
SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" sakka add "終わったセッションを片づける" --yes --no-commit --root . < /dev/null > "${W}/out2.txt" 2>&1
echo "add: exit=$?"
SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" sakka brief "${W}/brief.md" --json --root . < /dev/null > "${W}/out3.txt" 2>&1
echo "brief: exit=$?"
GEKIDAN_INSIDE_RUN=outer-x SAKKA_AGENT_CMD="sh ${W}/agent.sh" sakka write --root . --no-commit < /dev/null > "${W}/out4.txt" 2>&1
echo "write(outer-x): exit=$?"

if [ ! -f "${W}/env.txt" ]; then
  echo "NG: env.txt が作られなかった（偽のエージェントが 1 回も呼ばれていない）"
  exit 1
fi

echo "--- env.txt"
cat "${W}/env.txt"

n="$(wc -l < "${W}/env.txt" | tr -d ' ')"
if [ "${n}" != "4" ]; then
  echo "NG: env.txt が 4 行でなく ${n} 行"
  exit 1
fi

fail=0
i=1
while IFS= read -r line; do
  if [ "${i}" -le 3 ]; then
    case "${line}" in
      *"inside=sakka"*) ;;
      *) echo "NG: env.txt の ${i} 行目に inside=sakka が無い: ${line}"; fail=1 ;;
    esac
  else
    case "${line}" in
      *"inside=outer-x"*) ;;
      *) echo "NG: env.txt の ${i} 行目に inside=outer-x が無い: ${line}"; fail=1 ;;
    esac
  fi
  agent_val="${line#*agent=}"
  case "${line}" in
    *"agent="*) ;;
    *) agent_val="" ;;
  esac
  if [ -z "${agent_val}" ]; then
    echo "NG: env.txt の ${i} 行目の agent= のあとが空: ${line}"
    fail=1
  fi
  i=$((i + 1))
done < "${W}/env.txt"

exit "${fail}"
