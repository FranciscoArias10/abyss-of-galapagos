class_name GalapagosShark
extends Requiem
## The Galápagos shark: a few of them share a stretch of the slope, each on its own way. It is
## curious: it comes to look at a diver, goes round him for a while, now and then nearer, and
## loses interest.

const COMPANY := 3            # so many of them look at a diver at the same time


func _choose(_pl: Player, d: float, wet: bool) -> void:
	if wet and d < 22.0 and about().filter(func(c: SeaCreature) -> bool: return c is GalapagosShark and c._mood == VISIT).size() < COMPANY:
		_go(VISIT, _rng.randf_range(18.0, 35.0))
		_ring = 1.0 if _rng.randf() < 0.5 else -1.0
	else:
		_hunt()


func _visit(_delta: float, pl: Player) -> Vector3:
	var want := 4.8 + 1.4 * sin(_clock * 0.29 + _own * 20.0) - 1.8 * smoothstep(0.6, 1.0, sin(_clock * 0.19 + _own * 7.0))
	return _circle(pl.camera.global_position, want, 0.92 + 0.14 * sin(_clock * 0.41))
