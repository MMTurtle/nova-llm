#!/bin/sh
# Trains each joke persona's brain: the Small brain (128 hidden units, short answers) is fine-tuned
# on the persona's training data (data_short_<id>.tsv, from make_persona_data.sh), then benchmarked
# with 8-bit weights like the calculator uses. The Linux/macOS version of train_personas.ps1; needs mono.
# Usage (from the main folder): sh llm/train_personas.sh [--dry-run] [--epochs N] [pirate cat ...]
# Skips brains that already have a .done file. --dry-run only prints the plan.
cd "$(dirname "$0")"
run() { if [ "$(uname -o 2>/dev/null)" = "Msys" ]; then ./gru.exe "$@"; else mono gru.exe "$@"; fi; }
E=400; DRY=
while [ $# -gt 0 ]; do
  case $1 in --dry-run) DRY=1 ;; --epochs) E=$2; shift ;; *) break ;; esac; shift
done
[ $# -gt 0 ] || set -- $(ls personas/*.lua | sed 's|.*/||; s|\.lua$||' | grep -v '^_lib$')
[ -n "$DRY" ] || [ -f gru.exe ] || mcs -nologo -optimize+ -unsafe -out:gru.exe gru.cs || exit 1
for p in "$@"; do
  b=brain_$p.bin
  if [ -f "$b.done" ]; then echo "skip $p (done)"; continue; fi
  echo "train $p: train2 data_short_$p.tsv $b 128 $E 0.004 brain_small_s.bin, then bench8"
  [ -n "$DRY" ] && continue
  echo "=== $p started $(date +%Y-%m-%dT%H:%M:%S)" >> persona_progress.log
  run train2 "data_short_$p.tsv" "$b" 128 "$E" 0.004 brain_small_s.bin > "train_$p.log" 2>&1
  run bench8 "$b" "data_short_$p.tsv" "bench8_$p.json" > "bench8_$p.log" 2>&1
  touch "$b.done"
  echo "=== $p finished $(date +%Y-%m-%dT%H:%M:%S): $(cat "bench8_$p.json" | tr '\n' ' ')" >> persona_progress.log
done
[ -n "$DRY" ] || echo "ALL DONE $(date +%Y-%m-%dT%H:%M:%S)" >> persona_progress.log
