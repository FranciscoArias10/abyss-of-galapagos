class_name DevMenu
extends CanvasLayer
## Developer Debug Menu toggled via F9 (grant materials/food, test suit damage,
## restore vitals, toggle fly mode, teleport to test zones).

static var instance: DevMenu

var is_open := false
var _root: Control
var _status_lbl: Label


func _ready() -> void:
	instance = self
	layer = 45
	_build()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UIStyle.theme()
	_root.visible = false
	add_child(_root)

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -390
	panel.offset_right = -24
	panel.offset_top = 72
	panel.offset_bottom = 692
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.04, 0.02, 0.90)
	sb.border_color = Color(1.0, 0.72, 0.22, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var title := Label.new()
	title.text = "DEV MENU [F9]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	hdr.add_child(title)
	var xbtn := Button.new()
	xbtn.icon = HudIcons.tex("close", 16)
	xbtn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xbtn.custom_minimum_size = Vector2(36, 30)
	xbtn.add_theme_font_size_override("font_size", 14)
	xbtn.pressed.connect(close)
	hdr.add_child(xbtn)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.82))
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status_lbl)

	_add_btn(vb, "+50 Materiales (Ti / Cu / Qz)", func():
		var pl := Game.instance.player
		pl.inventory["titanium"] = int(pl.inventory.get("titanium", 0)) + 50
		pl.inventory["copper"] = int(pl.inventory.get("copper", 0)) + 50
		pl.inventory["quartz"] = int(pl.inventory.get("quartz", 0)) + 50
		Game.instance.hud.message("[DEV] +50 Titanio, Cobre y Cuarzo", HUD.GOOD)
		_refresh()
	)
	_add_btn(vb, "+10 de cada comida marina", func():
		var pl := Game.instance.player
		for food: String in Player.FOOD_ITEMS:
			pl.inventory[food] = int(pl.inventory.get(food, 0)) + 10
		Game.instance.hud.message("[DEV] +10 algas, ostras, erizos y langostinos", HUD.GOOD)
		_refresh()
	)
	_add_btn(vb, "Restaurar Todo 100% (HP / Hambre / O₂ / Traje)", func():
		var pl := Game.instance.player
		pl.health = 100.0
		pl.hunger = 100.0
		pl.suit_integrity = 100.0
		pl.stamina = 100.0
		pl.oxygen = pl.max_oxygen()
		Game.instance.hud.message("[DEV] Estadísticas restauradas al 100%", HUD.GOOD)
		_refresh()
	)
	_add_btn(vb, "Simular Mordida (-35 HP, -35% Traje, Hambre 30%)", func():
		var pl := Game.instance.player
		pl.take_damage(35.0, "Dev Test", true)
		pl.damage_suit(35.0)
		pl.hunger = minf(pl.hunger, 30.0)
		_refresh()
	)
	_add_btn(vb, "Alternar Modo Vuelo (también ñ×3)", func():
		Game.instance.player.toggle_fly_mode()
		_refresh()
	)
	_add_btn(vb, "Alternar Máscara [G]", func():
		Game.instance.player.toggle_mask(not Game.instance.player.mask_worn, false)
		_refresh()
	)
	_add_btn(vb, "TP: Playa Seca (probar agacharse y máscara)", func():
		var pl := Game.instance.player
		pl.global_position = Vector3(52.0, Terrain.height_at(52.0, 0.0) + 1.0, 0.0)
		pl.velocity = Vector3.ZERO
		close()
	)
	_add_btn(vb, "TP: Arrecife Somero (Spawn)", func():
		var pl := Game.instance.player
		pl.global_position = Game.SPAWN
		pl.velocity = Vector3.ZERO
		close()
	)
	_add_btn(vb, "TP: Islote Camaño (jardín de algas)", func():
		var pl := Game.instance.player
		pl.global_position = Camano.DOOR
		pl.velocity = Vector3.ZERO
		pl.set_look(Camano.DOOR_YAW, -0.14)
		close()
	)
	_add_btn(vb, "TP: Cerca del Vent Wraith", func():
		var g := Game.instance
		if not g.wraiths.is_empty():
			var w: VentWraith = g.wraiths[0]
			g.player.global_position = w.global_position + Vector3(18.0, 2.0, 0.0)
			g.player.velocity = Vector3.ZERO
			close()
	)


func _add_btn(parent: VBoxContainer, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 13)
	b.custom_minimum_size = Vector2(0, 34)
	b.pressed.connect(cb)
	parent.add_child(b)


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	var g := Game.instance
	if g == null or g.player == null or (g.menu and g.menu.mode != GameMenu.Mode.NONE):
		return
	is_open = true
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.visible = false
	var g := Game.instance
	var other_open := (InventoryUI.instance and InventoryUI.instance.is_open) or (MapView.instance and MapView.instance.is_open) or (g and g.menu and g.menu.mode != GameMenu.Mode.NONE)
	if not other_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _refresh() -> void:
	var g := Game.instance
	if g == null or g.player == null:
		return
	var pl := g.player
	_status_lbl.text = "HP:%d  Hambre:%d  Traje:%d%%  O₂:%d/%d  Fly:%s  Máscara:%s\nTi:%d  Cu:%d  Qz:%d  Alga:%d  Ostra:%d  Erizo:%d  Langostino:%d" % [
		int(pl.health), int(pl.hunger), int(pl.suit_integrity), int(pl.oxygen), int(pl.max_oxygen()),
		"ON" if pl.fly_mode else "OFF", "ON" if pl.mask_worn else "OFF",
		int(pl.inventory.get("titanium", 0)), int(pl.inventory.get("copper", 0)), int(pl.inventory.get("quartz", 0)),
		int(pl.inventory.get("sea_lettuce", 0)), int(pl.inventory.get("edible_clam", 0)),
		int(pl.inventory.get("green_urchin", 0)), int(pl.inventory.get("slipper_lobster", 0)),
	]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dev_menu"):
		toggle()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if is_open:
		_refresh()
