# Tests Nova's built-in math engine (lcas.lua), the one used on calculators without a CAS.
# Usage: .\lcas_test.ps1 [-LuaDir <folder with lua_shared.dll>]
param([string]$LuaDir = $(if ($env:NOVA_LUA_DLL_DIR) { $env:NOVA_LUA_DLL_DIR } else { 'C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\bin\win64' }))
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$tmp = Join-Path $env:TEMP 'nova_lcas'; New-Item -ItemType Directory -Force $tmp | Out-Null
[IO.File]::WriteAllText("$tmp\print.lua", 'print = function(s) __print(tostring(s)) end')
[Console]::OutputEncoding = [Text.Encoding]::UTF8
& "$here\luarun.exe" $LuaDir "$tmp\print.lua" "$here\lcas.lua" "$here\lcas_test.lua"
