# Writes each joke persona's training data (data_short_<id>.tsv) from Nova's notes.
# Usage: .\make_persona_data.ps1 [-Personas pirate,cat] [-LuaDir <folder with lua_shared.dll>]
param([string[]]$Personas,
      [string]$LuaDir = $(if ($env:NOVA_LUA_DLL_DIR) { $env:NOVA_LUA_DLL_DIR } else { 'C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\bin\win64' }))
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $root = Split-Path $here -Parent
if (-not $Personas) { $Personas = Get-ChildItem "$here\personas\*.lua" | Where-Object { $_.Name -ne '_lib.lua' } | ForEach-Object { $_.BaseName } }
$tmp = Join-Path $env:TEMP 'nova_persona'; New-Item -ItemType Directory -Force $tmp | Out-Null
foreach ($p in $Personas) {
  $cfg = "print = function(s) __print(tostring(s)) end`nIN_TSV = [[$here\data_short.tsv]]`nKB_FILE = [[$root\nova_kb.lua]]`n"
  [IO.File]::WriteAllText("$tmp\cfg.lua", $cfg)
  [Console]::OutputEncoding = [Text.Encoding]::UTF8
  $lines = & "$here\luarun.exe" $LuaDir "$tmp\cfg.lua" "$here\personas\_lib.lua" "$here\personas\$p.lua" "$here\make_persona_data.lua"
  if ($LASTEXITCODE) { $lines | Out-Host; throw "persona $p failed" }
  $rows = @($lines | Where-Object { $_.StartsWith('@@') } | ForEach-Object { $_.Substring(2) })
  $lines | Where-Object { -not $_.StartsWith('@@') } | Out-Host
  [IO.File]::WriteAllText("$here\data_short_$p.tsv", (($rows -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false))
}
