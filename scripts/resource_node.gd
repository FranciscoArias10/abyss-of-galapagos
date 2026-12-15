class_name ResourceNode
extends StaticBody3D
## A harvestable mineral outcrop. Aim + E to harvest.

const NAMES := {
	"titanium": "Mena de Titanio",
	"copper": "Sulfuro de Cobre",
	"quartz": "Cristal de Cuarzo",
	"sea_lettuce": "Alga Comestible (Ulva)",
	"edible_clam": "Ostra Marina Comestible",
}

var kind := "titanium"
var amount := 1
var variant := 0


func setup(k: String, v: int, rng: RandomNumberGenerator) -> void:
	kind = k
	variant = v
	amount = rng.randi_range(1, 2) if kind in ["titanium", "copper", "sea_lettuce"] else 1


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
	sh.radius = 0.9
	cs.shape = sh
	cs.position = Vector3(0, 0.3, 0)
	add_child(cs)


func display_name() -> String:
	return NAMES.get(kind, kind)


func harvest(player: Player) -> void:
	player.add_item(kind, amount)
	if Game.instance:
		Game.instance.on_resource_harvested(self)
	var burst := AssetFactory.make_particles(24, 1.2, 0.12, Color(0.8, 0.85, 0.9, 0.7),
			Vector3(0.4, 0.4, 0.4), Vector2(1.0, 3.0), Vector3(0, 0.5, 0), Vector3.UP, 180.0)
	burst.one_shot = true
	burst.explosiveness = 1.0
	get_parent().add_child(burst)
	burst.global_position = global_position + Vector3(0, 0.4, 0)
	burst.emitting = true
	get_tree().create_timer(2.0).timeout.connect(burst.queue_free)
	queue_free()
