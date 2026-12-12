#!/bin/sh
# Writes each joke persona's training data (data_short_<id>.tsv) from Nova's notes; the
# Linux/macOS version of make_persona_data.ps1. Needs luajit.
# Usage (from the main folder): sh llm/make_persona_data.sh [pirate cat ...]   (default: every persona)
H=$(cd "$(dirname "$0")" && pwd); R=$(dirname "$H")
[ $# -gt 0 ] || set -- $(ls "$H"/personas/*.lua | sed 's|.*/||; s|\.lua$||' | grep -v '^_lib$')
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf 'for _, f in ipairs({...}) do dofile(f) end\n' > "$T/run.lua"
cat > "$T/cfg.lua" <<CFG
__print = function(s) io.write(tostring(s), "\n") end
print = function(s) __print(tostring(s)) end
__readfile = function(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
IN_TSV = [[$H/data_short.tsv]]
KB_FILE = [[$R/nova_kb.lua]]
CFG
for p in "$@"; do
  luajit "$T/run.lua" "$T/cfg.lua" "$H/personas/_lib.lua" "$H/personas/$p.lua" "$H/make_persona_data.lua" > "$T/out" \
    || { cat "$T/out"; echo "persona $p failed" >&2; exit 1; }
  grep -v '^@@' "$T/out"
  grep '^@@' "$T/out" | cut -c3- > "$H/data_short_$p.tsv"
done
