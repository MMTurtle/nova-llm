#!/bin/sh
# Opens a Nova LLM pack in real Lua 5.1 (the calculator's Lua) with less and less memory to spare,
# and checks that it never freezes on the loading screen: it must load the brain, fall back to a
# smaller one, or say it ran out of memory. Needs a C compiler and Lua 5.1's headers
# (apt-get install liblua5.1-0-dev, or brew install lua@5.1).
# Usage (from the main folder): sh llm/lowmem_test.sh [pack ...]   (default: nova_llm nova_llm_lite)
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
INC=$(pkg-config --cflags lua5.1 2>/dev/null || echo -I/usr/include/lua5.1)
LIB=$(pkg-config --libs lua5.1 2>/dev/null || echo -llua5.1)
cc -O2 $INC "$R/llm/lowmem/caphost.c" -o "$T/caphost" $LIB
packs="$*"; [ -n "$packs" ] || packs="nova_llm nova_llm_lite"
fail=0
for p in $packs; do
  p=${p%.lua}; echo "== $p"
  { cat "$R/$p.lua"; printf '\n__NOVA = { history = function() return history end, ready = function() return netReady end, brain = function() return brain end }\n'; } > "$T/pack.lua"
  for x in 1000 250 150 100 30 3; do
    echo "CAPEXTRA = $x" > "$T/cap.lua"
    "$T/caphost" 1000000 "$R/llm/ti_stub.lua" "$T/pack.lua" "$T/cap.lua" "$R/llm/lowmem/drive.lua" | grep -v '^peak' || true
  done
done > "$T/out.txt"
cat "$T/out.txt"
if grep -q 'FAIL\|ERROR' "$T/out.txt"; then echo "LOW-MEMORY TEST FAILED"; exit 1; fi
echo "LOW-MEMORY TEST PASSED"
