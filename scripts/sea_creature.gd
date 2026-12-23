class_name SeaCreature
extends Node3D
## Ambient large sea life: hammerhead sharks, eagle rays, green turtles, groupers and sea lions.
## Each wanders between random points around its home area at a depth band,
## turns smoothly, banks into turns and drives the creature shader's swim
## phase from its speed. Rays and turtles give the diver some room; a grouper
## comes to have a look at him, a sea lion to play.

const KINDS := {
	# speed m/s, turn rate, swim freq, altitude above floor [min, max], shy distance
	"shark": [2.2, 0.9, 3.2, Vector2(4.0, 22.0), 0.0],
	"ray": [1.4, 0.8, 2.4, Vector2(1.5, 7.0), 5.0],
	"turtle": [0.9, 0.7, 1.6, Vector2(1.5, 10.0), 3.5],
	"grouper": [0.6, 1.1, 3.0, Vector2(0.6, 2.4), 0.8],
	"sea_lion": [2.4, 2.6, 4.4, Vector2(0.9, 7.5), 0.8],
}
const MODELS := {"shark": "hammerhead", "ray": "eagle_ray", "turtle": "turtle", "grouper": "grouper", "sea_lion": "sea_lion"}
const SIZES := {"shark": Vector2(0.85, 1.15), "ray": Vector2(0.8, 1.2), "turtle": Vector2(0.9, 1.25), "grouper": Vector2(0.8, 1.15), "sea_lion": Vector2(0.80, 1.08)}
const ROOM := {"grouper": 0.6, "sea_lion": 0.85}     # metres it keeps from the rocks; the others 1.45
const SUPPLE := {"grouper": 0.7, "sea_lion": 1.25}   # radians their body bends at most into a turn
enum {ROAM, VISIT, BREATHE}
const FLESH := 32            # the physics layer of the bodies of the animals: the diver bumps into them

var kind := "shark"
var home := Vector3.ZERO
var radius := 60.0
var vel := Vector3.ZERO
var target := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _body: MeshInstance3D
var _phase := 0.0
var _retarget := 0.0
var _bank := 0.0
var _turn := 0.0
var _cfg: Array
var _ray := PhysicsRayQueryParameters3D.new()   # sensor against the rocks and the seabed (layer 1)
var _idle_t := 0.0   # time since an unseen creature last moved
var _mood := ROAM    # of a grouper or a sea lion
var _mood_t := 0.0   # seconds until it may change
var _rest := 0.0     # seconds it stays where it is
var _air := 0.0      # seconds until a sea lion has to go up to breathe
var _clock := 0.0
var _ring := 1.0     # which way round the diver
var _spin := 0.0     # how far it has rolled over, and is going to
var _spin_v := 0.0
var _spin_to := 0.0
var _spin_t := 0.0
var _bubbles: GPUParticles3D
var _bubble_t := 0.0
var _curl := Vector2.ZERO     # how the body is bent (to its right and up)
var _was_fwd := Vector3.ZERO


## Gives an animal a body of this shape, `at` its middle, that goes where it goes.
static func flesh(of: Node3D, shape: Shape3D, at := Vector3.ZERO) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Flesh"
	body.sync_to_physics = false
	body.collision_layer = FLESH
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = at
	body.add_child(cs)
	of.add_child(body)
	body.process_mode = Node.PROCESS_MODE_DISABLED
	return body


## Out of the diver's reach a body is no part of the physics.
static func wake(body: AnimatableBody3D, near: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	if body.process_mode != mode:
		body.process_mode = mode


func setup(k: String, home_pos: Vector3, seed_v: int, area := 60.0) -> void:
	kind = k
	home = home_pos
	radius = area
	_rng.seed = seed_v
	_cfg = KINDS[kind]
	position = home_pos
	_phase = _rng.randf() * TAU
	_ray.collision_mask = 1 | WorldDecor.LIVING
	_ray.hit_back_faces = false   # from inside a rock (spawned there) it can swim out


func _ready() -> void:
	add_to_group("sea_creatures")
	_body = MeshInstance3D.new()
	add_child(_body)
	_body.mesh = Fauna.mesh(MODELS[kind])
	scale = Vector3.ONE * _rng.randf_range((SIZES[kind] as Vector2).x, (SIZES[kind] as Vector2).y)
	_body.visibility_range_end = 140.0
	if kind == "sea_lion":
		_air = _rng.randf_range(15.0, 80.0)
		_clock = _rng.randf() * 100.0
		_bubbles = AssetFactory.make_bubbles(34, 3.2, 0.055, Vector3(0.05, 0.03, 0.05), 0.35)
		_bubbles.position = Vector3(0.0, 0.05, -0.98)
		_body.add_child(_bubbles)
	_pick_target()
	vel = (target - position).normalized() * float(_cfg[0])


func _pick_target() -> void:
	var p := home
	var g := Terrain.height_at(p.x, p.z)
	for i in 10:   # stay in the water: no targets on the islands or in the shallows
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * radius
		p = home + Vector3(cos(a) * r, 0, sin(a) * r)
		g = Terrain.height_at(p.x, p.z)
		if g < -5.0 and (kind != "shark" or Camano.edge(p.x, p.z) > 3.0):   # the garden is for quiet animals
			break
	if g >= -5.0:
		p = home
		g = Terrain.height_at(p.x, p.z)
	var alt: Vector2 = _cfg[3]
	p.y = minf(g + _rng.randf_range(alt.x, alt.y), -3.0)
	target = p
	_retarget = _rng.randf_range(12.0, 25.0)


func _process(delta: float) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	var far := pl != null and pl.global_position.distance_to(global_position) > 160.0
	visible = not far
	if far:
		# out of sight: keeps wandering, four times a second
		_idle_t += delta
		if _idle_t < 0.25:
			return
		delta = _idle_t
	_idle_t = 0.0
	_retarget -= delta
	if _retarget <= 0.0 or global_position.distance_to(target) < (1.0 if kind == "grouper" else 4.0):
		_pick_target()
		if kind == "grouper":
			_rest = _rng.randf_range(4.0, 16.0)
	var speed: float = _cfg[0]
	var desired := (target - global_position).normalized() * speed
	if kind == "grouper":
		desired = _idle_about(delta, pl)
	elif kind == "sea_lion":
		desired = _play(delta, pl, far)
	# shy creatures veer away from the diver
	var shy: float = _cfg[4]
	if pl and shy > 0.0:
		var away := global_position - pl.global_position
		var d := away.length()
		if d < shy * 2.0:
			desired += away.normalized() * speed * 1.6 * (1.0 - d / (shy * 2.0))
	# Look-ahead terrain & solid rock avoidance: steer cleanly around islands, boulders, and habitat
	var dir_n := desired.normalized() if desired.length_squared() > 0.001 else Vector3.FORWARD
	var ahead := global_position + dir_n * 4.8
	var g_ahead := Terrain.height_fast(ahead.x, ahead.z)
	var room: float = ROOM.get(kind, 1.45)
	if g_ahead > -3.8 or WorldDecor.is_blocked(ahead.x, ahead.z, room + 0.15, ahead.y):
		var tn := Terrain.normal_fast(ahead.x, ahead.z)
		var away_slope := Vector3(tn.x, 0.0, tn.z)
		if away_slope.length_squared() < 0.01 or g_ahead <= -3.8:
			away_slope = dir_n.cross(Vector3.UP)
		desired = (away_slope.normalized() * 0.85 + Vector3(0.0, 0.28, 0.0)).normalized() * speed
		_retarget = minf(_retarget, 0.5)
	# ray sensors against the real collision: a rock face ahead turns the swim
	# along it (cave and tunnel walls, roofs and overhangs, which the footprint
	# columns can't tell), and below no step ever crosses a face
	var space: PhysicsDirectSpaceState3D = null if far else get_world_3d().direct_space_state
	var body_r := 0.6 + 0.25 * speed if room > 1.0 else room * 0.75
	if space:
		_ray.from = global_position
		_ray.to = global_position + dir_n * (3.0 + speed * 1.2)
		var hit := space.intersect_ray(_ray)
		if not hit.is_empty():
			var hn: Vector3 = hit["normal"]
			desired = (desired.slide(hn) + hn * speed * 0.6).normalized() * speed
			_retarget = minf(_retarget, 1.0)
	vel = vel.lerp(desired, 1.0 - exp(-float(_cfg[1]) * delta))
	var p := global_position + vel * delta
	var alt: Vector2 = _cfg[3]
	# Solid rock & habitat collision resolution
	var pushed := WorldDecor.push_out_of_rocks(p, room)
	if pushed.distance_squared_to(p) > 0.0001:
		var defl := (pushed - p).normalized()
		p = pushed
		vel = (vel - defl * minf(0.0, vel.dot(defl)) * 1.4).normalized() * speed
	var base: Base = Game.instance.base if Game.instance else null
	if base and base.is_point_inside(p):
		var away_b := Vector3(global_position.x - p.x, 0.25, global_position.z - p.z).normalized()
		p = global_position + away_b * speed * delta
		vel = away_b * speed
	var g := Terrain.height_fast(p.x, p.z)
	if g > -3.2:   # hard water-only barrier: never beach or clip into sand slopes
		var tn := Terrain.normal_fast(p.x, p.z)
		var push_dir := Vector3(tn.x, 0.0, tn.z)
		if push_dir.length_squared() < 0.01:
			push_dir = Vector3(home.x - p.x, 0.0, home.z - p.z)
		push_dir = push_dir.normalized()
		p.x = global_position.x + push_dir.x * maxf(speed * delta, 0.2)
		p.z = global_position.z + push_dir.z * maxf(speed * delta, 0.2)
		vel = push_dir * speed
		g = Terrain.height_fast(p.x, p.z)
		_retarget = 0.0
	var fwd_h := Vector3(vel.x, 0.0, vel.z)
	fwd_h = fwd_h.normalized() if fwd_h.length_squared() > 0.001 else Vector3.FORWARD
	var g_nose := Terrain.height_fast(p.x + fwd_h.x * 2.0, p.z + fwd_h.z * 2.0)
	var min_y := maxf(g, g_nose) + alt.x
	# the waves only matter within reach of the lowest the surface gets; a sea lion puts its nose out
	var under := 1.35 if kind != "sea_lion" else (0.02 if _mood == BREATHE else 0.6)
	var max_y := 999.0 if p.y < Water.lowest_surface() - 1.4 else Water.wave_height(p.x, p.z) - under
	if p.y < min_y:
		p.y = min_y
		vel.y = maxf(vel.y, 0.0)
	if p.y > max_y:
		p.y = maxf(min_y, max_y)
		vel.y = minf(vel.y, 0.0)
	if space:
		var step := p - global_position
		var sl := step.length()
		if sl > 0.0001:
			var sd := step / sl
			_ray.from = global_position
			_ray.to = p + sd * body_r
			var sh := space.intersect_ray(_ray)
			if not sh.is_empty():
				var hn: Vector3 = sh["normal"]
				p = global_position + sd * maxf(0.0, ((sh["position"] as Vector3) - global_position).dot(sd) - body_r)
				vel = vel.slide(hn)
				# the body's width off that face too, not only its nose: sliding
				# along a wall at a glancing angle would creep up to it
				_ray.from = p
				_ray.to = p - hn * body_r
				var bh := space.intersect_ray(_ray)
				if not bh.is_empty():
					p = (bh["position"] as Vector3) + hn * body_r
	if not has_meta("freeze_speed"):   # test screenshots hold the pose
		global_position = p
	if far:
		return
	# orientation + banking into turns
	var old_fwd := -global_transform.basis.z
	if vel.length() > 0.05 and not has_meta("freeze_speed"):
		var fwd := vel.normalized()
		var steep := 0.85 if kind == "sea_lion" else (0.2 if kind == "grouper" else 0.45)
		var min_fy := -0.05 if p.y < maxf(g, g_nose) + (2.0 if room > 1.0 else 0.9) else -steep
		fwd.y = clampf(fwd.y, min_fy, steep)
		var yaw_rate := old_fwd.signed_angle_to(fwd, Vector3.UP) / maxf(delta, 0.001)
		_bank = lerpf(_bank, clampf(-yaw_rate * (0.9 if kind == "ray" else (0.08 if kind == "grouper" else 0.4)), -0.6, 0.6), 1.0 - exp(-2.0 * delta))
		_turn = lerpf(_turn, clampf(yaw_rate * 0.6, -0.5, 0.5), 1.0 - exp(-3.0 * delta))
		var b := Basis.looking_at(fwd.normalized(), Vector3.UP)
		b = b.rotated(fwd.normalized(), _bank)
		global_transform.basis = global_transform.basis.orthonormalized().slerp(b, 1.0 - exp(-(5.0 if kind == "sea_lion" else 2.5) * delta)).scaled(scale)
	var spd := vel.length()
	_phase += delta * float(_cfg[2]) * (0.55 + 0.45 * spd / speed)
	var amount := clampf(0.6 + spd / speed * 0.4, 0.5, 1.2)
	if kind == "grouper":
		amount = clampf(0.22 + 0.85 * spd / speed, 0.2, 1.1)
	elif kind == "sea_lion":
		# a few strokes of its fore flippers, then it glides
		amount *= lerpf(0.30, 1.15, smoothstep(-0.35, 0.35, sin(_phase * 0.23)))
		_roll_over(delta)
	if SUPPLE.has(kind):
		# as it turns, so it bends, whichever side it has uppermost
		var fwd_now := -global_transform.basis.z.normalized()
		var swing := (fwd_now - _was_fwd) / maxf(delta, 0.001) if _was_fwd != Vector3.ZERO else Vector3.ZERO
		_was_fwd = fwd_now
		var own := _body.global_transform.basis.orthonormalized().inverse() * swing
		var bend := Vector2(own.x, own.y) * _body.mesh.get_aabb().size.z * scale.x / maxf(spd, 0.6)
		_curl = _curl.lerp(bend.limit_length(SUPPLE[kind]), 1.0 - exp(-6.0 * delta))
		_body.set_instance_shader_parameter("curl", _curl)
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", amount)
	_body.set_instance_shader_parameter("turn", _turn if kind == "shark" else 0.0)


# ----------------------------------------------------------------- what they are up to

## A grouper hangs in the water for a while, ambles on to another place and hangs there. A
## diver who comes by is worth a look: it faces him and follows him at a distance.
func _idle_about(delta: float, pl: Player) -> Vector3:
	var speed := float(_cfg[0])
	_mood_t -= delta
	_rest -= delta
	if pl:
		var to := pl.camera.global_position - global_position
		var d := to.length()
		if _mood == VISIT:
			if _mood_t <= 0.0 or d > 9.0:
				_mood = ROAM
				_mood_t = _rng.randf_range(12.0, 30.0)
				_rest = 0.0
				_pick_target()
			else:
				return to / d * (speed * clampf((d - 2.0) * 0.8, 0.0, 1.0) + 0.06)
		elif _mood_t <= 0.0 and d < 6.0:
			_mood = VISIT
			_mood_t = _rng.randf_range(8.0, 16.0)
	if _rest > 0.0:
		return -global_transform.basis.z.normalized() * 0.03
	return (target - global_position).normalized() * speed


## A sea lion cruises about, goes up to breathe, and cannot leave a diver alone: it comes and
## circles him, now over and now under, rolling as it goes, blows its bubbles at him and is off.
func _play(delta: float, pl: Player, far: bool) -> Vector3:
	var speed := float(_cfg[0])
	var p := global_position
	var on := (target - p).normalized() * speed * 0.7
	if far or pl == null:
		return on
	_clock += delta
	_mood_t -= delta
	_air -= delta
	if _mood == BREATHE:
		var up := Water.wave_height(p.x, p.z) - 0.06 - p.y
		if up < 0.3:
			_rest -= delta
			if _rest <= 0.0:
				_air = _rng.randf_range(45.0, 95.0)
				_mood = ROAM
				_mood_t = _rng.randf_range(1.0, 5.0)
				_pick_target()
		var flat := Vector3(on.x, 0.0, on.z).normalized()
		return flat * speed * (0.22 if up < 0.3 else 0.5) + Vector3.UP * clampf(up * 1.6, -0.5, speed * 0.75)
	if _air <= 0.0:
		_mood = BREATHE
		_rest = _rng.randf_range(2.5, 5.0)
		return on
	var off := p - pl.camera.global_position
	var d := off.length()
	if _mood == ROAM:
		if _mood_t <= 0.0 and d < 16.0 and pl.submersion > 0.4:
			_mood = VISIT
			_mood_t = _rng.randf_range(16.0, 32.0)
			_ring = 1.0 if _rng.randf() < 0.5 else -1.0
			_spin_t = _rng.randf_range(1.5, 4.0)
			_bubble_t = _rng.randf_range(2.0, 6.0)
		return on
	if _mood_t <= 0.0 or d > 24.0:
		_mood = ROAM
		_mood_t = _rng.randf_range(8.0, 20.0)
		_pick_target()
		return on
	var side := Vector3(off.x, 0.0, off.z)
	var r := maxf(side.length(), 0.01)
	side /= r
	var want := 2.3 + 0.8 * sin(_clock * 0.47)
	var go := (side.cross(Vector3.UP) * _ring - side * clampf((r - want) * 1.4 + 0.35, -1.3, 1.6)).normalized() * speed * (0.72 + 0.28 * sin(_clock * 0.83))
	go.y = clampf((pl.camera.global_position.y + 0.1 + 1.0 * sin(_clock * 0.71) - p.y) * 1.4, -0.7 * speed, 0.7 * speed)
	_bubble_t -= delta
	if _bubble_t <= 0.0 and d < 5.0:
		_bubble_t = _rng.randf_range(5.0, 12.0)
		_bubbles.restart()
		Audio.play("bubbles", -19.0, 0.2)
	return go


## Every few seconds it rolls right round or swims on its back for a while, oftener at play.
func _roll_over(delta: float) -> void:
	_spin_t -= delta * (1.0 if _mood == VISIT else 0.35)
	if _spin_t <= 0.0 and _mood != BREATHE:
		var turned := absf(sin(_spin_to * 0.5)) > 0.5      # it is on its back
		var whole := not turned and _rng.randf() < 0.5
		_spin_to += (TAU if whole else PI) * (1.0 if _rng.randf() < 0.5 or turned else -1.0)
		_spin_t = _rng.randf_range(1.4, 2.8) if not turned and not whole else _rng.randf_range(3.0, 7.5)
	elif _mood == BREATHE and absf(sin(_spin_to * 0.5)) > 0.5:
		_spin_to += PI
	_spin_v = lerpf(_spin_v, clampf((_spin_to - _spin) * 3.5, -4.6, 4.6), 1.0 - exp(-7.0 * delta))
	_spin += _spin_v * delta
	_body.rotation.z = _spin


# ----------------------------------------------------------------- for FaunaTest

## Where its body is, from the snout to the tail, how thick it is and what it is up to.
func spine() -> PackedVector3Array:
	var box := _body.mesh.get_aabb()
	var pts := PackedVector3Array()
	for k in 4:
		pts.append(global_transform * Vector3(0.0, 0.0, lerpf(box.position.z, box.end.z * 0.85, k / 3.0)))
	return pts


func girth() -> float:
	return _body.mesh.get_aabb().size.y * 0.35 * scale.x


func kind_name() -> String:
	return kind


func doing() -> String:
	return ["roam", "visit", "breathe"][_mood]
