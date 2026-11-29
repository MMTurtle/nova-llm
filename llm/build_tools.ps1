# Compiles the PC tools from their C# source with the compiler that comes with Windows (.NET Framework 4).
#   gru.exe      trains, benchmarks and exports the GRU brains
#   luarun.exe   runs Nova's script on the PC for the tests and previews
#   nova_pc.exe  opens Nova in a window on the PC (see "Nova on PC.cmd")
# Usage: .\build_tools.ps1
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { throw "C# compiler not found at $csc" }
Push-Location $here
try {
  & $csc /nologo /optimize+ /unsafe /out:gru.exe gru.cs
  if ($LASTEXITCODE) { throw 'gru.cs failed to compile' }
  & $csc /nologo /r:System.Drawing.dll /out:luarun.exe luarun.cs luaengine.cs
  if ($LASTEXITCODE) { throw 'luarun.cs failed to compile' }
  & $csc /nologo /target:winexe /r:System.Drawing.dll /r:System.Windows.Forms.dll /out:nova_pc.exe nova_pc.cs luaengine.cs
  if ($LASTEXITCODE) { throw 'nova_pc.cs failed to compile' }
  'built gru.exe, luarun.exe and nova_pc.exe'
} finally { Pop-Location }
