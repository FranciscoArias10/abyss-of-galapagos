# Compiles every assets/sculta/*.sculta model with the Sculta CLI into
# assets/custom/<name>.glb (the game picks these up instead of the procedural
# mesh with the same id) plus a preview PNG, then reimports into Godot.
#   .\tools\build_sculta.ps1            -> build all
#   .\tools\build_sculta.ps1 wraith_head -> build one ("base_*" wildcards ok)
param([string]$Only = "")
$sculta = $env:SCULTA_EXE
if (-not $sculta) { $sculta = "C:\Users\admin\Desktop\sculta-src\sculta\target\release\sculta.exe" }
$godot = "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
$proj = Split-Path -Parent $PSScriptRoot
$src = Join-Path $proj "assets\sculta"
$out = Join-Path $proj "assets\custom"
$prev = Join-Path $src "previews"
New-Item -ItemType Directory -Force $out, $prev | Out-Null
$failed = 0
foreach ($f in Get-ChildItem $src -Filter *.sculta) {
    if ($Only -and $f.BaseName -notlike $Only) { continue }
    $glb = Join-Path $out ($f.BaseName + ".glb")
    $png = Join-Path $prev ($f.BaseName + ".png")
    $res = & $sculta eval --scene --no-strict --out $glb --render $png --view iso --size 640 $f.FullName 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { $failed++; Write-Output "FAIL $($f.Name)"; $res | Write-Output }
    else { Write-Output ("OK   {0,-18} {1}" -f $f.BaseName, ($res | Select-Object -First 1)) }
}
& $godot --headless --path $proj --import 2>&1 | Out-Null
Write-Output "Godot reimport done. Failures: $failed"
