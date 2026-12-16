#!/bin/sh
# Measures how often each brain's jokes and fun facts come out intact (the Linux/macOS
# version of joke_check.ps1). Needs luajit (apt-get install luajit, or brew install luajit).
# Usage (from the main folder): sh llm/joke_check.sh [pack] [n] [brains] [verbose]
#   pack defaults to nova_llm, n to 40, brains to "1, 2, 3, 4"; pass 1 as verbose to show garbled lines.
R=$(cd "$(dirname "$0")/.." && pwd)
PACK=${1:-nova_llm}; PACK=${PACK%.lua}; N=${2:-40}; BR=${3:-1, 2, 3, 4}
V=false; [ "${4:-0}" = 1 ] && V=true
# the training data is not published: without it, skip (the owner runs this with the private data)
for f in "$R/llm/data2.tsv" "$R/llm/data_short.tsv"; do
  [ -f "$f" ] || { echo "training data not present, skipping ($f missing)"; exit 0; }
done
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# test-only hook: exposes a few of the script's locals to the driver (not in the shipped file)
{ cat "$R/$PACK.lua"; printf '\n__NOVA = { history = function() return history end, brain = function() return brain end, loadBrain = loadBrain, startGen = startGen }\n'; } > "$T/pack.lua"
cat > "$T/cfg.lua" <<CFG
__print = function(s) io.write(s, "\n") io.flush() end
__readfile = function(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
CFG = { full = [[$R/llm/data2.tsv]], short = [[$R/llm/data_short.tsv]], n = $N, brains = { $BR }, verbose = $V }
CFG
printf 'for _, f in ipairs({...}) do dofile(f) end\n' > "$T/run.lua"
cd "$R" && luajit "$T/run.lua" "$R/llm/ti_stub.lua" "$T/cfg.lua" "$T/pack.lua" "$R/llm/joke_check.lua"
