#!/bin/sh
# Tests Nova's built-in math engine (lcas.lua) in LuaJIT (the Linux/macOS version of lcas_test.ps1).
# Needs luajit (apt-get install luajit, or brew install luajit).
# Usage (from the main folder): sh llm/lcas_test.sh
D=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf 'for _, f in ipairs({...}) do dofile(f) end\n' > "$T/run.lua"
luajit "$T/run.lua" "$D/lcas.lua" "$D/lcas_test.lua"
