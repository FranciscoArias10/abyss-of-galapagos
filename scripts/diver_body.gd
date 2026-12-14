class_name DiverBody
extends Node3D
## The diver's whole body, animated with the motion-captured clips (Mixamo,
## retargeted by tools/blender/make_animations.py). Seen in the third-person
## view (V); in first person it is not drawn but still casts the diver's
## shadow. Picks the clip from what the player is doing: idle / walk / run on
## land, the swim stroke or treading water in the sea, the struggle when out of
## air, collapsing when dying, picking things up and standing up again.

var player: Player
var character: DiverCharacter
var third_person := false: set = set_third_person
var _oneshot := ""             # a clip that plays to its end before the state machine resumes
var _oneshot_end := 0.0
var _pitch := 0.0
var _off := Vector3(0, -0.8, 0)
var _hips_h := 0.94            # hip height of the skeleton at rest
var _eye_h := 1.62
var _was_dead := false


func setup(p: Player) -> void:
	player = p
	character = DiverCharacter.new()
	add_child(character)
	var sk := character.skeleton
	_hips_h = sk.get_bone_global_rest(sk.find_bone("hips")).origin.y
	_eye_h = sk.get_bone_global_rest(sk.find_bone("head")).origin.y + 0.1
	set_third_person(false)


func set_third_person(on: bool) -> void:
	third_person = on
	if character:
		character.set_shadow_only(not on)


## Plays `clip` once from `from` to `to` seconds (to <= 0: its end).
func one_shot(clip: String, from := 0.0, to := 0.0, speed := 1.0, blend := 0.25) -> void:
	_oneshot = clip
	character.play(clip, blend, speed)
	character.anim.seek(from, true)
	var len := character.anim.current_animation_length
	_oneshot_end = (to if to > 0.0 else len) - 0.05


func _process(delta: float) -> void:
	if player == null:
		return
	var anim := character.anim
	var moving_in := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var hv := Vector2(player.velocity.x, player.velocity.z)
	var hs := hv.length()
	var local_v := player.global_transform.basis.inverse() * player.velocity
	var swimming := not player.on_land and not player.in_base
	var under := swimming and not player.at_surface
	var no_air := player.oxygen <= 0.0 and under and not player.dead
	# --- clip
	if _was_dead and not player.dead:
		# back on your feet after a respawn
		_oneshot = ""
		if not swimming:
			one_shot("stand_up_alt", 0.0, 0.0, 2.2, 0.0)
	var want := ""
	var speed := 1.0
	var pose := "stand"          # stand (feet on the floor) / float (head at the camera) / swim (hips at the centre)
	if player.dead:
		if not _was_dead:
			# collapse: on land the whole fall; in the water only the going limp
			if swimming:
				one_shot("die", 2.0, 0.0, 0.55, 0.6)
			else:
				one_shot("die", 0.0, 0.0, 1.0, 0.3)
		want = "die"
		pose = "swim" if swimming else "stand"
	elif _oneshot != "":
		want = _oneshot
		pose = "stand" if not swimming else "float"
		if anim.current_animation != _oneshot or anim.current_animation_position >= _oneshot_end or moving_in.length() > 0.3:
			_oneshot = ""
	if want == "":
		if no_air:
			want = "struggle"
			speed = 1.4
			pose = "float"
		elif swimming:
			if player.swim_effort > 0.25 and hs + absf(player.velocity.y) > 0.6:
				want = "swim"
				speed = clampf(player.swim_effort * (1.6 if player.sprinting else 1.15), 0.5, 1.8)
				pose = "swim"
			else:
				want = "tread"
				pose = "float"
		else:
			if hs < 0.35:
				want = "idle_sad" if player.health < 35.0 else "idle"
			elif local_v.z > 0.4 and absf(local_v.z) > absf(local_v.x):
				want = "run_back"
				speed = clampf(hs / 3.4, 0.5, 1.4)
			elif hs < 3.3:
				want = "walk"
				speed = clampf(hs / 1.73, 0.6, 1.9)
			else:
				want = "run"
				speed = clampf(hs / 5.8, 0.7, 1.4)
		character.play(want, 0.3, speed)
	elif want != "die" and _oneshot == "":
		character.play(want, 0.3, speed)
	_was_dead = player.dead
	# --- placement: feet on the floor, head at the camera, or hips at the centre
	var off := Vector3(0, -0.8, 0)
	var pitch := 0.0
	match pose:
		"float":
			off = Vector3(0, player.head.position.y - _eye_h, 0)
		"swim":
			off = Vector3(0, -_hips_h * 0.72, 0)
			# the body follows the direction of travel (diving / rising)
			var v := player.velocity
			if v.length() > 0.5:
				pitch = clampf(atan2(v.y, maxf(Vector2(v.x, v.z).length(), 0.01) * (1.0 if local_v.z <= 0.0 else -1.0)), -1.2, 1.2)
			if player.dead:
				pitch = 0.0
	var k := 1.0 - exp(-5.0 * delta)
	_off = _off.lerp(off, k)
	_pitch = lerpf(_pitch, pitch, k)
	transform = Transform3D(Basis(Vector3.RIGHT, _pitch), Vector3.ZERO)
	character.position = _off
