# Draws jokes_preview.png: one screen of each joke version, made by running it in nova_pc.exe's
# self-test (the screen after it answers "what is photosynthesis").
# Usage: .\jokes_preview.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$here = $PSScriptRoot; $root = Split-Path $here -Parent
$order = 'pirate', 'caveman', 'brainrot', 'olde', 'sarcastic', 'cat', 'dramatic', 'wrong'
$shots = @()
foreach ($p in $order) {
  $out = Join-Path $env:TEMP "nova_joke_$p"
  $proc = Start-Process -Wait -PassThru -FilePath "$here\nova_pc.exe" -ArgumentList '--selftest', "$root\jokes\nova_$p.lua", $out
  if ($proc.ExitCode -ne 0) { throw "self-test failed for $p" }
  $shots += "$out\3_answer.png"
}
$cols, $scale, $gap = 4, 2, 16
$w0 = 318 * $scale; $h0 = 212 * $scale
$rows = [math]::Ceiling($shots.Count / $cols)
$bmp = New-Object Drawing.Bitmap ($cols * $w0 + ($cols + 1) * $gap), ($rows * $h0 + ($rows + 1) * $gap)
$g = [Drawing.Graphics]::FromImage($bmp)
$g.Clear([Drawing.Color]::FromArgb(36, 36, 44))
$g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'
for ($i = 0; $i -lt $shots.Count; $i++) {
  $img = [Drawing.Image]::FromFile($shots[$i])
  $x = $gap + ($i % $cols) * ($w0 + $gap); $y = $gap + [math]::Floor($i / $cols) * ($h0 + $gap)
  $g.DrawImage($img, $x, $y, $w0, $h0)
  $img.Dispose()
}
$g.Dispose()
$bmp.Save("$root\jokes_preview.png", [Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
"wrote jokes_preview.png"
