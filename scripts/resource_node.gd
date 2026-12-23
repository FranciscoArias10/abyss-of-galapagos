class_name ResourceNode
extends StaticBody3D
## A harvestable mineral outcrop. Aim + E to harvest. What there is to eat is a SeaFood.

const GRAB := 64              # physics layer of what can be aimed at but never stands in the way

const NAMES := {
	"titanium": "Mena de Titanio",
	"copper": "Sulfuro de Cobre",
	"quartz": "Cristal de Cuarzo",
	"sea_lettuce": "Alga Comestible (Ulva)",
	"edible_clam": "Ostra Perlera",
	"green_urchin": "Erizo Verde",
	"slipper_lobster": "Langostino de Galápagos",
}

var kind := "titanium"
var amount := 1
var variant := 0
var settled := false


func setup(k: String, v: int, rng: RandomNumberGenerator) -> void:
	kind = k
	variant = v
	amount = rng.randi_range(1, 2) if kind in ["titanium", "copper"] else 1


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	add_to_group("harvestable")
	var mi := MeshInstance3D.new()
	mi.mesh = AssetFactory.get_mesh("ore_%s_%d" % [kind, variant], func(): return AssetFactory.ore_mesh(kind, 800 + variant))
	mi.visibility_range_end = 68.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.7
	cs.shape = sh
	cs.position = Vector3(0, 0.3, 0)
	add_child(cs)


## Stands the outcrop on free seabed, where it was spawned or a few metres from there:
## clear of the rocks, leaning a little with the ground. WorldDecor calls it as it
## fills the chunk, while Seabed's probes are those of that chunk.
func settle() -> void:
	settled = true
	var at := Vector2(position.x, position.z)
	var home := (at / Terrain.CHUNK).floor()
	for k in 40:
		var q := at + Vector2.from_angle(k * 2.4) * sqrt(k) * 1.1
		if (q / Terrain.CHUNK).floor() != home or Terrain.normal_at(q.x, q.y).y < 0.7:
			continue
		var spot := Seabed.ground_anchor(q.x, q.y, 0.42, 0.6, 3.0, 0.0)
		if not spot.is_empty():
			transform = Transform3D(Seabed.basis_up(spot["up"], rotation.y, 1.0), spot["pos"])
			return


func display_name() -> String:
	return NAMES.get(kind, kind)


func harvest(player: Player) -> void:
	player.add_item(kind, amount)
	_taken()
	# a wisp of what lay on it, a cloud when a stone is broken
	var small := collision_layer == GRAB
	var dust := AssetFactory.silt_puff(0.45 if small else 1.3, Color(0.46, 0.41, 0.30, 0.30) if small else Color(0.52, 0.52, 0.48, 0.42))
	get_parent().add_child(dust)
	dust.global_position = global_position + global_basis.y.normalized() * (0.05 if small else 0.3)
	dust.restart()
	get_tree().create_timer(5.0).timeout.connect(dust.queue_free)
	queue_free()


## What happens to its place: another outcrop shows up somewhere (Game).
func _taken() -> void:
	if Game.instance:
		Game.instance.on_resource_harvested(self)
