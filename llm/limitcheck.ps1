# Checks two Lua 5.1 compile-time limits that a script must stay under:
#   - at most 200 local variables in one function (the main chunk has the most)
#   - at most 60 upvalues per function (top-level locals a function uses)
# It assumes the code style used here: top-level statements start in column 0 and everything
# inside a function is indented. Upvalue counts are an upper bound (shadowing is ignored).
param([Parameter(Mandatory)][string]$File)
$lines = [IO.File]::ReadAllLines((Resolve-Path $File))
$order = New-Object System.Collections.Generic.List[string]   # top-level locals in declaration order
$declLine = @{}
$funcs = @()   # top-level functions: name, start, end
$inLong = $false
for ($i = 0; $i -lt $lines.Length; $i++) {
  $l = $lines[$i]
  if ($inLong) { if ($l -match '\]==\]') { $inLong = $false }; continue }
  if ($l -match '\[==\[' -and $l -notmatch '\]==\]') { $inLong = $true }
  if ($l -match '^local function ([A-Za-z_]\w*)') { $n = $Matches[1]; $order.Add($n); $declLine[$n] = $i; $funcs += [pscustomobject]@{ name = $n; start = $i } ; continue }
  if ($l -match '^function ([\w\.:]+)') { $funcs += [pscustomobject]@{ name = $Matches[1]; start = $i }; continue }
  if ($l -match '^local ([A-Za-z_][\w, ]*?)\s*(=|$)') {
    foreach ($n in ($Matches[1] -split ',')) { $n = $n.Trim(); if ($n) { $order.Add($n); if (-not $declLine.ContainsKey($n)) { $declLine[$n] = $i } } }
  }
}
"top-level locals: $($order.Count) (limit 200)"
# function bodies end at the next line that is exactly "end" in column 0
foreach ($f in $funcs) {
  $e = $f.start; while ($e -lt $lines.Length -and $lines[$e] -ne 'end') { $e++ }
  $body = ($lines[($f.start + 1)..$e] -join "`n") -replace '"(?:[^"\\\n]|\\.)*"', '""' -replace '--[^\n]*', ''
  $ids = @{}; foreach ($m in [regex]::Matches($body, '(?<![\.\w:])[A-Za-z_]\w*')) { $ids[$m.Value] = $true }
  $up = @($ids.Keys | Where-Object { $declLine.ContainsKey($_) -and $declLine[$_] -lt $f.start -and $_ -ne $f.name })
  $f | Add-Member -NotePropertyName ups -NotePropertyValue $up.Count
  $f | Add-Member -NotePropertyName list -NotePropertyValue (($up | Sort-Object) -join ' ')
}
$top = $funcs | Sort-Object ups -Descending | Select-Object -First 6
"most upvalues (limit 60):"
foreach ($f in $top) { "  {0,-22} {1,3}" -f $f.name, $f.ups }
if ($order.Count -ge 200) { "FAIL: too many top-level locals" }
if (($funcs | Where-Object { $_.ups -ge 60 })) { "FAIL: a function is at or over 60 upvalues" } else { "OK: under both limits" }
