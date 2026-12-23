class_name Dweller
extends MeshInstance3D
## An animal with a hole of its own in the rocks (a den of Seabed), or that does not go far from
## its place: what a Moray and the others like it have in common. ReefLife places them and lets
## them live; they are there only while the diver is within reach.

var kind := ""
var home := Vector3.ZERO     # the door of its hole, or its place
var size := 1.0
var seen := 40.0             # metres from which it is there at all
var life: ReefLife
var vel := Vector3.ZERO

var _rng := RandomNumberGenerator.new()
var _own := 0.0              # 0..1: no two of them do a thing at the same time
var _clock := 0.0
var _idle_t := 0.0
var _mood := 0
var _mood_t := 0.0
var _ray := PhysicsRayQueryParameters3D.new()


func _setup(species: String, model: String, seed_v: int, sizes: Vector2) -> void:
	kind = species
	_rng.seed = seed_v
	_own = _rng.randf()
	size = _rng.randf_range(sizes.x, sizes.y)
	mesh = Fauna.mesh(model)
	top_level = true
	visible = false
	visibility_range_end = seen + 2.0
	_clock = _own * 100.0
	_ray.collision_mask = 1 | 2 | WorldDecor.LIVING
	_ray.hit_back_faces = false
	set_instance_shader_parameter("dye", Vector3.ONE * _rng.randf_range(0.90, 1.08))


func _ready() -> void:
	add_to_group("dwellers")


func kind_name() -> String:
	return kind


func _go(mood: int, seconds: float) -> void:
	_mood = mood
	_mood_t = seconds


func _hit(a: Vector3, b: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	_ray.from = a
	_ray.to = b
	return space.intersect_ray(_ray)


## Where it is now, to know how far the diver is.
func _here() -> Vector3:
	return home


## The way out of its hole.
func front() -> Vector3:
	return Vector3.FORWARD


## The diver is within reach again: false when it cannot be there yet.
func _wake(_space: PhysicsDirectSpaceState3D) -> bool:
	return true


func _live(_delta: float, _pl: Player, _space: PhysicsDirectSpaceState3D) -> void:
	pass


func live(delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var d := _here().distance_to(pl.camera.global_position)
	if d > (seen + 3.0 if visible else seen):
		visible = false
		return
	if not visible:
		if not _wake(space):
			return
		visible = true
	_idle_t += delta
	if _idle_t < (0.0 if d < 12.0 else (0.03 if d < 24.0 else 0.06)):
		return
	delta = minf(_idle_t, 0.12)
	_idle_t = 0.0
	_clock += delta
	_mood_t -= delta
	_live(delta, pl, space)
