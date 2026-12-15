# Generates assets/sculta/wraith.sculta with a terrifying abyssal horror silhouette
# (gaunt dragonfish-leviathan hull, 6 sunken predator eyes, double-row saber fangs,
# serrated dorsal bone blades, mandibular barbels, clawed angler lure, scythe fins).
# Edit here, then run:
#   .\tools\gen_wraith.ps1 ; .\tools\build_sculta.ps1 wraith
$ErrorActionPreference = "Stop"
$inv = [Globalization.CultureInfo]::InvariantCulture
function F([double]$v) { $v.ToString("0.####", $inv) }
$K = 1.42   # menacing apex-predator scale
function W([double]$s) { $K * 0.88 * $s / ($s + 0.42) * (1 - ($s/15.4)*($s/15.4)) }
function LAT([double]$s) {
    # wider, flattened nightmare skull hood near the front, gaunt serpentine trunk behind
    $hood = 1.0 + 0.24 * [Math]::Exp(-($s - 1.35)*($s - 1.35) / 0.85)
    (W $s) * $hood * (1 - 0.52*$s/15.2)
}
function HT([double]$s) {
    $hump = 1.0 + 0.22 * [Math]::Exp(-($s - 2.6)*($s - 2.6) / 2.0)
    (W $s) * $hump * (0.76 + 0.48*$s/15.2)
}
function Sec([double]$lat, [double]$ht, [double]$yoff, [double]$botflat, [int]$n) {
    $pts = for ($i = 0; $i -lt $n; $i++) {
        $a = $i * 2 * [Math]::PI / $n
        $sn = [Math]::Sin($a)
        $y = $ht * ((1 - $botflat) * $sn + $botflat * [Math]::Abs($sn)) + $yoff
        "(" + (F ($lat * [Math]::Cos($a))) + "," + (F $y) + ")"
    }
    "[" + ($pts -join ",") + "]"
}
function Pt([double]$x, [double]$y, [double]$z) { "(" + (F $x) + "," + (F $y) + "," + (F $z) + ")" }

$stations = 0.06,0.2,0.4,0.65,0.95,1.3,1.7,2.15,2.7,3.4,4.3,5.3,6.3,7.3,8.3,9.3,10.3,11.2,12.0,12.7,13.4,14.0,14.6,15.1
$body = ($stations | ForEach-Object { "(" + (F ($_ - 2.6)) + "," + (Sec (LAT $_) (HT $_) 0 0.16 24) + ")" }) -join ",`n  "
$jawSt = 0.25,0.48,0.75,1.1,1.5,1.9,2.35,2.7
$jaw = ($jawSt | ForEach-Object { "(" + (F ($_ - 2.7)) + "," + (Sec ((LAT $_)*0.90) 0.11 (-0.72*(HT $_) - 0.08) 0 20) + ")" }) -join ",`n  "

# Oversized razor needle fangs (outer saber row + inner trap fangs)
$ts = 0.30,0.48,0.68,0.88,1.08,1.28,1.48,1.68,1.88,2.08,2.28
$c18 = [Math]::Cos(18*[Math]::PI/180); $s18 = [Math]::Sin(18*[Math]::PI/180)
$upper = @(); $lower = @()
foreach ($s in $ts) {
    $saber = if ($s -lt 0.72) { 1.48 } else { 1.0 }
    foreach ($sx in -1, 1) {
        $lenU = (0.48 - $s*0.09) * $saber
        $upper += "cone(0.052, 0.0, " + (F $lenU) + ", segs=6, rot=(180,0,0), at=" + (Pt ($sx*(LAT $s)*0.84) (2.6-$s) (-0.64*(HT $s) - 0.14)) + ")"
        # Inner palatal trap needles
        if ($s -gt 0.55 -and $s -lt 1.95) {
            $upper += "cone(0.032, 0.0, " + (F ($lenU*0.72)) + ", segs=5, rot=(195,0,0), at=" + (Pt ($sx*(LAT $s)*0.52) (2.55-$s) (-0.58*(HT $s) - 0.10)) + ")"
        }
        $jy = -0.72*(HT $s) + 0.02; $jz = $s - 2.7
        $yr = $jy*$c18 + $jz*$s18; $zr = -$jy*$s18 + $jz*$c18 + 0.12
        $lenL = (0.42 - $s*0.075) * $saber
        $lower += "cone(0.048, 0.0, " + (F $lenL) + ", segs=6, at=" + (Pt ($sx*(LAT $s)*0.78) (-$zr) ($yr + 0.14)) + ")"
    }
}

# Glowing photophore scar rows + cheek lure nodes
$ph = @()
for ($i = 0; $i -lt 18; $i++) {
    $s = 3.0 + 0.62*$i
    foreach ($sx in -1, 1) {
        $ph += "sphere(0.068, segs=8, rings=6, at=" + (Pt ($sx*((LAT $s)+0.015)) (2.6-$s) 0.06) + ")"
        $ph += "sphere(0.048, segs=8, rings=6, at=" + (Pt ($sx*(LAT $s)*0.86) (2.6-$s) (-0.42*(HT $s))) + ")"
    }
}

# 12 tall serrated dorsal bone spines arching backwards along skull & hunched back
$crestSt = 0.75,1.15,1.55,1.95,2.40,2.90,3.45,4.05,4.70,5.40,6.15,6.95
$crest = ($crestSt | ForEach-Object {
    $spLen = 0.36 + 0.44 * [Math]::Sin([Math]::PI * ($_ - 0.5) / 7.2)
    "cone(0.11, 0.0, " + (F $spLen) + ", segs=4, rot=(-42,0,0), at=" + (Pt 0 (2.6-$_) ((HT $_) + 0.05)) + ") | scale(0.45,1,1)"
}) -join ",`n  "

# Cheek / brow horn ridges & 4 sinister mandibular barbels
$hornsArr = @()
$hornsArr += "cone(0.12, 0.0, 0.65, segs=5, rot=(-58,-28,0), at=" + (Pt (-(LAT 1.2)*0.78) 1.45 ((HT 1.2)*0.78)) + ")"
$hornsArr += "cone(0.12, 0.0, 0.65, segs=5, rot=(-58,28,0), at=" + (Pt ((LAT 1.2)*0.78) 1.45 ((HT 1.2)*0.78)) + ")"
$hornsArr += "cone(0.09, 0.0, 0.55, segs=5, rot=(-62,-36,0), at=" + (Pt (-(LAT 1.9)*0.86) 0.75 ((HT 1.9)*0.66)) + ")"
$hornsArr += "cone(0.09, 0.0, 0.55, segs=5, rot=(-62,36,0), at=" + (Pt ((LAT 1.9)*0.86) 0.75 ((HT 1.9)*0.66)) + ")"
$horns = $hornsArr -join ",`n  "

# Ragged, torn dorsal / ventral / scythe caudal & pectoral fins
$dBase = @(); $dTop = @()
for ($i = 0; $i -lt 32; $i++) { $s = 2.9 + 0.38*$i; $dBase += "(" + (F (2.6-$s)) + "," + (F ((HT $s)-0.08)) + ")" }
for ($i = 31; $i -ge 0; $i--) {
    $s = 2.9 + 0.38*$i
    $jag = 0.22 * [Math]::Abs([Math]::Sin($s * 5.8))
    $fh = 0.56*[Math]::Sin([Math]::PI*($s-2.9)/12.2) + $jag
    $dTop += "(" + (F (2.6-$s)) + "," + (F ((HT $s)+$fh)) + ")"
}
$vBase = @(); $vBot = @()
for ($i = 0; $i -lt 22; $i++) { $s = 6.0 + 0.4*$i; $vBase += "(" + (F (2.6-$s)) + "," + (F (-0.72*(HT $s)+0.06)) + ")" }
for ($i = 21; $i -ge 0; $i--) {
    $s = 6.0 + 0.4*$i
    $vh = 0.36*[Math]::Sin([Math]::PI*($s-6.0)/8.6) + 0.12*[Math]::Abs([Math]::Sin($s*6.2))
    $vBot += "(" + (F (2.6-$s)) + "," + (F (-0.72*(HT $s)-$vh)) + ")"
}

$skin = 'mat("wraith_skin", color=(0.032,0.038,0.048), metallic=0.25, roughness=0.38)'
$bone = 'mat("bone", color=(0.82,0.78,0.66), roughness=0.36)'
$fin = 'mat("fin", color=(0.04,0.07,0.09), metallic=0.1, roughness=0.32, emissive=(0.04,0.02,0.02))'

$out = @"
# VENT WRAITH (HORROR OVERHAUL) -- GENERATED by tools/gen_wraith.ps1.
# One continuous nightmare hull (Sculta Z-up, +Y = forward = Godot -Z).

body = loft([
  $body])
  | rot(90,0,0) | smooth(70)
  | $skin

jaw = loft([
  $jaw])
  | rot(-18,0,0) | move(0,0,0.12) | rot(90,0,0) | smooth(70)
  | mat("wraith_belly", color=(0.24,0.06,0.07), metallic=0.05, roughness=0.45)

upper = [
  $($upper -join ",`n  ")]
  | $bone
lower = [
  $($lower -join ",`n  ")]
  | mat("bone_jaw", color=(0.84,0.79,0.66), roughness=0.36)

# Six sunken glowing abyssal predator eyes (3 menacing pairs!)
eyes = [
  sphere(0.15, segs=14, rings=10, at=$(Pt (-(LAT 0.95)*0.92) 1.65 ((HT 0.95)*0.30))),
  sphere(0.15, segs=14, rings=10, at=$(Pt ((LAT 0.95)*0.92) 1.65 ((HT 0.95)*0.30))),
  sphere(0.105, segs=12, rings=8, at=$(Pt (-(LAT 1.48)*0.95) 1.12 ((HT 1.48)*0.36))),
  sphere(0.105, segs=12, rings=8, at=$(Pt ((LAT 1.48)*0.95) 1.12 ((HT 1.48)*0.36))),
  sphere(0.078, segs=10, rings=8, at=$(Pt (-(LAT 1.98)*0.96) 0.62 ((HT 1.98)*0.24))),
  sphere(0.078, segs=10, rings=8, at=$(Pt ((LAT 1.98)*0.96) 0.62 ((HT 1.98)*0.24)))]
  | mat("eye", color=(0.04,0.01,0.01), roughness=0.04, emissive=(1.0,0.16,0.08))

crest = [
  $crest,
  $horns]
  | $bone

# Gnarled glowing angler stalk + twin horror lure hooks dangling in front of jaws
stalk = [
  tube(bezier([(0,0.7,0.85),(0,1.5,2.05),(0,2.85,2.35),(0,3.35,1.82)], segs=24), r=0.058),
  tube(bezier([(-0.45,1.35,-0.55),(-1.05,0.65,-1.25),(-1.45,-0.55,-1.65)], segs=14), r=0.04),
  tube(bezier([(0.45,1.35,-0.55),(1.05,0.65,-1.25),(1.45,-0.55,-1.65)], segs=14), r=0.04),
  tube(bezier([(-0.62,0.55,-0.70),(-1.25,-0.45,-1.10),(-1.60,-1.85,-1.25)], segs=12), r=0.032),
  tube(bezier([(0.62,0.55,-0.70),(1.25,-0.45,-1.10),(1.60,-1.85,-1.25)], segs=12), r=0.032)]
  | $skin

lure = [
  sphere(0.24, segs=16, rings=12, at=(0,3.38,1.72)),
  cone(0.08, 0.0, 0.38, segs=6, rot=(160,0,0), at=(0,3.42,1.46)),
  sphere(0.08, segs=10, rings=8, at=(-1.45,-0.55,-1.65)),
  sphere(0.08, segs=10, rings=8, at=(1.45,-0.55,-1.65))]
  | mat("lure", color=(0.35,0.12,0.12), roughness=0.18, emissive=(1.0,0.22,0.12))

photophores = [
  $($ph -join ",`n  ")]
  | mat("photophore", color=(0.15,0.08,0.10), roughness=0.25, emissive=(0.95,0.25,0.18))

dorsal = extrude2d([$(($dBase + $dTop) -join ",")], -0.025, 0.025)
  | rot(90,0,0) | rot(0,0,90)
  | $fin
ventral = extrude2d([$(($vBase + $vBot) -join ",")], -0.022, 0.022)
  | rot(90,0,0) | rot(0,0,90)
  | $fin
caudal = extrude2d([(-11.2,0.14),(-13.2,0.85),(-15.0,1.45),(-13.8,0.12),(-15.0,-1.25),(-13.2,-0.62),(-11.2,-0.14)], -0.026, 0.026)
  | rot(90,0,0) | rot(0,0,90)
  | $fin
pect_r = extrude2d([(0.55,-0.22),(1.55,-0.80),(2.35,-1.95),(1.85,-2.15),(1.20,-1.65),(0.55,-1.25)], -0.022, 0.022)
  | rot(0,26,0) | move(0,0,-0.25)
  | $fin
pect_l = extrude2d([(-0.55,-1.25),(-1.20,-1.65),(-1.85,-2.15),(-2.35,-1.95),(-1.55,-0.80),(-0.55,-0.22)], -0.022, 0.022)
  | rot(0,-26,0) | move(0,0,-0.25)
  | $fin
"@
$path = Join-Path (Split-Path -Parent $PSScriptRoot) "assets\sculta\wraith.sculta"
[IO.File]::WriteAllText($path, $out, (New-Object Text.UTF8Encoding $false))
"wrote $path"
