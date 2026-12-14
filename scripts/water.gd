class_name Water
extends RefCounted
## Shared water model used by the diver, the surface shader and the flora:
## surface waves, a slowly veering ocean current that weakens with depth,
## wave surge near the surface and hot plumes rising from the vents.

const WAVES := [
	# direction (x, z), wavelength m, amplitude m, speed m/s
	[Vector2(0.8, 0.6), 22.0, 0.22, 5.2],
	[Vector2(-0.3, 0.95), 11.0, 0.11, 3.6],
	[Vector2(0.95, -0.3), 6.5, 0.05, 2.8],
]


static func time() -> float:
	return Time.get_ticks_msec() * 0.001


## Height of the sea surface above y = 0 at (x, z).
static func wave_height(x: float, z: float, t := time()) -> float:
	var h := 0.0
	for w in WAVES:
		var d: Vector2 = w[0]
		var k := TAU / float(w[1])
		h += float(w[2]) * sin((d.x * x + d.y * z) * k - t * float(w[3]) * k)
	return h


## Velocity of the water itself at a point (m/s).
static func current_at(p: Vector3, t := time()) -> Vector3:
	var depth := maxf(0.0, -p.y)
	# ocean current: veers slowly over time and across the map
	var ang := 0.7 + sin(t * 0.021 + p.x * 0.004) * 0.6 + cos(p.z * 0.006) * 0.3
	var strength := 0.32 * exp(-depth / 45.0) + 0.06
	var c := Vector3(cos(ang), 0.0, sin(ang)) * strength
	# surge: water moves back and forth under passing waves
	var w0: Vector2 = WAVES[0][0]
	var k := TAU / float(WAVES[0][1])
	var ph := (w0.x * p.x + w0.y * p.z) * k - t * float(WAVES[0][3]) * k
	var surge := exp(-depth / 7.0) * 0.55
	c += Vector3(w0.x, 0.0, w0.y) * cos(ph) * surge + Vector3(0, sin(ph) * surge * 0.5, 0)
	# vent plumes: hot water rises
	if Game.instance:
		for v in Game.instance.vents:
			var top: Vector3 = v
			var rel := p - top
			if rel.y > -2.0 and rel.y < 25.0:
				var horiz := Vector2(rel.x, rel.z).length()
				var r := 3.0 + rel.y * 0.25
				if horiz < r * 2.0:
					c.y += 2.6 * (1.0 - smoothstep(0.0, r * 2.0, horiz)) * (1.0 - rel.y / 25.0)
	return c
