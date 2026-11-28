# Builds every joke version (jokes\nova_<id>.lua and .tns) from its trained brain (brain_<id>.bin).
# Usage: .\build_jokes.ps1 [-Personas pirate,cat]
param([string[]]$Personas)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
if (-not $Personas) { $Personas = Get-ChildItem "$here\personas\*.lua" | Where-Object { $_.Name -ne '_lib.lua' } | ForEach-Object { $_.BaseName } }
foreach ($p in $Personas) {
  & "$here\build_nova_llm.ps1" -Brains $p -Name "nova_$p" -Persona $p -OutDir jokes | Select-Object -Last 1
}
