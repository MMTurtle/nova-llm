#!/bin/sh
# Another training round for a Nova 2 brain: continues from the brain itself at a lower learning
# rate, and keeps the new brain only if it scores better. Logged at the end of train_<id>.log.
# Usage (from llm/): sh refine_v2.sh <id> <data> <hidden> <epochs> <lr>
cd "$(dirname "$0")"
run() { if [ "$(uname -o 2>/dev/null)" = "Msys" ]; then ./gru.exe "$@"; else mono gru.exe "$@"; fi; }
id=$1; data=$2
run train2 "$data" "brain_${id}_r.bin" "$3" "$4" "$5" "brain_$id.bin" > "train_${id}_r.log" 2>&1
run bench8 "brain_${id}_r.bin" "$data" "bench8_${id}_r.json" > "bench8_${id}_r.log" 2>&1
old=$(grep -o '"bc":\[[0-9.]*' "bench8_$id.json" | grep -o '[0-9.]*$')
new=$(grep -o '"bc":\[[0-9.]*' "bench8_${id}_r.json" | grep -o '[0-9.]*$')
if [ "$(echo "$new > $old" | bc)" = 1 ]; then
  { echo "--- another round: train2 from itself, $4 epochs at lr $5"; cat "train_${id}_r.log"; } >> "train_$id.log"
  mv "brain_${id}_r.bin" "brain_$id.bin"; mv "bench8_${id}_r.json" "bench8_$id.json"
  echo "$id: kept the new round ($old% -> $new%)"
else
  echo "$id: kept the first brain ($old%; new round $new%)"
fi
rm -f "brain_${id}_r.bin" "bench8_${id}_r.json" "train_${id}_r.log" "bench8_${id}_r.log"
