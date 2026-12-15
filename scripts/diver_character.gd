class_name DiverCharacter
extends Node3D
## The diver: a skinned body (tools/blender/make_character.py) and clothing
## items that are separate meshes on the same skeleton, so they can be put on
## and taken off independently. Each item covers some body regions; covered
## skin is not drawn so it never pokes through the clothes. In first person
## the head is not drawn (the camera sits at the eyes) and neither are the
## inner faces, so looking down you see your chest, legs and feet and never
## the inside of the body; the shadow is still the whole diver.
##
## Adding clothing later: model it in make_character.py (or any mesh skinned
## to the same bone names) as a new mesh in diver.glb, then add it to ITEMS.

enum Region { HEAD, TORSO, UPPER_ARM, FOREARM, HAND, THIGH, SHIN, FOOT }

const SCENE := preload("res://assets/characters/diver/diver.glb")
## motion-captured clips (Mixamo), retargeted by tools/blender/make_animations.py
const ANIMS := preload("res://assets/characters/diver/anims.glb")
const LOOPS := ["idle", "idle_sad", "walk", "run", "run_alt", "run_back", "swim", "tread", "struggle"]
const TEX_DIR := "res://assets/characters/diver/"
## id -> mesh node in diver.glb, wardrobe slot, body regions it covers,
## material tweaks
const ITEMS := {
	"shorts": {"mesh": "Shorts", "slot": "underwear", "covers": [], "name": "Bañador"},
	"wetsuit": {"mesh": "Wetsuit", "slot": "suit", "name": "Traje de neopreno 5 mm",
			"covers": [Region.TORSO, Region.UPPER_ARM, Region.FOREARM, Region.THIGH, Region.SHIN]},
	"gloves": {"mesh": "Gloves", "slot": "hands", "covers": [Region.HAND], "name": "Guantes de neopreno"},
	"boots": {"mesh": "Boots", "slot": "feet", "covers": [Region.FOOT], "name": "Escarpines"},
}
const DEFAULT_OUTFIT := ["shorts", "wetsuit", "gloves", "boots"]
const FIRST_PERSON_HIDDEN := [Region.HEAD]
const NEAR_TORSO := 0.115      # first person: only collar/neck right against the lens is clipped

signal outfit_changed

var skeleton: Skeleton3D
var worn := {}                 # slot -> item id
var first_person := false: set = set_first_person
var _fp_trunk := false          # first person, swimming flat: only the arms are drawn
var _parts := {}               # mesh node name -> MeshInstance3D
var anim: AnimationPlayer      # plays the clips of anims.glb on this skeleton
static var _lib: AnimationLibrary
static var _mats := {}         # mesh node name -> ShaderMaterial (shared look)


func _init() -> void:
	var model := SCENE.instantiate() as Node3D
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_parts[String(mi.name)] = mi
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.name == "Eyes":
			var em := StandardMaterial3D.new()
			em.albedo_texture = load(TEX_DIR + "eyes_albedo.png")
			em.roughness = 0.15
			mi.material_override = em
		else:
			# per-instance material: hidden regions differ between characters
			mi.material_override = _material(String(mi.name)).duplicate()
	for id in DEFAULT_OUTFIT:
		wear(id)
	anim = AnimationPlayer.new()
	model.add_child(anim)
	anim.root_node = NodePath("..")
	anim.add_animation_library("", library())


## The clips, shared by every character. Loops are flagged here (glTF has no
## loop flag).
static func library() -> AnimationLibrary:
	if _lib == null:
		_lib = AnimationLibrary.new()
		var src := ANIMS.instantiate()
		var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		for n in ap.get_animation_list():
			var a: Animation = ap.get_animation(n).duplicate()
			a.loop_mode = Animation.LOOP_LINEAR if LOOPS.has(String(n)) else Animation.LOOP_NONE
			_lib.add_animation(n, a)
		src.free()
	return _lib


## Cross-fades to a clip (keeps playing it if it is already on) at `speed`.
func play(clip: String, blend := 0.3, speed := 1.0) -> void:
	if anim.current_animation != clip:
		anim.play(clip, blend)
	anim.speed_scale = speed


## Lets the diver cast its shadow (off by default, e.g. for previews).
func set_casts_shadow(on: bool) -> void:
	for mi: MeshInstance3D in _parts.values():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refresh()


static func _material(part: String) -> ShaderMaterial:
	if not _mats.has(part):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/character.gdshader")
		var base := TEX_DIR + part.to_lower()
		m.set_shader_parameter("albedo_tex", load(base + "_albedo.png"))
		m.set_shader_parameter("normal_tex", load(base + "_normal.png"))
		m.set_shader_parameter("rough_tex", load(base + "_rough.png"))
		# the baked neoprene / rubber read too light under water
		m.set_shader_parameter("brightness", {"Wetsuit": 0.6, "Gloves": 0.85, "Boots": 0.85, "Body": 0.8}.get(part, 1.0))
		if part == "Body":
			m.set_shader_parameter("subsurface", 0.1)
			m.set_shader_parameter("specular_amount", 0.35)
			m.set_shader_parameter("rim_amount", 0.05)
		_mats[part] = m
	return _mats[part]


## Puts on an item (replacing whatever was in its slot).
func wear(id: String) -> void:
	if not ITEMS.has(id):
		push_warning("unknown clothing item " + id)
		return
	var slot: String = ITEMS[id]["slot"]
	worn[slot] = id
	_refresh()


## Takes off whatever is in a slot ("suit", "hands", "feet", "underwear").
func take_off(slot: String) -> void:
	worn.erase(slot)
	_refresh()


func is_worn(id: String) -> bool:
	return worn.values().has(id)


func set_first_person(on: bool) -> void:
	first_person = on
	_refresh()


## First person, swimming flat: the trunk and legs are behind the camera and
## not drawn, only the arms.
func set_fp_trunk_hidden(on: bool) -> void:
	if on != _fp_trunk:
		_fp_trunk = on
		_refresh()


func part(mesh_name: String) -> MeshInstance3D:
	return _parts.get(mesh_name)


func _mask(regions: Array) -> int:
	var m := 0
	for r in regions:
		m |= 1 << int(r)
	return m


func _refresh() -> void:
	var fp := _mask(FIRST_PERSON_HIDDEN) if first_person else 0
	if first_person and _fp_trunk:
		fp |= _mask([Region.TORSO, Region.THIGH, Region.SHIN, Region.FOOT])
	var covered := 0
	for slot in worn:
		covered |= _mask(ITEMS[worn[slot]]["covers"])
	for id in ITEMS:
		var mi: MeshInstance3D = _parts.get(ITEMS[id]["mesh"])
		if mi == null:
			continue
		mi.visible = is_worn(id)
		(mi.material_override as ShaderMaterial).set_shader_parameter("hidden_regions", fp)
		(mi.material_override as ShaderMaterial).set_shader_parameter("front_only", first_person)
		(mi.material_override as ShaderMaterial).set_shader_parameter("near_torso", NEAR_TORSO if first_person else 0.0)
	var body: MeshInstance3D = _parts.get("Body")
	if body:
		(body.material_override as ShaderMaterial).set_shader_parameter("hidden_regions", covered | fp)
		(body.material_override as ShaderMaterial).set_shader_parameter("front_only", first_person)
		(body.material_override as ShaderMaterial).set_shader_parameter("near_torso", NEAR_TORSO if first_person else 0.0)
	if _parts.has("Eyes"):
		var b: MeshInstance3D = _parts.get("Body")
		(_parts["Eyes"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if first_person else (b.cast_shadow if b else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	outfit_changed.emit()
