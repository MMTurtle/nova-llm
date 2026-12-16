#!/bin/sh
# Runs a built joke version (jokes/nova_<id>.lua) in LuaJIT with stand-ins for the TI-Nspire API
# (the Linux/macOS version of run_persona_tests.ps1). Needs luajit.
# Usage (from the main folder): sh llm/run_persona_tests.sh <persona> [stride]
R=$(cd "$(dirname "$0")/.." && pwd); P=$1; ST=${2:-3}
if [ -z "$P" ] || [ ! -f "$R/jokes/nova_$P.lua" ]; then
  echo "usage: sh llm/run_persona_tests.sh <persona> [stride]   personas: $(ls "$R"/jokes/*.lua | sed 's|.*/nova_||; s|\.lua$||' | tr '\n' ' ')"
  exit 2
fi
# the training data is not published: without it, skip (the owner runs this with the private data)
[ -f "$R/llm/data_short_$P.tsv" ] || { echo "training data not present, skipping (llm/data_short_$P.tsv missing)"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
{ cat "$R/jokes/nova_$P.lua"; printf '\n__NOVA = { history = function() return history end, ready = function() return netReady end, brain = function() return brain end, BRAINS = BRAINS, loadBrain = loadBrain, startGen = startGen }\n'; } > "$T/pack_test.lua"
cat > "$T/cfg.lua" <<CFG
__print = function(s) io.write(s, "\n") io.flush() end
__readfile = function(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
CFG = { data = [[$R/llm/data_short_$P.tsv]], stride = $ST }
CFG
printf 'for _, f in ipairs({...}) do dofile(f) end\n' > "$T/run.lua"
cd "$R" && luajit "$T/run.lua" "$R/llm/ti_stub.lua" "$T/cfg.lua" "$T/pack_test.lua" "$R/llm/persona_test.lua"
