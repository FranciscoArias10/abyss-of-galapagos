# Regenerates the seabed assets with Blender 5.3: tileable sand PBR maps and the
# layered volcanic rock formations (tools/blender/make_volcanic_rocks.py).
# Usage: .\tools\blender_pipeline\run_all.ps1
$ErrorActionPreference = "Stop"
$blender = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
$dir = $PSScriptRoot

Write-Host "=== Step 1/2: Baking 1024x1024 Tileable Seafloor Sand PBR Maps ===" -ForegroundColor Cyan
& $blender --background --factory-startup --python (Join-Path $dir "build_seafloor_sand.py")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "=== Step 2/2: Modelling the 11 layered volcanic rock GLBs ===" -ForegroundColor Cyan
& $blender --background --factory-startup --python (Join-Path $dir "..\blender\make_volcanic_rocks.py")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "=== Blender 5.3 PBR Pipeline Complete! ===" -ForegroundColor Green
