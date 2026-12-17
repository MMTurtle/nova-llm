#!/bin/sh
# Runs a built Nova pack in LuaJIT with stand-ins for the TI-Nspire API (the Linux/macOS
# version of run_lua_tests.ps1). Needs luajit (apt-get install luajit, or brew install luajit).
# Usage (from the main folder): sh llm/run_lua_tests.sh [pack] [stride] [full.tsv] [short.tsv]
#   pack defaults to nova_llm. Nova 2 brains are tested on data3.tsv and data3_short.tsv.
R=$(cd "$(dirname "$0")/.." && pwd)
PACK=${1:-nova_llm}; PACK=${PACK%.lua}; ST=${2:-4}
FULL=${3:-$R/llm/data2.tsv}; SHORT=${4:-$R/llm/data_short.tsv}
# the training data is not published: without it, only the checks against training answers are skipped
NODATA=false
for f in "$FULL" "$SHORT" "$R/llm/data3.tsv" "$R/llm/data3_short.tsv"; do
  [ -f "$f" ] || { echo "training data not present ($f missing): skipping the checks against training answers"; NODATA=true; break; }
done
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
DEF=$(grep -m1 -o 'local DEFAULT_BRAIN = [0-9]*' "$R/$PACK.lua" | grep -o '[0-9]*$')
# test-only hook: exposes a few of the script's locals to the driver (not in the shipped file)
{ cat "$R/$PACK.lua"; printf '\n__NOVA = {\n  history = function() return history end, ready = function() return netReady end,\n  brain = function() return brain end, BRAINS = BRAINS, loadBrain = loadBrain, startGen = startGen,\n}\n'; } > "$T/pack_test.lua"
cat > "$T/cfg.lua" <<CFG
__print = function(s) io.write(s, "\n") io.flush() end
__readfile = function(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
CFG = { full = [[$FULL]], short = [[$SHORT]], full2 = [[$R/llm/data3.tsv]], short2 = [[$R/llm/data3_short.tsv]], heldout = [[$R/llm/retrieval_heldout.txt]], lm = false, stride = $ST, verbose = false, default = $DEF, nodata = $NODATA }
CFG
printf 'for _, f in ipairs({...}) do dofile(f) end\n' > "$T/run.lua"
cd "$R" && luajit "$T/run.lua" "$R/llm/ti_stub.lua" "$T/cfg.lua" "$T/pack_test.lua" "$R/llm/nova_test.lua"
