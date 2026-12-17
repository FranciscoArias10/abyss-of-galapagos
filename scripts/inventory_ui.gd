class_name InventoryUI
extends CanvasLayer
## ARK-style diegetic holographic forearm inventory, 3D rotating item slots,
## live per-slot crafting / missing-material indicator, habitat builder catalog,
## and Galápagos Marine Species Encyclopedia.

static var instance: InventoryUI

enum Tab { GEAR, HABITAT, SPECIES }

const HABITAT_INFO := [
	{"id": "room", "name": "Sala de Hábitat", "desc": "Módulo principal presurizado con aire respirable."},
	{"id": "corridor", "name": "Pasillo", "desc": "Conecta módulos y amplía la estructura del hábitat."},
	{"id": "hatch", "name": "Escotilla", "desc": "Acceso hermético para entrar y salir de la base."},
	{"id": "solar", "name": "Panel Solar", "desc": "Genera energía en aguas someras iluminadas."},
	{"id": "thermal", "name": "Generador Térmico", "desc": "Alta energía junto a fumarolas hidrotermales."},
	{"id": "reinforce", "name": "Refuerzo de Casco", "desc": "Aumenta la integridad estructural contra presión y ataques."},
]

const HOLO_SCANLINE_SHADER := """
shader_type canvas_item;
uniform float t = 0.0;
void fragment() {
	float scan = 0.94 + 0.06 * sin(UV.y * 260.0 - t * 6.0);
	float edge = smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x) * smoothstep(0.0, 0.03, UV.y) * smoothstep(1.0, 0.97, UV.y);
	float shimmer = 0.025 * sin(UV.y * 12.0 - t * 2.4);
	vec3 col = vec3(0.014, 0.070, 0.108) * scan + vec3(0.05, 0.24, 0.30) * shimmer;
	float border_glow = (1.0 - edge) * 0.22;
	COLOR = vec4(col + vec3(0.18, 0.72, 0.85) * border_glow, 0.84);
}
"""

var is_open := false
var active_tab: int = Tab.GEAR
var selected_id := "flashlight"

var _root: Control
var _rays: _HoloRays
var _panel: PanelContainer
var _scan_mat: ShaderMaterial
var _res_strip: HBoxContainer
var _grid_box: GridContainer
var _inspector_box: VBoxContainer
var _tab_buttons: Array[Button] = []
var _open_t := 0.0
var _t := 0.0


func _ready() -> void:
	instance = self
	layer = 35
	_build()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UIStyle.theme()
	_root.visible = false
	add_child(_root)

	_rays = _HoloRays.new()
	_rays.ui = self
	_rays.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_rays)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -455
	_panel.offset_right = 495
	_panel.offset_top = -355
	_panel.offset_bottom = 275
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = Color(0.015, 0.07, 0.105, 0.86)
	pstyle.border_color = Color(0.32, 0.90, 1.0, 0.80)
	pstyle.set_border_width_all(2)
	pstyle.set_corner_radius_all(12)
	pstyle.set_content_margin_all(0)
	pstyle.shadow_color = Color(0.0, 0.55, 0.72, 0.25)
	pstyle.shadow_size = 24
	_panel.add_theme_stylebox_override("panel", pstyle)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_panel)

	var scan := ColorRect.new()
	scan.set_anchors_preset(Control.PRESET_FULL_RECT)
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = HOLO_SCANLINE_SHADER
	_scan_mat = ShaderMaterial.new()
	_scan_mat.shader = sh
	scan.material = _scan_mat
	_panel.add_child(scan)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_panel.add_child(margin)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 10)
	margin.add_child(main_vb)

	# --- Compact icon-based header + resource strip (no cluttered wall of text!)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main_vb.add_child(header)

	_res_strip = HBoxContainer.new()
	_res_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_strip.add_theme_constant_override("separation", 14)
	header.add_child(_res_strip)

	var close_btn := Button.new()
	close_btn.text = "✕ [Tab]"
	close_btn.custom_minimum_size = Vector2(90, 34)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# --- 3 Tabs: Gear/Crafting 3D Grid | Habitat 3D Grid | Species Encyclopedia
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	main_vb.add_child(tabs)
	var tab_defs := [
		[Tab.GEAR, "1 · INVENTARIO Y EQUIPO"],
		[Tab.HABITAT, "2 · HÁBITAT"],
		[Tab.SPECIES, "3 · ENCICLOPEDIA MARINA"],
	]
	for td: Array in tab_defs:
		var idx: int = td[0]
		var btn := Button.new()
		btn.text = td[1]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(func(): set_tab(idx))
		tabs.add_child(btn)
		_tab_buttons.append(btn)

	# --- Split layout: Clean 3D Model Grid (left) + Selected Item Inspector (right)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	main_vb.add_child(split)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.65
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)

	_grid_box = GridContainer.new()
	_grid_box.columns = 3
	_grid_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_box.add_theme_constant_override("h_separation", 10)
	_grid_box.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid_box)

	# Right-hand detail inspector (only populates details for the clicked 3D slot!)
	var insp_panel := _card(Color(0.35, 0.90, 1.0, 0.48), 0.56)
	insp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_panel.size_flags_stretch_ratio = 1.0
	split.add_child(insp_panel)

	var insp_scroll := ScrollContainer.new()
	insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	insp_panel.add_child(insp_scroll)

	_inspector_box = VBoxContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_box.add_theme_constant_override("separation", 8)
	insp_scroll.add_child(_inspector_box)


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open(tab := -1) -> void:
	var g := Game.instance
	if g == null or g.player == null or g.player.dead:
		return
	if g.menu and g.menu.mode != GameMenu.Mode.NONE:
		return
	if MapView.instance and MapView.instance.is_open:
		MapView.instance.close()
	if g.player.builder and g.player.builder.active:
		g.player.builder.set_active(false)
	if tab >= 0:
		active_tab = clampi(tab, 0, 2)
		_default_selection_for_tab()
	is_open = true
	_root.visible = true
	g.player.arms.set_watch(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rebuild_all()
	Audio.play("ui_hover", -10.0, 0.04)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.visible = false
	var g := Game.instance
	if g and g.player and g.player.arms:
		g.player.arms.set_watch(false)
	var other_open := (DevMenu.instance and DevMenu.instance.is_open) or (MapView.instance and MapView.instance.is_open) or (g and g.menu and g.menu.mode != GameMenu.Mode.NONE)
	if not other_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Audio.play("ui_click", -12.0, 0.04)


func set_tab(tab: int) -> void:
	active_tab = clampi(tab, 0, 2)
	_default_selection_for_tab()
	Audio.play("ui_click", -12.0, 0.04)
	_rebuild_all()


func _default_selection_for_tab() -> void:
	match active_tab:
		Tab.GEAR:
			selected_id = "flashlight"
		Tab.HABITAT:
			selected_id = "hab_0"
		Tab.SPECIES:
			selected_id = String(SpeciesData.ENTRIES[0]["id"])


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var g := Game.instance
	if g == null or g.player == null or g.player.dead:
		return
	if g.menu and g.menu.mode != GameMenu.Mode.NONE:
		return
	var kc := (event as InputEventKey).physical_keycode
	if kc == KEY_TAB or kc == KEY_I:
		toggle()
		get_viewport().set_input_as_handled()
		return
	if is_open:
		if kc == KEY_1:
			set_tab(Tab.GEAR)
			get_viewport().set_input_as_handled()
		elif kc == KEY_2:
			set_tab(Tab.HABITAT)
			get_viewport().set_input_as_handled()
		elif kc == KEY_3:
			set_tab(Tab.SPECIES)
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	var g := Game.instance
	if g and g.player and g.player.dead and is_open:
		close()
	_open_t = move_toward(_open_t, 1.0 if is_open else 0.0, delta * 5.2)
	if not is_open:
		return
	if _scan_mat:
		_scan_mat.set_shader_parameter("t", _t)
	var s := _open_t * _open_t * (3.0 - 2.0 * _open_t)
	_panel.modulate.a = s
	_panel.scale = Vector2(lerpf(0.93, 1.0, s), lerpf(0.93, 1.0, s))
	_panel.pivot_offset = _panel.size * 0.5
	_rays.queue_redraw()


func _rebuild_all() -> void:
	_rebuild_resource_strip()
	for i in _tab_buttons.size():
		var sel := i == active_tab
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.42, 0.52, 0.86) if sel else Color(0.04, 0.14, 0.20, 0.65)
		sb.border_color = Color(0.45, 0.98, 1.0, 0.95) if sel else Color(0.32, 0.78, 0.90, 0.28)
		sb.set_border_width_all(2 if sel else 1)
		sb.set_corner_radius_all(7)
		sb.content_margin_top = 7
		sb.content_margin_bottom = 7
		_tab_buttons[i].add_theme_stylebox_override("normal", sb)
		_tab_buttons[i].add_theme_stylebox_override("hover", sb)
		_tab_buttons[i].add_theme_color_override("font_color", Color.WHITE if sel else Color(0.72, 0.88, 0.94))

	for c in _grid_box.get_children():
		c.queue_free()
	match active_tab:
		Tab.GEAR:
			_grid_box.columns = 3
			_populate_gear_grid()
		Tab.HABITAT:
			_grid_box.columns = 3
			_populate_habitat_grid()
		Tab.SPECIES:
			_grid_box.columns = 3
			_populate_species_grid()
	_rebuild_inspector()


func _rebuild_resource_strip() -> void:
	for c in _res_strip.get_children():
		c.queue_free()
	var pl := Game.instance.player
	for rid in ["titanium", "copper", "quartz", "sea_lettuce", "edible_clam"]:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 5)
		chip.add_child(HudIcons.rect(rid, 22))
		var qty := int(pl.inventory.get(rid, 0))
		chip.add_child(_lbl(str(qty), 16, Color(1.0, 0.92, 0.55) if qty > 0 else Color(0.55, 0.66, 0.72)))
		_res_strip.add_child(chip)


# ------------------------------------------------------------------ 3D Slots

func _populate_gear_grid() -> void:
	var pl := Game.instance.player

	# 1. Flashlight (shows next craftable tier 3D rotating model, or maxed Mk3)
	var f_next := mini(pl.flashlight_tier + 1, Player.FLASHLIGHT_TIERS.size() - 1)
	var f_maxed := pl.flashlight_tier >= Player.FLASHLIGHT_TIERS.size() - 1
	var f_cost: Dictionary = {} if f_maxed else Player.FLASHLIGHT_TIERS[f_next]["cost"]
	_add_3d_slot("flashlight", "Mk%d" % (pl.flashlight_tier + 1),
		AssetFactory.flashlight_item_mesh(f_next), 1.75,
		f_cost, "Craftear" if not f_maxed else "", "✓ Mk3" if f_maxed else "",
		func():
			if pl.craft_upgrade("flashlight", f_next):
				_rebuild_all()
	)

	# 2. Diving Mask / Oxygen (3D rotating mask/rebreather model)
	var m_next := mini(pl.mask_tier + 1, Player.MASK_TIERS.size() - 1)
	var m_maxed := pl.mask_tier >= Player.MASK_TIERS.size() - 1
	var m_cost: Dictionary = {} if m_maxed else Player.MASK_TIERS[m_next]["cost"]
	_add_3d_slot("mask", "Mk%d" % (pl.mask_tier + 1),
		AssetFactory.mask_item_mesh(m_next), 1.65,
		m_cost, "Craftear" if not m_maxed else "", "✓ Mk3" if m_maxed else "",
		func():
			if pl.craft_upgrade("mask", m_next):
				_rebuild_all()
	)

	# 3. Diving Suit Repair (3D rotating suit model; live check against 1 Ti + 1 Cu!)
	var s_full := pl.suit_integrity >= 99.5
	_add_3d_slot("suit", "%d%%" % int(pl.suit_integrity),
		AssetFactory.suit_item_mesh(), 1.55,
		{} if s_full else Player.SUIT_REPAIR_COST,
		"Reparar" if not s_full else "", "✓ 100%" if s_full else "",
		func():
			if pl.repair_suit():
				_rebuild_all()
	)

	# 4. Sea Lettuce (edible ocean food — 3D rotating model + Eat button / red 0)
	var sl_cnt := int(pl.inventory.get("sea_lettuce", 0))
	_add_food_3d_slot("sea_lettuce", "x%d" % sl_cnt, SpeciesData.preview_mesh("sea_lettuce"), 1.65, sl_cnt)

	# 5. Edible Clam (edible ocean food — 3D rotating model + Eat button / red 0)
	var ec_cnt := int(pl.inventory.get("edible_clam", 0))
	_add_food_3d_slot("edible_clam", "x%d" % ec_cnt, SpeciesData.preview_mesh("edible_clam"), 1.55, ec_cnt)

	# 6. Titanium / Copper / Quartz rotating 3D raw mineral displays (inspectable!)
	for mat_id in ["titanium", "copper", "quartz"]:
		var cnt := int(pl.inventory.get(mat_id, 0))
		var om := AssetFactory.get_mesh("ore_%s_0" % mat_id, func(): return AssetFactory.ore_mesh(mat_id, 800))
		_add_3d_slot(mat_id, "x%d" % cnt, om, 2.25, {}, "", "", Callable())


func _populate_habitat_grid() -> void:
	var pl := Game.instance.player
	for i in Builder.PIECES.size():
		var p: Dictionary = Builder.PIECES[i]
		var info: Dictionary = HABITAT_INFO[i]
		var pid: String = info["id"]
		var mesh := _habitat_preview_mesh(pid)
		var idx := i
		_add_3d_slot("hab_%d" % i, "[%d]" % (i + 1), mesh, 4.2 if pid in ["room", "corridor"] else 2.6,
			p["cost"], "Craftear", "",
			func():
				close()
				if pl.builder:
					pl.builder.open_with_piece(idx)
		)


func _populate_species_grid() -> void:
	for sp: Dictionary in SpeciesData.ENTRIES:
		var sid: String = sp["id"]
		var status: String = sp["status"]
		var col := SpeciesData.status_color(status)
		var short_tag := "COMESTIBLE" if status == "edible" else ("EN PELIGRO" if status == "endangered" else ("HOSTIL" if status == "monster" else "PROTEGIDA"))
		var cam_d := 9.5 if sid == "vent_wraith" else (3.6 if sid in ["hammerhead", "eagle_ray"] else (2.4 if sid == "turtle" else 1.55))
		_add_species_3d_slot(sid, short_tag, col, SpeciesData.preview_mesh(sid), cam_d)


func _habitat_preview_mesh(pid: String) -> Mesh:
	match pid:
		"solar":
			return AssetFactory.get_mesh("solar_panel", AssetFactory.solar_panel_mesh)
		"thermal":
			return AssetFactory.get_mesh("thermal_gen", AssetFactory.thermal_gen_mesh)
		"room":
			return AssetFactory.get_mesh("base_room_floor", func(): return AssetFactory.cyl(3.0, 3.0, 2.4, 12))
		"corridor":
			return AssetFactory.get_mesh("base_corridor", func(): return AssetFactory.box(Vector3(3.0, 2.2, 2.0)))
		"hatch":
			return AssetFactory.get_mesh("base_hatch", func(): return AssetFactory.cyl(1.1, 1.1, 0.45, 14))
		_:
			return AssetFactory.get_mesh("base_reinforce", func(): return AssetFactory.box(Vector3(2.2, 2.0, 0.35)))


## Clean 3D rotating item slot (ZERO text clutter inside the grid!) with
## live crafting check directly underneath (Craft button OR red missing counts).
func _add_3d_slot(id: String, corner_tag: String, mesh: Mesh, cam_dist: float,
		cost: Dictionary, action_label: String, done_label: String, on_action: Callable) -> void:
	var pl := Game.instance.player
	var is_sel := selected_id == id
	var border := Color(0.45, 0.98, 1.0, 0.95) if is_sel else Color(0.32, 0.72, 0.85, 0.32)
	var card := _card(border, 0.62 if is_sel else 0.44)
	card.custom_minimum_size = Vector2(158, 184)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_box.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	# Clickable 3D rotating model preview box
	var preview_holder := Control.new()
	preview_holder.custom_minimum_size = Vector2(132, 122)
	preview_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	preview_holder.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			selected_id = id
			Audio.play("ui_hover", -14.0, 0.05)
			_rebuild_all()
	)
	vb.add_child(preview_holder)

	var vp3d := _ModelSlot3D.new()
	vp3d.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp3d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp3d.setup(mesh, cam_dist)
	preview_holder.add_child(vp3d)

	if corner_tag != "":
		var tag := _lbl(corner_tag, 12, Color(0.62, 0.96, 1.0))
		tag.position = Vector2(4, 2)
		preview_holder.add_child(tag)

	# Live crafting check directly beneath the rotating 3D model!
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.custom_minimum_size = Vector2(0, 32)
	footer.add_theme_constant_override("separation", 6)
	vb.add_child(footer)

	if not cost.is_empty():
		if pl.can_afford(cost) and on_action.is_valid():
			var btn := Button.new()
			btn.text = action_label
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 30)
			btn.add_theme_font_size_override("font_size", 13)
			btn.pressed.connect(on_action)
			footer.add_child(btn)
		else:
			# Missing materials: show each insufficient material's icon + red have/need (e.g., 5/6)
			for k: String in cost:
				var need := int(cost[k])
				var have := int(pl.inventory.get(k, 0))
				if have < need:
					var chip := HBoxContainer.new()
					chip.add_theme_constant_override("separation", 3)
					chip.add_child(HudIcons.rect(k, 18))
					chip.add_child(_lbl("%d/%d" % [have, need], 13, Color(1.0, 0.34, 0.30)))
					footer.add_child(chip)
	elif done_label != "":
		footer.add_child(_lbl(done_label, 13, Color(0.45, 0.98, 0.65)))
	else:
		# Raw resource slot: icon only underneath
		footer.add_child(HudIcons.rect(id, 20))


func _add_food_3d_slot(id: String, corner_tag: String, mesh: Mesh, cam_dist: float, count: int) -> void:
	var pl := Game.instance.player
	var is_sel := selected_id == id
	var border := Color(0.45, 0.98, 1.0, 0.95) if is_sel else Color(0.32, 0.72, 0.85, 0.32)
	var card := _card(border, 0.62 if is_sel else 0.44)
	card.custom_minimum_size = Vector2(158, 184)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_box.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var preview_holder := Control.new()
	preview_holder.custom_minimum_size = Vector2(132, 122)
	preview_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	preview_holder.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			selected_id = id
			Audio.play("ui_hover", -14.0, 0.05)
			_rebuild_all()
	)
	vb.add_child(preview_holder)

	var vp3d := _ModelSlot3D.new()
	vp3d.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp3d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp3d.setup(mesh, cam_dist)
	preview_holder.add_child(vp3d)

	var tag := _lbl(corner_tag, 12, Color(0.55, 1.0, 0.65) if count > 0 else Color(1.0, 0.42, 0.38))
	tag.position = Vector2(4, 2)
	preview_holder.add_child(tag)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.custom_minimum_size = Vector2(0, 32)
	vb.add_child(footer)
	if count > 0:
		var btn := Button.new()
		btn.text = "Comer"
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 30)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func():
			if pl.eat_food(id):
				_rebuild_all()
		)
		footer.add_child(btn)
	else:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.add_child(HudIcons.rect(id, 18))
		chip.add_child(_lbl("0/1", 13, Color(1.0, 0.34, 0.30)))
		footer.add_child(chip)


func _add_species_3d_slot(sid: String, badge: String, col: Color, mesh: Mesh, cam_dist: float) -> void:
	var is_sel := selected_id == sid
	var border := Color(0.45, 0.98, 1.0, 0.95) if is_sel else Color(col, 0.45)
	var card := _card(border, 0.62 if is_sel else 0.44)
	card.custom_minimum_size = Vector2(158, 174)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_box.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)

	var preview_holder := Control.new()
	preview_holder.custom_minimum_size = Vector2(132, 118)
	preview_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	preview_holder.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			selected_id = sid
			Audio.play("ui_hover", -14.0, 0.05)
			_rebuild_all()
	)
	vb.add_child(preview_holder)

	var vp3d := _ModelSlot3D.new()
	vp3d.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp3d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp3d.setup(mesh, cam_dist)
	preview_holder.add_child(vp3d)

	var bl := _lbl(badge, 12, col)
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(bl)


# ------------------------------------------------------------------ Side Inspector

func _rebuild_inspector() -> void:
	for c in _inspector_box.get_children():
		c.queue_free()
	var pl := Game.instance.player

	if active_tab == Tab.SPECIES:
		var found: Dictionary = SpeciesData.ENTRIES[0]
		for sp: Dictionary in SpeciesData.ENTRIES:
			if String(sp["id"]) == selected_id:
				found = sp
				break
		var col := SpeciesData.status_color(String(found["status"]))
		_inspector_box.add_child(_lbl(String(found["name"]), 18, Color.WHITE, true))
		_inspector_box.add_child(_lbl(String(found["sci"]), 13, Color(0.65, 0.85, 0.92), true))
		var badge_card := _card(col, 0.42)
		badge_card.add_child(_lbl(String(found["badge"]), 14, col, true))
		_inspector_box.add_child(badge_card)
		_inspector_box.add_child(_lbl("COMESTIBILIDAD", 12, Color(0.55, 0.90, 0.98)))
		_inspector_box.add_child(_lbl(String(found["edible_text"]), 13, col, true))
		_inspector_box.add_child(_lbl("HÁBITAT", 12, Color(0.55, 0.90, 0.98)))
		_inspector_box.add_child(_lbl(String(found["depth"]), 13, Color(0.85, 0.95, 0.98), true))
		_inspector_box.add_child(_lbl("DESCRIPCIÓN", 12, Color(0.55, 0.90, 0.98)))
		_inspector_box.add_child(_lbl(String(found["desc"]), 13, Color(0.75, 0.86, 0.92), true))
		return

	if active_tab == Tab.HABITAT or selected_id.begins_with("hab_"):
		var idx := clampi(int(selected_id.trim_prefix("hab_")), 0, Builder.PIECES.size() - 1)
		var p: Dictionary = Builder.PIECES[idx]
		var info: Dictionary = HABITAT_INFO[idx]
		_inspector_box.add_child(_lbl(String(info["name"]), 18, Color.WHITE, true))
		_inspector_box.add_child(_lbl(String(info["desc"]), 13, Color(0.76, 0.88, 0.92), true))
		_inspector_box.add_child(_lbl("MATERIALES REQUERIDOS", 12, Color(0.55, 0.90, 0.98)))
		_inspector_box.add_child(_cost_chips_full(p["cost"]))
		var btn := Button.new()
		btn.text = "Construir en el mar [B]" if pl.can_afford(p["cost"]) else "Faltan materiales"
		btn.disabled = not pl.can_afford(p["cost"])
		btn.custom_minimum_size = Vector2(0, 36)
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(func():
			close()
			if pl.builder:
				pl.builder.open_with_piece(idx)
		)
		_inspector_box.add_child(btn)
		return

	# Gear / Item Inspector (clicked 3D slot details & upgrade ladder!)
	match selected_id:
		"flashlight":
			_inspect_upgrade_ladder("flashlight", Player.FLASHLIGHT_TIERS, pl.flashlight_tier)
		"mask":
			_inspect_upgrade_ladder("mask", Player.MASK_TIERS, pl.mask_tier)
		"suit":
			_inspector_box.add_child(_lbl("Traje de Buceo Presurizado", 18, Color.WHITE, true))
			_inspector_box.add_child(_lbl("Integridad actual: %d%%" % int(pl.suit_integrity), 15, Color(0.45, 0.98, 0.78) if pl.suit_integrity > 60 else Color(1.0, 0.42, 0.35)))
			_inspector_box.add_child(_lbl("Profundidad segura: %d m" % int(pl.effective_crush_depth()), 13, Color(0.68, 0.92, 0.98)))
			_inspector_box.add_child(_lbl("Las mordidas de monstruos abisales rasgan el traje, reduciendo tu resistencia a la presión y provocando fugas de oxígeno. Repáralo con materiales del océano.", 13, Color(0.75, 0.86, 0.92), true))
			_inspector_box.add_child(_lbl("COSTE DE REPARACIÓN (+45%)", 12, Color(0.55, 0.90, 0.98)))
			_inspector_box.add_child(_cost_chips_full(Player.SUIT_REPAIR_COST))
			var rb := Button.new()
			rb.text = "Reparar Traje (+45%)" if (pl.suit_integrity < 99.5 and pl.can_afford(Player.SUIT_REPAIR_COST)) else ("Traje al 100%" if pl.suit_integrity >= 99.5 else "Faltan materiales")
			rb.disabled = pl.suit_integrity >= 99.5 or not pl.can_afford(Player.SUIT_REPAIR_COST)
			rb.custom_minimum_size = Vector2(0, 36)
			rb.add_theme_font_size_override("font_size", 14)
			rb.pressed.connect(func():
				if pl.repair_suit():
					_rebuild_all()
			)
			_inspector_box.add_child(rb)
		"sea_lettuce", "edible_clam":
			var spec: Dictionary = Player.FOOD_ITEMS[selected_id]
			var qty := int(pl.inventory.get(selected_id, 0))
			_inspector_box.add_child(_lbl(String(spec["name"]), 18, Color.WHITE, true))
			_inspector_box.add_child(_lbl("En inventario: %d" % qty, 14, Color(0.55, 1.0, 0.68)))
			_inspector_box.add_child(_lbl("+%d Hambre   ·   +%d Salud" % [int(spec["hunger"]), int(spec["health"])], 14, Color(1.0, 0.82, 0.42)))
			_inspector_box.add_child(_lbl(String(spec["desc"]), 13, Color(0.75, 0.86, 0.92), true))
			var eb := Button.new()
			eb.text = "Comer ahora [Q]" if qty > 0 else "Sin existencias"
			eb.disabled = qty <= 0
			eb.custom_minimum_size = Vector2(0, 36)
			eb.add_theme_font_size_override("font_size", 14)
			eb.pressed.connect(func():
				if pl.eat_food(selected_id):
					_rebuild_all()
			)
			_inspector_box.add_child(eb)
		_:
			var mnames := {"titanium": ["Titanio", "Metal resistente extraído de rocas volcánicas del arrecife. Base para trajes, máscaras y hábitats."],
				"copper": ["Cobre", "Conductor eléctrico abundante cerca de fumarolas y rocas. Clave para linternas, energía y reparaciones."],
				"quartz": ["Cuarzo", "Cristal óptico translúcido para lentes de linterna, visores de máscara y paneles solares."]}
			var info: Array = mnames.get(selected_id, [selected_id.capitalize(), "Material marino recolectado."])
			_inspector_box.add_child(_lbl(String(info[0]), 18, Color.WHITE, true))
			_inspector_box.add_child(_lbl("Cantidad: %d" % int(pl.inventory.get(selected_id, 0)), 15, Color(1.0, 0.92, 0.55)))
			_inspector_box.add_child(_lbl(String(info[1]), 13, Color(0.76, 0.88, 0.92), true))


func _inspect_upgrade_ladder(kind: String, tiers: Array, current_tier: int) -> void:
	var pl := Game.instance.player
	var cur: Dictionary = tiers[current_tier]
	_inspector_box.add_child(_lbl(String(cur["name"]), 18, Color.WHITE, true))
	_inspector_box.add_child(_lbl(String(cur["desc"]), 13, Color(0.75, 0.86, 0.92), true))
	_inspector_box.add_child(_lbl("MEJORAS DISPONIBLES", 12, Color(0.55, 0.90, 0.98)))
	for i in tiers.size():
		var sp: Dictionary = tiers[i]
		var owned := i <= current_tier
		var is_next := i == current_tier + 1
		var c := _card(Color(0.35, 0.95, 0.65, 0.65) if owned else (Color(0.35, 0.94, 1.0, 0.80) if is_next else Color(0.35, 0.60, 0.70, 0.25)), 0.48)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		c.add_child(vb)
		var hdr := HBoxContainer.new()
		vb.add_child(hdr)
		var tl := _lbl(String(sp["name"]), 13, Color.WHITE, true)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_child(tl)
		var st_str: String = "EQUIPADO" if i == current_tier else ("BASE" if owned else String(sp["short"]))
		hdr.add_child(_lbl(st_str, 11, Color(0.45, 1.0, 0.68) if owned else Color(0.55, 0.94, 1.0)))
		if not (sp["cost"] as Dictionary).is_empty() and not owned:
			vb.add_child(_cost_chips_full(sp["cost"]))
			if is_next:
				var btn := Button.new()
				var ok := pl.can_afford(sp["cost"])
				btn.text = "Craftear y equipar" if ok else "Faltan materiales"
				btn.disabled = not ok
				btn.custom_minimum_size = Vector2(0, 30)
				btn.add_theme_font_size_override("font_size", 12)
				var ti := i
				btn.pressed.connect(func():
					if pl.craft_upgrade(kind, ti):
						_rebuild_all()
				)
				vb.add_child(btn)
		_inspector_box.add_child(c)


func _cost_chips_full(cost: Dictionary) -> HBoxContainer:
	var pl := Game.instance.player
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	for k: String in cost:
		var need := int(cost[k])
		var have := int(pl.inventory.get(k, 0))
		var ok := have >= need
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.add_child(HudIcons.rect(k, 18))
		chip.add_child(_lbl("%d/%d" % [have, need], 13, Color(0.45, 1.0, 0.65) if ok else Color(1.0, 0.34, 0.30)))
		hb.add_child(chip)
	return hb


func _card(border := Color(0.35, 0.85, 1.0, 0.35), alpha := 0.45) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.025, 0.10, 0.145, alpha)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _lbl(text: String, size := 14, color := Color.WHITE, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Dedicated isolated 3D turntable SubViewport displaying a rotating 3D item/creature model.
class _ModelSlot3D extends SubViewportContainer:
	var _pivot: Node3D
	var _speed := 0.85
	static var _env: Environment

	## Shared slot lighting: flat cyan ambient plus a soft studio sky that only
	## reflections use (the card stays transparent), so metal parts do not go black.
	static func _slot_env() -> Environment:
		if _env == null:
			_env = Environment.new()
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			_env.ambient_light_color = Color(0.38, 0.72, 0.84)
			_env.ambient_light_energy = 0.75
			var sm := ProceduralSkyMaterial.new()
			sm.sky_top_color = Color(0.3, 0.6, 0.7)
			sm.sky_horizon_color = Color(0.75, 0.88, 0.94)
			sm.ground_horizon_color = Color(0.28, 0.4, 0.46)
			sm.ground_bottom_color = Color(0.04, 0.08, 0.1)
			var sky := Sky.new()
			sky.sky_material = sm
			sky.radiance_size = Sky.RADIANCE_SIZE_32
			_env.sky = sky
			_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		return _env

	func setup(mesh: Mesh, cam_dist := 1.8) -> void:
		stretch = true
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		vp.size = Vector2i(112, 102)
		add_child(vp)

		var we := WorldEnvironment.new()
		we.environment = _slot_env()
		vp.add_child(we)

		var key := DirectionalLight3D.new()
		key.light_energy = 1.6
		key.light_color = Color(0.95, 0.98, 1.0)
		key.rotation = Vector3(-0.6, 0.7, 0.0)
		vp.add_child(key)

		var rim := DirectionalLight3D.new()
		rim.light_energy = 0.9
		rim.light_color = Color(0.35, 0.92, 1.0)
		rim.rotation = Vector3(0.3, -2.2, 0.0)
		vp.add_child(rim)

		var cam := Camera3D.new()
		cam.fov = 38.0
		var cam_pos := Vector3(0.0, cam_dist * 0.28, cam_dist)
		cam.transform = Transform3D(Basis.looking_at((Vector3.ZERO - cam_pos).normalized(), Vector3.UP), cam_pos)
		vp.add_child(cam)

		_pivot = Node3D.new()
		vp.add_child(_pivot)
		if mesh != null:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			var aabb := mesh.get_aabb()
			var max_dim := maxf(0.001, maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)))
			var target_sz := cam_dist * 0.56
			var sc := target_sz / max_dim
			mi.scale = Vector3.ONE * sc
			mi.position = -aabb.get_center() * sc
			_pivot.add_child(mi)

	func _process(delta: float) -> void:
		if _pivot and is_visible_in_tree():
			_pivot.rotate_y(delta * _speed)


class _HoloRays extends Control:
	var ui: InventoryUI

	func _draw() -> void:
		if ui == null or ui._open_t < 0.05:
			return
		var g := Game.instance
		if g == null or g.player == null or g.player.arms == null:
			return
		var origin := g.player.arms.watch_screen_pos()
		if origin.x < 0.0:
			return
		var r := ui._panel.get_rect()
		var a := ui._open_t * 0.55
		var bl := Vector2(r.position.x + 14.0, r.position.y + r.size.y)
		var br := Vector2(r.position.x + r.size.x - 14.0, r.position.y + r.size.y)
		draw_colored_polygon(PackedVector2Array([origin, bl, br]), Color(0.22, 0.88, 1.0, a * 0.14))
		draw_line(origin, bl, Color(0.45, 0.96, 1.0, a * 0.62), 1.6, true)
		draw_line(origin, br, Color(0.45, 0.96, 1.0, a * 0.38), 1.2, true)
		draw_circle(origin, 4.5, Color(0.55, 0.98, 1.0, a * 0.85))
