# Runs a built Nova pack in LuaJIT (Lua 5.1 compatible) with stand-ins for the TI-Nspire API.
# Usage: .\run_lua_tests.ps1 -Pack nova_llm [-Stride 4] [-Verbose] [-NoJit]
param([string]$Pack = 'nova_llm', [int]$Stride = 4, [switch]$Verbose, [switch]$NoJit, [switch]$Lm,
      [string]$LuaDir = 'auto',
      [string]$TmpDir = (Join-Path $env:TEMP 'nova_lua_test'))
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $root = Split-Path $here -Parent
# the training data is not published: without it, only the checks against training answers are skipped
$nodata = 'false'
foreach ($f in @("$here\data2.tsv", "$here\data_short.tsv")) { if ($nodata -eq 'false' -and -not (Test-Path $f)) { "training data not present ($f missing): skipping the checks against training answers"; $nodata = 'true' } }
$tmp = $TmpDir; New-Item -ItemType Directory -Force $tmp | Out-Null
$src = [IO.File]::ReadAllText("$root\$Pack.lua")
$default = [regex]::Match($src, 'local DEFAULT_BRAIN = (\d+)').Groups[1].Value
# test-only hook: exposes a few of the script's locals to the driver (not in the shipped file)
$hook = @"

__NOVA = {
  history = function() return history end, ready = function() return netReady end,
  brain = function() return brain end, BRAINS = BRAINS, loadBrain = loadBrain, startGen = startGen,
}
"@
[IO.File]::WriteAllText("$tmp\pack_test.lua", $src + $hook, (New-Object Text.UTF8Encoding $false))
$v = if ($Verbose) { 'true' } else { 'false' }
$jit = if ($NoJit) { 'jit.off()' } else { '' }
$lmFlag = if ($Lm) { 'true' } else { 'false' }
$cfg = "$jit`nCFG = { full = [[$here\data2.tsv]], short = [[$here\data_short.tsv]], heldout = [[$here\retrieval_heldout.txt]], lm = $lmFlag, stride = $Stride, verbose = $v, default = $default, nodata = $nodata }`n"
[IO.File]::WriteAllText("$tmp\cfg.lua", $cfg)
& "$here\luarun.exe" $LuaDir "$here\ti_stub.lua" "$tmp\cfg.lua" "$tmp\pack_test.lua" "$here\nova_test.lua"
"exit code: $LASTEXITCODE"
