# Evaluates Nova's topic matcher (a PowerShell port of the Lua retrieve()) on natural questions.
$root = Split-Path $PSScriptRoot -Parent
$kbSrc = [IO.File]::ReadAllText("$root\nova_kb.lua") -replace "`r", ""
$main = [IO.File]::ReadAllText("$root\nova_main.lua") -replace "`r", ""

$stopBlk = [regex]::Match($main, '(?s)local stop = \{\}(.*?)stop\[w\] = true').Groups[1].Value
$stop = @{}; foreach ($m in [regex]::Matches($stopBlk, '"([^"]*)"')) { foreach ($w in ($m.Groups[1].Value -split '\s+')) { if ($w) { $stop[$w] = $true } } }
$synBlk = [regex]::Match($main, '(?s)local syn = \{(.*?)\n\}').Groups[1].Value
$syn = @{}; foreach ($m in [regex]::Matches($synBlk, '(\w+) = "(\w+)"')) { $syn[$m.Groups[1].Value] = $m.Groups[2].Value }

function Norm([string]$w) {
  $w = $w -replace "'s$", '' -replace "'", ''
  if ($syn.ContainsKey($w)) { return $syn[$w] }
  if ($w.Length -gt 5 -and $w.EndsWith('ing')) { $w = $w.Substring(0, $w.Length - 3) }
  elseif ($w.Length -gt 4 -and $w.EndsWith('ed')) { $w = $w.Substring(0, $w.Length - 2) }
  elseif ($w.Length -gt 4 -and $w.EndsWith('ies')) { $w = $w.Substring(0, $w.Length - 3) + 'y' }
  elseif ($w.Length -gt 3 -and $w.EndsWith('s') -and -not $w.EndsWith('ss')) { $w = $w.Substring(0, $w.Length - 1) }
  if ($syn.ContainsKey($w)) { return $syn[$w] }
  return $w
}
function WordList([string]$s) {
  $out = @()
  foreach ($m in [regex]::Matches($s.ToLower(), "[a-z0-9']+")) { $w = $m.Value; if ($stop.ContainsKey($w)) { continue }; $n = Norm $w; if ($n -and -not $stop.ContainsKey($n)) { $out += $n } }
  return $out
}
function Lev([string]$a, [string]$b) {
  $p = 0..$b.Length; for ($i = 1; $i -le $a.Length; $i++) { $c = @($i) + (1..$b.Length | % { 0 }); for ($j = 1; $j -le $b.Length; $j++) { $c[$j] = [Math]::Min([Math]::Min($p[$j] + 1, $c[$j - 1] + 1), $p[$j - 1] + [int]($a[$i - 1] -ne $b[$j - 1])) }; $p = $c }; return $p[$b.Length]
}

$extra = @{ 'what is slope' = 'slope of a line'; 'degrees mode' = 'switch change set degree mode calculator'; 'mean median mode' = 'mean median'; 'online safety' = 'strong password safe internet'; 'what is the meaning of life' = 'meaning life'; 'civil rights movement' = 'racism racist racial segregation discrimination equality' }
$kb = @(); $inChat = $false
foreach ($m in [regex]::Matches($kbSrc, "(?m)^you: ([^\n]*)")) {
  $qs = $m.Groups[1].Value.ToLower(); if ($qs -eq '__chat__') { $inChat = $true; continue }
  $vars = @($qs -split '\|' | % { $_.Trim() } | ? { $_ })
  $set = @{}; foreach ($v in $vars) { foreach ($w in (WordList $v)) { $set[$w] = $true } }
  if ($extra.ContainsKey($vars[0])) { foreach ($w in (WordList $extra[$vars[0]])) { $set[$w] = $true } }
  $kw = @{}; foreach ($w in (WordList $vars[0])) { $kw[$w] = $true }
  $vw = @(); foreach ($v in $vars) { $s = @{}; foreach ($w in (WordList $v)) { $s[$w] = $true }; if ($s.Count -gt 0) { $vw += , $s } }
  $kb += [pscustomobject]@{ k = $vars[0]; q = $set; vars = $vars; kw = $kw; chat = $inChat; vw = $vw }
}
$df = @{}; foreach ($e in $kb) { foreach ($w in $e.q.Keys) { $df[$w] = 1 + [int]$df[$w] } }
$idf = @{}; foreach ($w in $df.Keys) { $idf[$w] = [Math]::Log(($kb.Count + 1) / ($df[$w] + 0.5)) }
$vocab = @($idf.Keys)

function Correct([string]$w) {
  if ($idf.ContainsKey($w) -or $w.Length -lt 4 -or $w -match '\d') { return $w }
  $maxd = if ($w.Length -ge 7) { 2 } else { 1 }; $best = $w; $bd = $maxd + 1
  foreach ($v in $vocab) { if ([Math]::Abs($v.Length - $w.Length) -le $maxd) { $d = Lev $w $v; if ($d -lt $bd) { $best = $v; $bd = $d } } }
  if ($bd -le $maxd) { return $best } else { return $w }
}
function ScoreTopics($weights) {
  $best = 0; $ties = @()
  foreach ($e in $kb) {
    $s = 0; foreach ($w in $weights.Keys) { if ($e.q.ContainsKey($w)) { $s += 2 * $idf[$w] } }
    if ($s -gt $best * 1.03) { $best = $s; $ties = @($e) } elseif ($s -ge $best * 0.97 -and $s -gt 0) { $ties += $e }
  }
  if ($best -lt 3) { return $null }
  $min = 1e9; $maxC = -1; $picks = @()
  foreach ($e in $ties) { $miss = @($e.kw.Keys | ? { -not $weights.ContainsKey($_) }).Count; if ($e.kw.Count -eq 0) { $miss = 9 }
    $cover = 0; foreach ($s in $e.vw) { $hit = @($s.Keys | ? { $weights.ContainsKey($_) }).Count; if ($hit / $s.Count -gt $cover) { $cover = $hit / $s.Count } }
    if ($miss -lt $min -or ($miss -eq $min -and $cover -gt $maxC)) { $min = $miss; $maxC = $cover; $picks = @($e.k) } elseif ($miss -eq $min -and $cover -eq $maxC) { $picks += $e.k } }
  return ,$picks
}
function Retrieve([string]$msg) {
  $m = ($msg -replace '[?.!,]', ' ').Trim()
  if ($m -match '\btheir\b' -and ($m -match '\bthere\b' -or $m -match "they'?re")) { return ,@("their there they're") }
  if (($m -match '\byour\b' -and $m -match "you'?re") -or ($m -match '\bits\b' -and $m -match "it's")) { return ,@("your you're") }
  foreach ($e in $kb) { if ($e.vars -contains $m) { return ,@($e.k) } }
  $raw = WordList $m
  $unknown = @($raw | ? { -not $idf.ContainsKey($_) }).Count -gt 0; $held = $null
  foreach ($pass in 1, 2) {
    $weights = @{}; foreach ($w in $raw) { $c = if ($pass -eq 2) { Correct $w } else { $w }; if ($idf.ContainsKey($c)) { $weights[$c] = 1 } }
    $r = if ($weights.Count -gt 0) { ScoreTopics $weights } else { $null }
    # a first-pass tie may be settled by a misspelled word: try the typo-fixing pass first
    if ($r -and $pass -eq 1 -and @($r).Count -gt 1 -and $unknown) { $held = $r; $r = $null }
    if (-not $r -and $pass -eq 2 -and $held) { $r = $held }
    if ($r) { return ,$r }
  }
  $bk = $null; $bl = 0
  foreach ($e in $kb) { if ($e.chat) { foreach ($v in $e.vars) { if ($v.Length -ge 6 -and $v.Length -gt $bl -and $m.Contains($v)) { $bk = $e.k; $bl = $v.Length } } } }
  if ($bk) { return ,@($bk) }
  return ,@('(none)')
}

$tests = Get-Content $(if ($args[0]) { $args[0] } else { "$PSScriptRoot\retrieval_tests.txt" }) | ? { $_ -match '=>' }
$ok = 0; $amb = 0; $fails = @()
foreach ($t in $tests) {
  $q, $want = $t -split '\s*=>\s*'
  $got = @(Retrieve $q | ForEach-Object { $_ })
  if ($got.Count -eq 1 -and $got[0] -eq $want) { $ok++ }
  elseif ($got -contains $want) { $amb++; $fails += "TIE   '$q' -> $($got -join ' / ') (want $want)" }
  else { $fails += "MISS  '$q' -> $($got -join ' / ') (want $want)" }
}
"topic accuracy: $ok/$($tests.Count) exact, $amb more as a random tie"
$fails
