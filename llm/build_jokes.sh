#!/bin/sh
# Builds every joke version (jokes/nova_<id>.lua and .tns) from its trained brain (brain_<id>_v2.bin).
# Usage (from the main folder): sh llm/build_jokes.sh [pirate cat ...]
set -e
cd "$(dirname "$0")/.."
personas="$*"
[ -n "$personas" ] || personas=$(ls llm/personas/*.lua | xargs -n1 basename | sed 's/\.lua$//' | grep -v '^_lib$')
for p in $personas; do
  python3 llm/build_nova_llm.py -b "${p}_v2" -n "nova_$p" -p "$p" -o jokes | tail -n 1
done
