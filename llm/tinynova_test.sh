#!/bin/sh
# Tests TinyNova (tinynova.lua) in LuaJIT with stand-ins for the TI-Nspire API, three times
# with different random seeds. Needs luajit. Usage (from the main folder): sh llm/tinynova_test.sh
R=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for seed in 1 2 3; do luajit "$R/llm/tinynova_test.lua" "$R/llm/ti_stub.lua" "$R/tinynova.lua" $seed || fail=1; done
[ $fail = 0 ] && echo "TINYNOVA TESTS PASSED" || { echo "TINYNOVA TESTS FAILED"; exit 1; }
