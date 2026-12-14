# Helper: run the game (or a test) with Godot.
#   .\tools\run.ps1                      -> play the game
#   .\tools\run.ps1 -Headless --quit=300 --log
#   .\tools\run.ps1 --shot=C:/tmp/a.png --frames=120
# (game flags are forwarded after Godot's "--" separator automatically)
param([switch]$Headless, [Parameter(ValueFromRemainingArguments = $true)] $Rest)
$godot = "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
$proj = Split-Path -Parent $PSScriptRoot
$a = @("--path", $proj)
if ($Headless) { $a = @("--headless") + $a }
if ($Headless) { $a += @("--quit-after", "3000") }
if ($Rest) { $a += @("--") + $Rest }
& $godot @a 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch '^\s*$' }
