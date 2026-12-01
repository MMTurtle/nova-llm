#!/bin/sh
# Trains the Nova 2 brains on Linux/macOS (mono) or Git Bash, then benchmarks them.
# Same sizes and settings as Nova 1's brains (train_short.ps1, train_all.ps1), on data3: Nova 1's
# notes plus the new topics. (Starting from the Nova 1 brains instead was faster but less accurate.)
# Usage (from llm/): sh train_v2.sh        Skips brains that already have a .done file.
cd "$(dirname "$0")"
run() { if [ "$(uname -o 2>/dev/null)" = "Msys" ]; then ./gru.exe "$@"; else mono gru.exe "$@"; fi; }
train() {  # id data hidden epochs lr
  [ -f "brain_$1.bin.done" ] && return
  echo "=== $1 started $(date -u +%FT%TZ)" >> progress_v2.log
  run train2 "$2" "brain_$1.bin" "$3" "$4" "$5" > "train_$1.log" 2>&1
  run bench8 "brain_$1.bin" "$2" "bench8_$1.json" > "bench8_$1.log" 2>&1
  touch "brain_$1.bin.done"
  echo "=== $1 finished $(date -u +%FT%TZ): $(tail -1 "bench8_$1.log")" >> progress_v2.log
}
train tiny_s_v2  data3_short.tsv 96  800 0.005
train small_s_v2 data3_short.tsv 128 800 0.004
train medium_v2  data3.tsv       192 300 0.003
train large_v2   data3.tsv       256 250 0.0025
echo "ALL DONE $(date -u +%FT%TZ)" >> progress_v2.log
