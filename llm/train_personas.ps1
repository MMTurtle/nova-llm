# Trains each joke persona's brain: the Small brain (128 hidden units, short answers) is fine-tuned
# on the persona's training data (data_short_<id>.tsv, from make_persona_data.ps1), then benchmarked
# with 8-bit weights like the calculator uses.
# Usage: .\train_personas.ps1 [-Personas pirate,cat] [-Epochs 300]
param([string[]]$Personas, [int]$Epochs = 400)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot
if (-not $Personas) { $Personas = Get-ChildItem personas\*.lua | Where-Object { $_.Name -ne '_lib.lua' } | ForEach-Object { $_.BaseName } }
foreach ($p in $Personas) {
  $bin = "brain_$p.bin"
  if (Test-Path "$bin.done") { continue }
  "=== $p started $(Get-Date -Format s)" | Out-File -Append -Encoding utf8 persona_progress.log
  & .\gru.exe train2 "data_short_$p.tsv" $bin 128 $Epochs 0.004 brain_small_s.bin *> "train_$p.log"
  & .\gru.exe bench8 $bin "data_short_$p.tsv" "bench8_$p.json" *> "bench8_$p.log"
  New-Item "$bin.done" -ItemType File -Force | Out-Null
  "=== $p finished $(Get-Date -Format s): $((Get-Content "bench8_$p.json") -join ' ')" | Out-File -Append -Encoding utf8 persona_progress.log
}
"ALL DONE $(Get-Date -Format s)" | Out-File -Append -Encoding utf8 persona_progress.log
