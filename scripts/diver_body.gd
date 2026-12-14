class_name DiverBody
extends Node3D
## The diver's whole body, animated with the motion-captured clips (Mixamo,
## retargeted by tools/blender/make_animations.py). The game is played in
## first person *inside* this body: the camera sits at its eyes and the head
## is not drawn, so you see your own arms swim, your legs and feet walk when
## you look down, and the whole diver casts its shadow. DiverArms lays the
## hand gestures (reading the watch, wiping the mask, grabbing) on top of the
## clips. Picks the clip from what the player is doing: idle / walk / run on
## land, the swim stroke or treading water in the sea, the struggle when out
## of air, collapsing when dying, picking things up and standing up again.

## the model is a little taller than the player's eye height (Player.EYE_Y +
## 0.8 above the feet): scaled so its eyes are at the camera
const SCALE := 0.9
## the point between the eyes, in the model's rest pose (skeleton space)
const EYE_REST := Vector3(0.0, 1.687, -0.073)
## swimming flat: where the shoulders sit relative to the camera
const SWIM_SHOULDERS := Vector3(0.0, -0.1, 0.16)

var player: Player
var character: DiverCharacter
var third_person := false: set = set_third_person
var swim_view := 0.0          # 0 .. 1 swimming flat (DiverArms raises the stroke into view)
var cam_follow := 0.0          # 0 camera at the player's head .. 1 camera at the body's eyes (falling, getting up)
var _oneshot := ""             # a clip that plays to its end before the state machine resumes
var _oneshot_end := 0.0
var _pitch := 0.0
var _off := Vector3(0, -0.8, 0)
var _was_dead := false
var _chest := -1
var _shoulders := []
var _eye_in_chest := Vector3.ZERO


func setup(p: Player) -> void:
	player = p
	character = DiverCharacter.new()
	character.scale = Vector3.ONE * SCALE
	add_child(character)
	character.set_casts_shadow(true)
	var sk := character.skeleton
	_chest = sk.find_bone("chest")
	_shoulders = [sk.find_bone("upper_arm.L"), sk.find_bone("upper_arm.R")]
	_eye_in_chest = sk.get_bone_global_rest(_chest).affine_inverse() * EYE_REST
	# own render layer: the head-mounted flashlight does not blow out your own
	# arms and legs right in front of it
	for mi in character.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = 2
	set_third_person(false)


func set_third_person(on: bool) -> void:
	third_person = on
	if character:
		character.first_person = not on


## Plays `clip` once from `from` to `to` seconds (to <= 0: its end).
func one_shot(clip: String, from := 0.0, to := 0.0, speed := 1.0, blend := 0.25) -> void:
	_oneshot = clip
	character.play(clip, blend, speed)
	character.anim.seek(from, true)
	var len := character.anim.current_animation_length
	_oneshot_end = (to if to > 0.0 else len) - 0.05


## The eyes of the animated body, in this node's space.
func eye_local() -> Vector3:
	var sk := character.skeleton
	return character.transform * (sk.get_bone_global_pose(_chest) * _eye_in_chest)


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
	var pose := "stand"          # stand (feet on the floor) / float (eyes at the camera) / swim (along the travel)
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
	# --- the body leans along the direction of travel when swimming
	var pitch := 0.0
	if pose == "swim" and not player.dead:
		var v := player.velocity
		if v.length() > 0.5:
			pitch = clampf(atan2(v.y, maxf(Vector2(v.x, v.z).length(), 0.01) * (1.0 if local_v.z <= 0.0 else -1.0)), -1.2, 1.2)
	if not third_person:
		character.set_fp_trunk_hidden(pose == "swim" and not player.dead)
	swim_view = move_toward(swim_view, 1.0 if pose == "swim" and not player.dead and not third_person else 0.0, delta * 3.0)
	var k := 1.0 - exp(-5.0 * delta)
	_pitch = lerpf(_pitch, pitch, k)
	transform = Transform3D(Basis(Vector3.RIGHT, _pitch), Vector3.ZERO)
	# --- placement: the body's eyes at the camera. On land the feet stay on
	# the floor (only the horizontal follows), so looking down you see your
	# chest, your legs and your feet stride under you. Swimming flat, the
	# camera is a little ahead of the eyes so the stroke sweeps through the
	# view. Falling down, getting up or picking something up, the camera
	# follows the eyes instead (cam_follow).
	var follow := player.dead or _oneshot == "stand_up_alt" or _oneshot == "pick_up"
	cam_follow = move_toward(cam_follow, 1.0 if follow else 0.0, delta * (3.0 if follow else 1.5))
	var target := transform.basis.inverse() * player.head.position
	var sk := character.skeleton
	var eye_now := character.transform.basis * (sk.get_bone_global_pose(_chest) * _eye_in_chest)
	if want == "struggle":
		target += Vector3(0, -0.05, 0.2)   # the flailing arms stay off the camera
	var off := target - eye_now
	if pose == "swim":
		# swimming flat: the shoulders just below and behind the camera, so the
		# stroke sweeps through the view (the trunk and legs, behind you, are
		# not drawn)
		var sh := (sk.get_bone_global_pose(_shoulders[0]).origin + sk.get_bone_global_pose(_shoulders[1]).origin) * 0.5
		off = target + SWIM_SHOULDERS - character.transform.basis * sh
	if pose == "stand":
		off.y = -0.8
	if follow:
		off = _off   # the body does its own move; the camera goes with it
	_off = _off.lerp(off, 1.0 - exp(-14.0 * delta))
	character.position = _off
