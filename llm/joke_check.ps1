# Measures how often each brain's jokes and fun facts come out intact.
# Usage: .\joke_check.ps1 [-Pack nova_llm] [-N 40] [-Brains 1,2,3,4] [-Verbose]
param([string]$Pack = 'nova_llm', [int]$N = 40, [int[]]$Brains = @(1, 2, 3, 4), [switch]$Verbose,
      [string]$LuaDir = 'auto')
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $root = Split-Path $here -Parent
# the training data is not published: without it, skip (the owner runs this with the private data)
foreach ($f in @("$here\data2.tsv", "$here\data_short.tsv")) { if (-not (Test-Path $f)) { "training data not present, skipping ($f missing)"; exit 0 } }
$tmp = Join-Path $env:TEMP 'nova_joke_check'; New-Item -ItemType Directory -Force $tmp | Out-Null
$src = [IO.File]::ReadAllText("$root\$Pack.lua")
$hook = "`n__NOVA = { history = function() return history end, brain = function() return brain end, loadBrain = loadBrain, startGen = startGen }`n"
[IO.File]::WriteAllText("$tmp\pack.lua", $src + $hook, (New-Object Text.UTF8Encoding $false))
$v = if ($Verbose) { 'true' } else { 'false' }
[IO.File]::WriteAllText("$tmp\cfg.lua", "CFG = { full = [[$here\data2.tsv]], short = [[$here\data_short.tsv]], n = $N, brains = { $($Brains -join ', ') }, verbose = $v }`n")
& "$here\luarun.exe" $LuaDir "$here\ti_stub.lua" "$tmp\cfg.lua" "$tmp\pack.lua" "$here\joke_check.lua"
