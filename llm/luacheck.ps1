# Rough static checks for a Lua 5.1 script (no interpreter available here):
#  1. identifiers that are never declared and are not known globals (typos / missing locals)
#  2. top-level locals referenced on lines BEFORE their declaration (they would resolve to nil globals)
#  3. block balance
param([Parameter(Mandatory)][string]$Path)
$src = [IO.File]::ReadAllText((Resolve-Path $Path)) -replace "`r", ""

# blank out long strings, comments and quoted strings, keeping line structure
$code = [regex]::Replace($src, '(?s)\[(=*)\[.*?\]\1\]', { param($m) ($m.Value -replace '[^\n]', ' ') })
$code = [regex]::Replace($code, '--[^\n]*', '')
$code = [regex]::Replace($code, '"(?:[^"\\\n]|\\.)*"', '""')
$code = [regex]::Replace($code, "'(?:[^'\\\n]|\\.)*'", "''")
$lines = $code -split "`n"

$keywords = 'and break do else elseif end false for function if in local nil not or repeat return then true until while' -split ' '
$globals = 'platform timer on math string table coroutine toolpalette collectgarbage ipairs pairs tonumber tostring type pcall error print unpack select next rawget rawset setmetatable getmetatable assert var cursor image class D2Editor' -split ' '

# collect declarations: name -> first line number
$decl = @{}
function Add-Decl($names, $ln) { foreach ($n in ($names -split '[,\s]+')) { if ($n -match '^[A-Za-z_]\w*$' -and -not $decl.ContainsKey($n)) { $decl[$n] = $ln } } }
$topDecl = @{}
for ($i = 0; $i -lt $lines.Count; $i++) {
  $l = $lines[$i]; $ln = $i + 1
  foreach ($m in [regex]::Matches($l, '\blocal\s+function\s+(\w+)')) { Add-Decl $m.Groups[1].Value $ln }
  foreach ($m in [regex]::Matches($l, '\blocal\s+((?!function\b)[\w\s,]+?)\s*(=|$)')) { Add-Decl $m.Groups[1].Value $ln }
  foreach ($m in [regex]::Matches($l, '\bfunction\b[^(]*\(([^)]*)\)')) { Add-Decl $m.Groups[1].Value $ln }
  foreach ($m in [regex]::Matches($l, '\bfor\s+([\w\s,]+?)\s+in\b')) { Add-Decl $m.Groups[1].Value $ln }
  foreach ($m in [regex]::Matches($l, '\bfor\s+(\w+)\s*=')) { Add-Decl $m.Groups[1].Value $ln }
  if ($l -match '^local\s+function\s+(\w+)') { if (-not $topDecl.ContainsKey($Matches[1])) { $topDecl[$Matches[1]] = $ln } }
  elseif ($l -match '^local\s+([\w\s,]+?)\s*(=|$)') { foreach ($n in ($Matches[1] -split '[,\s]+')) { if ($n -and -not $topDecl.ContainsKey($n)) { $topDecl[$n] = $ln } } }
}

# 1. undeclared identifiers
$undeclared = @{}
for ($i = 0; $i -lt $lines.Count; $i++) {
  $l = $lines[$i]
  foreach ($m in [regex]::Matches($l, '(?<![\w.:])([A-Za-z_]\w*)')) {
    $n = $m.Groups[1].Value
    if ($keywords -contains $n -or $globals -contains $n -or $decl.ContainsKey($n)) { continue }
    $after = $l.Substring($m.Index + $n.Length)
    $before = $l.Substring(0, $m.Index)
    if ($after -match '^\s*=[^=]' -and $before -match '(\{|,)\s*$') { continue }   # table key in constructor
    if ($after -match '^\s*=[^=]' -and $before -match '^\s*$' -and $l -match '^\s*\w+\s*=') { }      # plain assignment: still report
    if (-not $undeclared.ContainsKey($n)) { $undeclared[$n] = $i + 1 }
  }
}
"== undeclared identifiers (not local, not a known global):"
$undeclared.GetEnumerator() | Sort-Object Value | ForEach-Object { "   $($_.Key) (first at line $($_.Value))" }

# 2. top-level locals used before their declaration line
"== top-level locals referenced before they are declared:"
foreach ($kv in $topDecl.GetEnumerator()) {
  $n = $kv.Key; $at = $kv.Value
  for ($i = 0; $i -lt $at - 1; $i++) {
    $l = $lines[$i]
    if ([regex]::IsMatch($l, "(?<![\w.:])$n(?!\w)")) {
      # skip if this name is also declared locally earlier/inside (shadowing) - report for manual review
      $shadow = $decl.ContainsKey($n) -and $decl[$n] -lt $at
      "   $n declared at line $at, used at line $($i + 1)$(if ($shadow) { ' (also declared earlier: check shadowing)' }) : $($l.Trim())"
      break
    }
  }
}

# 3. block balance
$open = ([regex]::Matches($code, '\b(function|do|then|repeat)\b')).Count
$elif = ([regex]::Matches($code, '\belseif\b')).Count
$ends = ([regex]::Matches($code, '\bend\b')).Count + ([regex]::Matches($code, '\buntil\b')).Count
"== blocks: expected $($open - $elif) closers, found $ends"
