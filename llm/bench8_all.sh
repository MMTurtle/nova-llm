#!/bin/sh
# Benchmarks every brain with the calculator's 8-bit weight format (gru.exe bench8); the
# Linux/macOS version of bench8_all.ps1. Needs mono (apt-get install mono-complete, or brew install mono).
# Writes bench8_<brain>.json and a summary line per brain to bench8.log.
# Usage (from the main folder): sh llm/bench8_all.sh [brain ...]   (default: all six)
cd "$(dirname "$0")"
run() { if [ "$(uname -o 2>/dev/null)" = "Msys" ]; then ./gru.exe "$@"; else mono gru.exe "$@"; fi; }
[ -f gru.exe ] || mcs -nologo -optimize+ -unsafe -out:gru.exe gru.cs || exit 1
[ $# -gt 0 ] || set -- tiny_s small_s medium large xl xxl
# needs the training data, which is not published (the owner runs this with the private data)
for d in data_short.tsv data2.tsv; do [ -f "$d" ] || { echo "training data not present, skipping (llm/$d missing)"; exit 0; }; done
echo "started $(date +%Y-%m-%dT%H:%M:%S)" > bench8.log
for b in "$@"; do
  case $b in tiny_s|small_s) d=data_short.tsv ;; *) d=data2.tsv ;; esac
  out=$(run bench8 "brain_$b.bin" "$d" "bench8_$b.json")
  echo "== $b : $(echo "$out" | grep -E '^(beam|self)' | sed ':a;N;$!ba;s/\n/ | /g')" >> bench8.log
done
echo "ALL DONE $(date +%Y-%m-%dT%H:%M:%S)" >> bench8.log
