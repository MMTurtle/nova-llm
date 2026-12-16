# Builds a Nova LLM pack (.lua + .tns) containing one or more trained brains.
# Usage: .\build_nova_llm.ps1 -Brains tiny_s,small_s,medium,large -Name nova_llm -Default medium
#        .\build_nova_llm.ps1 -Brains pirate -Name nova_pirate -Persona pirate -OutDir jokes
# -Persona builds in a joke personality from llm\personas (its name, colors and voice); its brain is
# trained on the private training data (not published). -OutDir is a folder under the repository root for the .lua and .tns.
param([Parameter(Mandatory)][string[]]$Brains, [Parameter(Mandatory)][string]$Name, [string]$Default,
      [string]$Persona, [string]$OutDir)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $root = Split-Path $here -Parent
$display = @{ tiny = 'Tiny'; small = 'Small'; tiny_s = 'Tiny'; small_s = 'Small'; medium = 'Medium'; large = 'Large'; xl = 'XL'; xxl = 'XXL'
  # brains trained on the instruction data (data3.tsv / data3_short.tsv)
  tiny3_s = 'Tiny'; small3_s = 'Small'; medium3 = 'Medium'; large3 = 'Large'; xl3 = 'XL'; xxl3 = 'XXL'
  # brains that also answer unknown subjects in the user's words (data4.tsv / data4_short.tsv)
  tiny4_s = 'Tiny'; small4_s = 'Small'; medium4 = 'Medium'; large4 = 'Large'; xl4 = 'XL'; xxl4 = 'XXL' }
# persona brains are Small brains (128 hidden units) fine-tuned on the persona's short answers
foreach ($b in $Brains) { if (-not $display.ContainsKey($b) -and (Test-Path "$here\personas\$b.lua")) { $display[$b] = 'Small' } }
$ci = [Globalization.CultureInfo]::InvariantCulture
# facts the build needs from the (unpublished) training data: HASMORE topics and epoch counts
$meta = [IO.File]::ReadAllText("$here\build_meta.json") | ConvertFrom-Json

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
  if ($meta.epochs.PSObject.Properties[$b]) { $epochs = [int]$meta.epochs.$b }
  $short = if ($b.EndsWith('_s') -or (Test-Path "$here\personas\$b.lua")) { 'true' } else { 'false' }
  # scales: 6 per line so no source line gets huge
  $ssLines = (($ss -split ',') | ForEach-Object -Begin { $k = 0 } -Process { $k++; if ($k % 6 -eq 0) { "$_,`n     " } else { "$_," } }) -join ''
  $entries += "  { name = ""$($display[$b])"", h = $h, epochs = $epochs, short = $short, sizes = {$sizes}, acc = {$acc},`n    vocab = {$voc},`n    bs = {$bscales},`n    ss = {$ssLines},`n    w = [==[$w]==],`n    b = [==[$bw]==] },"
}
if (-not $Default) { $Default = $Brains[[Math]::Min(2, $Brains.Count - 1)] }
$defIdx = [array]::IndexOf($Brains, $Default) + 1
if ($defIdx -lt 1) { throw "default brain $Default not in pack" }
$brainsLua = "local DEFAULT_BRAIN = $defIdx`nlocal BRAINS = {`n" + ($entries -join "`n") + "`n}`n"

# ---- which topics have a 'tell me more' answer ----
# (from build_meta.json; the training data itself is not published)
$more = $meta.hasmore_gen1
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
    # a capital at the start of a sentence says nothing, unless the whole word is in capitals ("GDP (gross...")
    elseif (-not $sentenceStart -or $w -cmatch '^[A-Z][A-Z0-9]+$') { if (-not $upper.ContainsKey($key)) { $upper[$key] = $w } }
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

# ---- math without a CAS: Nova's own engine (lcas.lua) answers when the calculator's CAS isn't there ----
$casOld = @"
local function cas(expr)
  if not math.evalStr then return nil end
  local ok, res = pcall(math.evalStr, expr)
  if not ok or res == nil or res == "" then return nil end
  res = tostring(res)
  if res:lower():find("error") then return nil end
  return res
end
"@ -replace "`r", ""
$casNew = @"
local function tiEval(expr)
  if not math.evalStr then return nil end
  local ok, res = pcall(math.evalStr, expr)
  if not ok or res == nil or res == "" then return nil end
  res = tostring(res)
  if res:lower():find("error") then return nil end
  return res
end
-- CAS models answer solve(); the CX II and CX without CAS (and the PC window) don't, so Nova
-- uses its own math engine first there, and the calculator's number evaluator after it
local HAS_CAS = nil
local function cas(expr)
  if HAS_CAS == nil then
    local r = tiEval("solve(x^2=4,x)")
    HAS_CAS = r ~= nil and r:find("x=") ~= nil
  end
  if HAS_CAS then return tiEval(expr) or LCAS(expr) end
  return LCAS(expr) or tiEval(expr)
end
"@ -replace "`r", ""
if (-not $partB.Contains($casOld)) { throw 'cas() in nova_main.lua has changed; update build_nova_llm.ps1' }
$partB = $partB.Replace($casOld, $casNew)
$lcas = [IO.File]::ReadAllText("$here\lcas.lua") -replace "`r", ""

# ---- joke persona: helpers + the persona, inside do-blocks so their locals stay out of the main chunk ----
$personaLua = ''
if ($Persona) {
  $pf = "$here\personas\$Persona.lua"
  if (-not (Test-Path $pf)) { throw "missing $pf" }
  $personaLua = "do`n" + ([IO.File]::ReadAllText("$here\personas\_lib.lua") -replace "`r", "") + "end`ndo`n" + ([IO.File]::ReadAllText($pf) -replace "`r", "") + "end`n"
}

$version = ([IO.File]::ReadAllText("$root\VERSION")).Trim()
$names = ($Brains | ForEach-Object { $display[$_] }) -join ', '
$header = @"
-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: $names. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
platform.apiLevel = "2.0"
local NOVA_VERSION = "$version"

"@
if ($Persona) { $header = $header.Replace('platform.apiLevel', "-- Joke version: the $Persona persona (llm/personas/$Persona.lua).`nplatform.apiLevel") }
$all = ($header + $personaLua + $brainsLua + $hasMore + $kbq + $capsLua + $partA + $lcas + $partB + $part) -replace "`r`n", "`n"
if ($all.Contains(']]>')) { throw 'script contains ]]>' }
$dir = if ($OutDir) { Join-Path $root $OutDir } else { $root }
New-Item -ItemType Directory -Force $dir | Out-Null
$out = Join-Path $dir "$Name.lua"
[IO.File]::WriteAllText($out, $all, (New-Object Text.UTF8Encoding $false))
"lua: $(if ($OutDir) { "$OutDir\" })$Name.lua ($([math]::Round($all.Length / 1KB)) KB), brains: $names, default: $($display[$Default])"
# the .tns is named with the version (nova_llm_v1.1.0.tns); older versions of it are deleted
Get-ChildItem $dir -Filter "$Name*.tns" | Where-Object { $_.Name -match "^$([regex]::Escape($Name))(_v\d+\.\d+\.\d+)?\.tns$" } | Remove-Item
Push-Location $dir; try { & "$root\lua2tns.ps1" "$Name.lua" "$($Name)_v$version.tns" } finally { Pop-Location }
