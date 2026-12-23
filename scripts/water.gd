class_name Water
extends RefCounted
## Shared water model used by the diver, the surface shader and the flora:
## surface waves, a slowly veering ocean current that weakens with depth,
## wave surge near the surface and hot plumes rising from the vents.

# Gerstner waves, same as shaders/waves.gdshaderinc:
# direction (x, z), wavelength m, amplitude m
const WAVES := [
	[Vector2(0.80, 0.60), 44.0, 0.30],
	[Vector2(0.95, 0.31), 22.0, 0.17],
	[Vector2(-0.30, 0.95), 11.0, 0.085],
	[Vector2(0.70, -0.71), 6.5, 0.045],
	[Vector2(0.20, 0.98), 3.7, 0.022],
]
const WAVE_ORBIT := 2.2
static var _lowest := 1.0


## The lowest the surface ever gets, every wave in its trough: a swimmer
## deeper than this (and its margin) needs no wave_height.
static func lowest_surface() -> float:
	if _lowest > 0.0:
		_lowest = 0.0
		for w in WAVES:
			_lowest -= float(w[2])
	return _lowest


static func time() -> float:
	return Time.get_ticks_msec() * 0.001


## Gerstner displacement (x, y, z) of the surface point resting at p.
static func displacement(p: Vector2, t: float) -> Vector3:
	var d := Vector3.ZERO
	for w in WAVES:
		var dir: Vector2 = (w[0] as Vector2).normalized()
		var k := TAU / float(w[1])
		var om := sqrt(9.81 * k)
		var A := float(w[2])
		var th := k * dir.dot(p) - om * t
		var c := cos(th)
		d.x += dir.x * A * WAVE_ORBIT * c
		d.z += dir.y * A * WAVE_ORBIT * c
		d.y += A * sin(th)
	return d


## Height of the sea surface above y = 0 at (x, z).
static func wave_height(x: float, z: float, t := time()) -> float:
	var target := Vector2(x, z)
	var p := target
	for i in 3:
		var d := displacement(p, t)
		p = target - Vector2(d.x, d.z)
	return displacement(p, t).y


## Horizontal + vertical velocity of the water particles at the surface
## (wave orbits), fading with depth.
static func orbital_velocity(p: Vector3, t: float) -> Vector3:
	var v := Vector3.ZERO
	var depth := maxf(0.0, -p.y)
	for w in WAVES:
		var dir: Vector2 = (w[0] as Vector2).normalized()
		var k := TAU / float(w[1])
		var om := sqrt(9.81 * k)
		var A := float(w[2])
		var th := k * dir.dot(Vector2(p.x, p.z)) - om * t
		var e := exp(-k * depth)
		v += Vector3(dir.x * sin(th), -cos(th), dir.y * sin(th)) * (A * om * e)
	return v


## Which way the current runs at a point most of the time: over its turns and the waves.
static func usual_current(p: Vector3) -> Vector3:
	var ang := 0.7 + cos(p.z * 0.006) * 0.3
	return Vector3(cos(ang), 0.0, sin(ang))


## Velocity of the water itself at a point (m/s).
static func current_at(p: Vector3, t := time()) -> Vector3:
	var depth := maxf(0.0, -p.y)
	# ocean current: veers slowly over time and across the map
	var ang := 0.7 + sin(t * 0.021 + p.x * 0.004) * 0.6 + cos(p.z * 0.006) * 0.3
	var strength := 0.32 * exp(-depth / 45.0) + 0.06
	var c := Vector3(cos(ang), 0.0, sin(ang)) * strength
	# surge: the water moves in the waves' orbits (strongest at the surface)
	c += orbital_velocity(p, t) * 0.8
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
