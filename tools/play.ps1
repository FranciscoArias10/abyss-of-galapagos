# Play the latest committed version of the game from a separate copy
# (C:\Users\admin\Desktop\juego_jugar), so work in progress in the main
# folder never breaks or blocks a play session.
#   .\tools\play.ps1          -> update the copy to the last commit on main and play
$ErrorActionPreference = "Stop"
$godot = "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
$proj = Split-Path -Parent $PSScriptRoot
$copy = Join-Path (Split-Path -Parent $proj) "juego_jugar"

Write-Host "Abyss of Galapagos - preparando la ultima version..." -ForegroundColor Cyan
if (-not (Test-Path (Join-Path $copy "project.godot"))) {
	git -C $proj worktree prune
	git -C $proj worktree add --detach $copy main | Out-Null
	Write-Host "Primera vez: importando recursos (tarda un poco)..." -ForegroundColor Yellow
} else {
	git -C $copy checkout -q -f --detach main
}
$rev = git -C $copy log -1 --format="%h  %s"
Write-Host "Version: $rev"
# import new/changed assets so the game starts with everything ready
& $godot --headless --path $copy --import 2>&1 | Out-Null
Write-Host "Iniciando el juego..." -ForegroundColor Green
Start-Process -FilePath $godot -ArgumentList @("--path", "`"$copy`"")
