# Runs a built joke version (jokes\nova_<id>.lua) in LuaJIT with stand-ins for the TI-Nspire API.
# Usage: .\run_persona_tests.ps1 -Persona pirate [-Stride 3]
param([Parameter(Mandatory)][string]$Persona, [int]$Stride = 3,
      [string]$LuaDir = $(if ($env:NOVA_LUA_DLL_DIR) { $env:NOVA_LUA_DLL_DIR } else { 'C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\bin\win64' }))
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $root = Split-Path $here -Parent
$tmp = Join-Path $env:TEMP 'nova_persona_test'; New-Item -ItemType Directory -Force $tmp | Out-Null
$src = [IO.File]::ReadAllText("$root\jokes\nova_$Persona.lua")
$hook = "`n__NOVA = { history = function() return history end, ready = function() return netReady end, brain = function() return brain end, BRAINS = BRAINS, loadBrain = loadBrain, startGen = startGen }`n"
[IO.File]::WriteAllText("$tmp\pack_test.lua", $src + $hook, (New-Object Text.UTF8Encoding $false))
[IO.File]::WriteAllText("$tmp\cfg.lua", "CFG = { data = [[$here\data_short_$Persona.tsv]], stride = $Stride }`n")
[Console]::OutputEncoding = [Text.Encoding]::UTF8
& "$here\luarun.exe" $LuaDir "$here\ti_stub.lua" "$tmp\cfg.lua" "$tmp\pack_test.lua" "$here\persona_test.lua"
"exit code: $LASTEXITCODE"
