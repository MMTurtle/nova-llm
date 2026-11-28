# Builds a Nova LLM pack (.lua + .tns) containing one or more trained brains.
# Usage: .\build_nova_llm.ps1 -Brains tiny,small,medium,large -Name nova_llm -Default medium
param([Parameter(Mandatory)][string[]]$Brains, [Parameter(Mandatory)][string]$Name, [string]$Default)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $root = Split-Path $here -Parent
$display = @{ tiny = 'Tiny'; small = 'Small'; tiny_s = 'Tiny'; small_s = 'Small'; medium = 'Medium'; large = 'Large'; xl = 'XL'; xxl = 'XXL'
  # brains trained on the instruction data (data3.tsv / data3_short.tsv)
  tiny3_s = 'Tiny'; small3_s = 'Small'; medium3 = 'Medium'; large3 = 'Large'; xl3 = 'XL'; xxl3 = 'XXL'
  # brains that also answer unknown subjects in the user's words (data4.tsv / data4_short.tsv)
  tiny4_s = 'Tiny'; small4_s = 'Small'; medium4 = 'Medium'; large4 = 'Large'; xl4 = 'XL'; xxl4 = 'XXL' }
$ci = [Globalization.CultureInfo]::InvariantCulture

# ---- brains ----
$entries = @(); $vocabLine = $null
foreach ($b in $Brains) {
  $bin = "$here\brain_$b.bin"
  if (-not (Test-Path $bin)) { throw "missing $bin" }
  # 8-bit segment format (see Export8 in gru.cs and makeLoader in nova_llm_part.lua)
  & "$here\gru.exe" export8 $bin "$here\net8_$b.lua" | Out-Host
  $src = [IO.File]::ReadAllText("$here\net8_$b.lua")
  $h = [regex]::Match($src, 'NET_H = (\d+)').Groups[1].Value
  $voc = [regex]::Match($src, 'NET_VOCAB = \{([^}]*)\}').Groups[1].Value
  $sizes = [regex]::Match($src, 'NET_SIZES = \{([^}]*)\}').Groups[1].Value
  $bscales = [regex]::Match($src, 'NET_BSCALES = \{([^}]*)\}').Groups[1].Value
  $ss = [regex]::Match($src, 'NET_SS = \{([^}]*)\}').Groups[1].Value
  $w = [regex]::Match($src, '(?s)NET_W8 = \[==\[(.*?)\]==\]').Groups[1].Value -replace '\s', ''
  $bw = [regex]::Match($src, '(?s)NET_B = \[==\[(.*?)\]==\]').Groups[1].Value -replace '\s', ''
  if (-not $w -or -not $bw -or -not $ss) { throw "net8_$b.lua is missing a field" }
  # scores measured with the same 8-bit weights the calculator uses
  $bench = "$here\bench8_$b.json"
  if (-not (Test-Path $bench)) { throw "missing $bench; run gru.exe bench8" }
  $j = Get-Content -Raw $bench | ConvertFrom-Json
  if (-not $j.bc) { throw "$bench has no self-check result" }
  $acc = (@($j.b1[0], $j.b1[1], $j.b2[0], $j.b2[1], $j.b4[0], $j.b4[1], $j.bc[0], $j.bc[1]) | ForEach-Object { ([double]$_).ToString('0.0', $ci) }) -join ','
  $epochs = 0
  if (Test-Path "$here\train_$b.log") { $epochs = @(Select-String -Path "$here\train_$b.log" -Pattern '^epoch ').Count }
  $short = if ($b.EndsWith('_s')) { 'true' } else { 'false' }
  # scales: 6 per line so no source line gets huge
  $ssLines = (($ss -split ',') | ForEach-Object -Begin { $k = 0 } -Process { $k++; if ($k % 6 -eq 0) { "$_,`n     " } else { "$_," } }) -join ''
  $entries += "  { name = ""$($display[$b])"", h = $h, epochs = $epochs, short = $short, sizes = {$sizes}, acc = {$acc},`n    vocab = {$voc},`n    bs = {$bscales},`n    ss = {$ssLines},`n    w = [==[$w]==],`n    b = [==[$bw]==] },"
}
if (-not $Default) { $Default = $Brains[[Math]::Min(2, $Brains.Count - 1)] }
$defIdx = [array]::IndexOf($Brains, $Default) + 1
if ($defIdx -lt 1) { throw "default brain $Default not in pack" }
$brainsLua = "local DEFAULT_BRAIN = $defIdx`nlocal BRAINS = {`n" + ($entries -join "`n") + "`n}`n"

# ---- which topics have a 'tell me more' answer ----
$more = Get-Content "$here\data2.tsv" | ForEach-Object { ($_ -split "`t")[0] } | Where-Object { $_.EndsWith(' +') } | ForEach-Object { $_.Substring(0, $_.Length - 2) }
$hasMore = "local HASMORE = {`n" + (($more | ForEach-Object { "  [""$_""] = true," }) -join "`n") + "`n}`n"

# ---- questions-only topic index (the answers are NOT shipped; the networks write them) ----
$kb = [IO.File]::ReadAllText("$root\nova_kb.lua") -replace "`r", ""
$qlines = [regex]::Matches($kb, "(?m)^you: [^\n]*") | ForEach-Object { $_.Value.ToLower() }
$kbq = "local kbText = [==[`n" + ($qlines -join "`n") + "`n]==]`n"

# ---- capitalization map learned from the original mixed-case notes ----
$main = [IO.File]::ReadAllText("$root\nova_main.lua") -replace "`r", ""
$texts = @()
foreach ($m in [regex]::Matches($kb, "(?m)^bot: ([^\n]*)")) { $texts += $m.Groups[1].Value }
foreach ($listName in 'jokes', 'funFacts') {
  $blk = [regex]::Match($main, "local $listName = \{(.*?)\n\}", 'Singleline').Groups[1].Value
  foreach ($m in [regex]::Matches($blk, '"((?:[^"\\]|\\.)*)"')) { $texts += $m.Groups[1].Value }
}
$upper = @{}; $lowerSeen = @{}
foreach ($t in $texts) {
  foreach ($m in [regex]::Matches($t, "[A-Za-z][A-Za-z0-9'\-]*")) {
    $w = $m.Value.TrimEnd("'", '-'); $key = $w.ToLower()
    if ($key.Length -lt 2) { continue }
    $before = $t.Substring(0, $m.Index)
    $sentenceStart = $before -match '(^|[.?!:]\s+|"|\(|\n)\s*$'
    if ($w -ceq $key) { $lowerSeen[$key] = $true }
    elseif (-not $sentenceStart) { if (-not $upper.ContainsKey($key)) { $upper[$key] = $w } }
  }
}
$generic = 'act addition algebra bang bill central cold define division dream educated education exponents fighting formally graphs great may mnemonic mother multiplication nachos one-variable president revolution served sound species spreadsheet stat statistics subtraction tip tower treaty union very window zoom kinematics reign terror declaration amendment proclamation pyramid deal theses rule rules law laws principle pressure substitution parts series' -split ' '
$caps = $upper.Keys | Where-Object { -not $lowerSeen.ContainsKey($_) -and $generic -notcontains $_ } | Sort-Object
$capsLua = "local CAPS = {`n" + (($caps | ForEach-Object { "  [""$_""] = ""$($upper[$_])""," }) -join "`n") + "`n}`n"

# ---- Nova's tool code: tables + utilities + text matching, then math tools + creative writing ----
function Get-SectionStart([string]$src, [string]$title) {
  $i = $src.IndexOf("-- $title"); if ($i -lt 0) { throw "missing section $title" }
  return $src.LastIndexOf("`n----", $i) + 1
}
$aEnd = Get-SectionStart $main 'knowledge base index (TF-IDF)'
$bStart = Get-SectionStart $main 'math tools (calculator CAS engine)'
$bEnd = Get-SectionStart $main 'chat state'
$partA = $main.Substring(0, $aEnd)
$partA = [regex]::Replace($partA, "local jokes = \{.*?\n\}\n", "", 'Singleline')
$partA = [regex]::Replace($partA, "local funFacts = \{.*?\n\}\n", "", 'Singleline')
$partB = $main.Substring($bStart, $bEnd - $bStart)
$part = [IO.File]::ReadAllText("$here\nova_llm_part.lua") -replace "`r", ""

$names = ($Brains | ForEach-Object { $display[$_] }) -join ', '
$header = @"
-- Nova LLM: neural language models for the TI-Nspire CX II (CAS). Lua script app, no Ndless needed.
-- Brains in this pack: $names. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math, lookup tables for capitals/elements, templates for poems/stories.
platform.apiLevel = "2.0"

"@
$all = ($header + $brainsLua + $hasMore + $kbq + $capsLua + $partA + $partB + $part) -replace "`r`n", "`n"
if ($all.Contains(']]>')) { throw 'script contains ]]>' }
$out = Join-Path $root "$Name.lua"
[IO.File]::WriteAllText($out, $all, (New-Object Text.UTF8Encoding $false))
"lua: $Name.lua ($([math]::Round($all.Length / 1KB)) KB), brains: $names, default: $($display[$Default])"
Push-Location $root; try { & "$root\lua2tns.ps1" "$Name.lua" "$Name.tns" } finally { Pop-Location }
