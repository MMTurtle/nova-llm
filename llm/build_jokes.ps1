# Builds every joke version (jokes\nova_<id>.lua and .tns) from its trained brain (brain_<id>_v2.bin).
# The joke versions have Nova 2 brains, so they are built with build_nova_llm.py (needs Python and pycryptodome).
# Usage: .\build_jokes.ps1 [-Personas pirate,cat]
param([string[]]$Personas)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
if (-not $Personas) { $Personas = Get-ChildItem "$here\personas\*.lua" | Where-Object { $_.Name -ne '_lib.lua' } | ForEach-Object { $_.BaseName } }
foreach ($p in $Personas) {
  & python "$here\build_nova_llm.py" -b "${p}_v2" -n "nova_$p" -p $p -o jokes | Select-Object -Last 1
}
