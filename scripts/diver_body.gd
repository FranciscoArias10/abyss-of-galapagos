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
## the point between the eyes, in the model's rest pose (skeleton space), and
## the two joints of the neck that carry it: the base of the neck and the skull's
const EYE_REST := Vector3(0.0, 1.687, -0.073)
const NECK_REST := Vector3(0.0, 1.503, 0.042)
const SKULL_REST := Vector3(0.0, 1.575, -0.032)
## swimming flat underwater, looking ahead: where the shoulders sit relative to
## the camera (what the neck gives with the head tipped back, a touch closer)
const SWIM_SHOULDERS := Vector3(0.0, -0.1, 0.16)
## head-up crawl at the water surface: shoulders sit right at the waterline
const SURFACE_SHOULDERS := Vector3(0.0, -0.20, 0.10)
const WATER_FILL := 2.2        # how much the glow of the water lights the suit in the shade
const TORCH_FILL := Vector3(0.050, 0.052, 0.050)   # ...and the rock of a cave, with what it sends back of the torch

@export_group("Body Posture & Blending")
@export var pitch_smoothing := 6.0         # body pitch follow rate (1/s)
@export var offset_smoothing := 12.0       # body-to-camera alignment smoothing (1/s)
@export var surface_crawl_pitch := 0.20    # slight head-up angle (rad) so legs stay submerged
@export var surface_back_recline := 0.16   # gentle backward recline (rad) when sculling backward
@export var anim_blend_time := 0.28        # cross-fade duration between Mixamo clips (s)

var player: Player
var character: DiverCharacter
var third_person := false: set = set_third_person
var current_pose := "stand"    # stand / air / float / surface_crawl / surface_back / swim
var swim_view := 0.0           # 0 .. 1 underwater breaststroke (DiverArms turns the stroke into view)
var swim_turn := 0.0           # how far (rad, + up), from how the neck is bent
var cam_follow := 0.0          # 0 camera at the player's head .. 1 camera at the body's eyes (falling, getting up)
var _oneshot := ""             # a clip that plays to its end before the state machine resumes
var _oneshot_end := 0.0
var _pitch := 0.0
var _off := Vector3(0, -0.8, 0)
var _was_dead := false
var _chest := -1
var _shoulders := []
var _eye_in_chest := Vector3.ZERO
var _chest_rest_inv := Transform3D.IDENTITY
var _wet := 0.0                # 0 the feet on the floor place the body .. 1 the neck does (in the water, in the air)
var _flat := 0.0               # 0 .. 1 swimming flat (SWIM_SHOULDERS / SURFACE_SHOULDERS)
var _struggle := 0.0           # 0 .. 1 out of air
var _fill := Vector3(-1, 0, 0)


func setup(p: Player) -> void:
	player = p
	character = DiverCharacter.new()
	character.scale = Vector3.ONE * SCALE
	add_child(character)
	character.set_casts_shadow(true)
	var sk := character.skeleton
	_chest = sk.find_bone("chest")
	_shoulders = [sk.find_bone("upper_arm.L"), sk.find_bone("upper_arm.R")]
	_chest_rest_inv = sk.get_bone_global_rest(_chest).affine_inverse()
	_eye_in_chest = _chest_rest_inv * EYE_REST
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


## The eyes with the head turned `flex` radians from the chest's own forward (up
## is +, chin to chest is -), in the model's rest pose: half the turn is made at
## the base of the neck and the rest at the skull, so with the chin down the eyes
## come forward over the chest instead of sinking into the collar.
static func eye_at(flex: float) -> Vector3:
	return NECK_REST + Basis(Vector3.RIGHT, flex * 0.5) * (SKULL_REST - NECK_REST) \
			+ Basis(Vector3.RIGHT, flex) * (EYE_REST - SKULL_REST)


func _process(delta: float) -> void:
	if player == null:
		return
	var anim := character.anim
	var moving_in := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var hv := Vector2(player.velocity.x, player.velocity.z)
	var hs := hv.length()
	var local_v := player.global_transform.basis.inverse() * player.velocity
	var airborne := player.is_airborne()
	var in_water := player.env_state == Player.EnvState.UNDERWATER or player.env_state == Player.EnvState.SURFACE
	var under := player.env_state == Player.EnvState.UNDERWATER
	var no_air := player.oxygen <= 0.0 and under and not player.dead
	# --- clip selection
	if _was_dead and not player.dead:
		# back on your feet after a respawn
		_oneshot = ""
		if not in_water and not airborne:
			one_shot("stand_up_alt", 0.0, 0.0, 2.2, 0.0)
	var want := ""
	var speed := 1.0
	var blend := anim_blend_time
	var pose := "stand"          # stand / air / float / surface_crawl / surface_back / swim
	var sinking := player.sinking
	if sinking:
		# dying in the water: the legs tread less and less until they hang (DiverArms does the hands)
		want = "tread"
		speed = lerpf(0.9, 0.06, smoothstep(0.4, Player.DROWN_LIMP + 0.6, player.sink_t()))
		blend = 0.6
		pose = "float"
		_oneshot = ""
	elif player.dead:
		if not _was_dead:
			one_shot("die", 0.0, 0.0, 1.0, 0.3)   # collapse
		want = "die"
	elif _oneshot != "":
		want = _oneshot
		pose = "stand" if not in_water else "float"
		if anim.current_animation != _oneshot or anim.current_animation_position >= _oneshot_end or moving_in.length() > 0.3:
			_oneshot = ""
	if want == "":
		if no_air:
			want = "struggle"
			speed = 1.4
			pose = "float"
		elif airborne:
			# airborne (breaching out of water, cliff jump, falling): upright athletic
			# posture; DiverArms layers dynamic balance & leg tuck — never swim in air
			want = "tread"
			speed = 0.25
			blend = 0.22
			pose = "air"
		elif player.env_state == Player.EnvState.SURFACE:
			if player.swim_effort > 0.22 and hs > 0.35:
				if local_v.z > 0.35 and absf(local_v.z) > absf(local_v.x) * 0.8:
					# backward surface swimming: upright-reclined sculling
					want = "tread"
					speed = clampf(0.65 + hs / Player.SWIM_SPEED * 0.7, 0.6, 1.35)
					pose = "surface_back"
				else:
					# forward / diagonal surface swimming: prone crawl torso + IK crawl & flutter kick
					want = "swim"
					speed = clampf(0.55 + hs / Player.SWIM_SPEED * 0.75, 0.5, 1.55)
					pose = "surface_crawl"
			else:
				want = "tread"
				speed = clampf(0.75 + hs * 0.15, 0.7, 1.15)
				pose = "float"
		elif under:
			if player.swim_effort > 0.22 and player.velocity.length() > 0.45:
				want = "swim"
				var spd_n := clampf(player.velocity.length() / Player.SWIM_SPEED, 0.35, 1.75)
				speed = clampf(lerpf(player.swim_effort, spd_n, 0.55) * (1.45 if player.sprinting else 1.15), 0.45, 1.85)
				pose = "swim"
			else:
				want = "tread"
				speed = 0.85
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
		character.play(want, blend, speed)
	elif want != "die" and _oneshot == "":
		character.play(want, blend, speed)
	current_pose = pose
	_was_dead = player.dead
	# --- body pitch follows travel underwater, stays head-up at surface, and reacts to fall velocity in air
	var pitch := 0.0
	if not player.dead:
		match pose:
			"swim":
				var v := player.velocity
				var spd := v.length()
				if spd > 0.4:
					var horiz := maxf(Vector2(v.x, v.z).length(), 0.25)
					var climb := atan2(v.y, horiz)
					# swimming backward underwater: a gentle tilt instead. Only when most of
					# the way is backward: a current drifting a rising diver is not
					var back := smoothstep(0.35, 0.7, local_v.z / spd)
					pitch = lerpf(clampf(climb, -1.15, 1.42), clampf(-climb * 0.4, -0.45, 0.45), back) * smoothstep(0.4, 1.4, spd)
			"surface_crawl":
				# head up at the waterline, hips and flutter-kicking legs submerged
				pitch = surface_crawl_pitch
			"surface_back":
				# upright with a subtle backward recline while sculling
				pitch = surface_back_recline
			"air":
				# subtle athletic lean: open when rising/breaching, leaning slightly forward while falling
				pitch = clampf(player.velocity.y * 0.022, -0.18, 0.14)
	elif sinking:
		# leaning back towards the light, then going down on the back
		pitch = lerpf(1.3, 1.6, smoothstep(1.0, Player.DROWN_LIMP + 2.4, player.sink_t()))
	# the stroke is only turned into view underwater (never in the surface crawl or the air)
	swim_view = move_toward(swim_view, 1.0 if pose == "swim" and not player.dead and not third_person else 0.0, delta * 3.5)
	var k := 1.0 - exp(-pitch_smoothing * delta)
	_pitch = lerpf(_pitch, pitch, k)
	transform = Transform3D(Basis(Vector3.RIGHT, _pitch), Vector3.ZERO)
	# --- placement: the body's eyes at the camera. On land the feet stay on
	# the floor (only the horizontal follows), so looking down you see your
	# chest, your legs and your feet stride under you. In the water and in the
	# air the body hangs from the head: the neck bends as far as the view is
	# turned from the chest, so rising with the chin down shows chest, belly and
	# kicking legs. Swimming flat and looking ahead, the shoulders sit just below
	# and behind the camera so strokes sweep through the view cleanly. Falling
	# down, getting up or picking something up, the camera follows the eyes
	# instead (cam_follow).
	var follow := (player.dead and not sinking) or _oneshot == "stand_up_alt" or _oneshot == "pick_up"
	cam_follow = move_toward(cam_follow, 1.0 if follow else 0.0, delta * (3.0 if follow else 1.5))
	var target := transform.basis.inverse() * player.head.position
	var sk := character.skeleton
	var eye_now := character.transform.basis * (sk.get_bone_global_pose(_chest) * _eye_in_chest)
	_struggle = move_toward(_struggle, 1.0 if want == "struggle" else 0.0, delta * 2.5)
	target += Vector3(0, -0.05, 0.2) * smoothstep(0.0, 1.0, _struggle)   # the flailing arms stay off the camera
	var off := target - eye_now
	if pose == "stand":
		# Lower body smoothly with crouch_t while keeping feet planted on the ground
		off.y = -0.8 - 0.34 * player.crouch_t
		# Shift the upright body slightly rearward relative to the eyes so looking
		# down shows the solid front of the wetsuit chest & legs instead of the neck cut
		if not third_person:
			off.z += 0.11 + 0.05 * player.crouch_t
	if follow:   # the body does its own move; the camera goes with it
		_off = character.position
		_wet = 0.0
		return
	# hanging from the head: exact every frame, the clip already moves smoothly
	var chest := character.transform.basis * (sk.get_bone_global_pose(_chest) * _chest_rest_inv).basis
	var gaze := transform.basis.inverse() * (player.head.transform.basis * Vector3.FORWARD)
	var flex := atan2(gaze.dot(chest.y), -gaze.dot(chest.z))
	flex = clampf(flex + TAU if flex < -2.2 else flex, -1.4, 1.9)   # what a neck can do
	# the captured stroke reaches along the body, a little low: turned so it passes
	# before the eyes wherever they look, and left alone with the chin on the chest
	swim_turn = maxf(flex - 1.07, -0.75) * smoothstep(-0.9, -0.2, flex)
	var hung := target - character.transform.basis * (sk.get_bone_global_pose(_chest) * (_chest_rest_inv * eye_at(flex)))
	_flat = move_toward(_flat, 1.0 if pose == "swim" or pose == "surface_crawl" else 0.0, delta * 4.0)
	if _flat > 0.0:
		var sh := (sk.get_bone_global_pose(_shoulders[0]).origin + sk.get_bone_global_pose(_shoulders[1]).origin) * 0.5
		var sh_off := SURFACE_SHOULDERS if player.env_state == Player.EnvState.SURFACE else SWIM_SHOULDERS
		hung = hung.lerp(target + sh_off - character.transform.basis * sh, _flat * smoothstep(0.35, 1.15, flex))
	_wet = move_toward(_wet, 0.0 if pose == "stand" else 1.0, delta * 4.0)
	_off = hung if _wet >= 1.0 else _off.lerp(off, 1.0 - exp(-offset_smoothing * delta))
	character.position = _off.lerp(hung, _wet * _wet * (3.0 - 2.0 * _wet))
	# light off the bright sand and water all around, on the suit's shaded side
	var fill := Vector3.ZERO
	if in_water and Game.instance and Game.instance.env:
		var c := Game.instance.env.fog_light_color
		c = c.lerp(Color(c.v, c.v, c.v), 0.55)
		fill = Vector3(c.r, c.g, c.b) * WATER_FILL * player.submersion * (1.0 - 0.94 * player.in_the_dark)
		if player.flashlight.visible:
			fill += TORCH_FILL * player.in_the_dark
	if fill.distance_squared_to(_fill) > 0.00002:
		_fill = fill
		character.set_fill(fill)
