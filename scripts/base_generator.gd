class_name BaseGenerator
extends StaticBody3D
## Solar panel (output falls off with depth) or thermal generator
## (steady output, must sit next to a hydrothermal vent).

var kind := "solar"


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	var mi := MeshInstance3D.new()
	if kind == "solar":
		mi.mesh = AssetFactory.get_mesh("solar_panel", func(): return AssetFactory.solar_panel_mesh())
	else:
		mi.mesh = AssetFactory.get_mesh("thermal_gen", func(): return AssetFactory.thermal_gen_mesh())
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.5, 0.15)
		l.light_energy = 1.2
		l.omni_range = 6.0
		l.position = Vector3(0, 2.0, 0)
		add_child(l)
	add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.6, 2.4, 2.0) if kind == "solar" else Vector3(2.4, 1.9, 2.4)
	cs.shape = sh
	cs.position = Vector3(0, sh.size.y * 0.5, 0)
	add_child(cs)


func output() -> float:
	if kind == "solar":
		return 1.1 * clampf(1.0 - (-global_position.y) / 110.0, 0.0, 1.0)
	return 2.6
