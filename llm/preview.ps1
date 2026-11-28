# Renders Nova's screen in several situations to PNGs and puts them on one contact sheet.
# Usage: .\preview.ps1 [-Pack nova_llm] [-Out folder] [-Sheet path.png] [-Width 318 -Height 212]
param([string]$Pack = 'nova_llm', [string]$Out = (Join-Path $env:TEMP 'nova_preview'), [string]$Sheet,
      [int]$Width = 318, [int]$Height = 212,
      [string]$LuaDir = $(if ($env:NOVA_LUA_DLL_DIR) { $env:NOVA_LUA_DLL_DIR } else { 'C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\bin\win64' }))
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $root = Split-Path $here -Parent
New-Item -ItemType Directory -Force $Out | Out-Null
Get-ChildItem $Out -Filter *.png | Remove-Item
$src = [IO.File]::ReadAllText("$root\$Pack.lua")
$hook = "`n__NOVA = { history = function() return history end, gen = function() return gen end, progress = function() return netProgress end }`n"
[IO.File]::WriteAllText("$Out\pack_preview.lua", $src + $hook, (New-Object Text.UTF8Encoding $false))
[IO.File]::WriteAllText("$Out\cfg.lua", "PREVIEW_OUT = [[$Out]]`nPREVIEW_W, PREVIEW_H = $Width, $Height`n")
& "$here\luarun.exe" $LuaDir "$here\ti_stub.lua" "$Out\cfg.lua" "$Out\pack_preview.lua" "$here\preview.lua"
if ($LASTEXITCODE -ne 0) { throw "preview failed" }

if ($Sheet) {
  Add-Type -AssemblyName System.Drawing
  $files = @(Get-ChildItem $Out -Filter *.png | Sort-Object Name)
  $cols = 2; $tw = $Width * 2; $th = $Height * 2; $label = 26; $pad = 16
  $rows = [math]::Ceiling($files.Count / $cols)
  $bmp = New-Object Drawing.Bitmap ($cols * ($tw + $pad) + $pad), ($rows * ($th + $label + $pad) + $pad)
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.Clear([Drawing.Color]::FromArgb(40, 40, 46))
  $g.InterpolationMode = 'HighQualityBicubic'
  $g.TextRenderingHint = 'AntiAlias'
  $font = New-Object Drawing.Font 'Segoe UI', 12
  for ($i = 0; $i -lt $files.Count; $i++) {
    $x = $pad + ($i % $cols) * ($tw + $pad); $y = $pad + [math]::Floor($i / $cols) * ($th + $label + $pad)
    $name = ($files[$i].BaseName -replace '^\d+_', '') -replace '_', ' '
    $g.DrawString($name, $font, [Drawing.Brushes]::White, $x, $y)
    $img = [Drawing.Image]::FromFile($files[$i].FullName)
    $g.DrawImage($img, $x, $y + $label, $tw, $th)
    $img.Dispose()
  }
  $bmp.Save($Sheet, [Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
  "sheet: $Sheet ($($files.Count) screens)"
}
