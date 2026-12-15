class_name InventoryUI
extends CanvasLayer
## ARK-style diegetic holographic forearm / wrist computer interface.
## Toggled with Tab or I: raises the diver's left forearm, projects a glowing
## cyan holographic beam from the wrist dive computer, frees the cursor in
## real time (ocean stays live behind it), and lets the player inspect their
## inventory, craft progressive Flashlight & Oxygen Mask upgrades, and jump
## directly into Habitat building.

static var instance: InventoryUI

enum Tab { INVENTORY, UPGRADES, HABITAT }

const RESOURCE_INFO := [
	{"id": "titanium", "name": "Titanio", "hint": "Placas estructurales del arrecife y paredes basálticas."},
	{"id": "copper", "name": "Cobre", "hint": "Conductores eléctricos cerca de rocas y fumarolas."},
	{"id": "quartz", "name": "Cuarzo", "hint": "Cristales ópticos para visores, paneles solares y focos."},
]

const HABITAT_INFO := [
	{"name": "Sala de Hábitat", "desc": "Módulo principal presurizado con aire respirable."},
	{"name": "Pasillo", "desc": "Conecta módulos y amplía la estructura del hábitat."},
	{"name": "Escotilla", "desc": "Acceso hermético para entrar y salir de la base."},
	{"name": "Panel Solar", "desc": "Genera energía en aguas someras iluminadas."},
	{"name": "Generador Térmico", "desc": "Alta energía junto a fumarolas hidrotermales."},
	{"name": "Refuerzo de Casco", "desc": "Aumenta la integridad estructural contra presión y ataques."},
]

const HOLO_SCANLINE_SHADER := """
shader_type canvas_item;
uniform float t = 0.0;
void fragment() {
	float scan = 0.94 + 0.06 * sin(UV.y * 260.0 - t * 6.0);
	float edge = smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x) * smoothstep(0.0, 0.03, UV.y) * smoothstep(1.0, 0.97, UV.y);
	float shimmer = 0.025 * sin(UV.y * 12.0 - t * 2.4);
	vec3 col = vec3(0.015, 0.075, 0.115) * scan + vec3(0.05, 0.24, 0.30) * shimmer;
	float border_glow = (1.0 - edge) * 0.22;
	COLOR = vec4(col + vec3(0.18, 0.72, 0.85) * border_glow, 0.80);
}
"""

var is_open := false
var active_tab: int = Tab.INVENTORY

var _root: Control
var _rays: _HoloRays
var _panel: PanelContainer
var _scan_mat: ShaderMaterial
var _content_box: VBoxContainer
var _summary_label: Label
var _tab_buttons: Array[Button] = []
var _open_t := 0.0
var _t := 0.0
var _refresh_timer := 0.0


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

	# Live holographic projection rays from the 3D wrist computer to the panel corners
	_rays = _HoloRays.new()
	_rays.ui = self
	_rays.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_rays)

	# Main floating holographic projection panel (positioned cleanly above the raised left forearm)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -360
	_panel.offset_right = 475
	_panel.offset_top = -355
	_panel.offset_bottom = 265
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = Color(0.015, 0.07, 0.105, 0.84)
	pstyle.border_color = Color(0.32, 0.90, 1.0, 0.78)
	pstyle.set_border_width_all(2)
	pstyle.set_corner_radius_all(12)
	pstyle.set_content_margin_all(0)
	pstyle.shadow_color = Color(0.0, 0.55, 0.72, 0.25)
	pstyle.shadow_size = 24
	_panel.add_theme_stylebox_override("panel", pstyle)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_panel)

	# Subtle animated holographic scanline backdrop inside panel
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
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_panel.add_child(margin)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 10)
	margin.add_child(main_vb)

	# --- Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main_vb.add_child(header)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 2)
	header.add_child(title_vb)

	var htitle := _lbl("SISTEMA DE MUÑECA · GALÁPAGOS", 21, Color(0.55, 0.96, 1.0))
	title_vb.add_child(htitle)
	_summary_label = _lbl("EN LÍNEA · TIEMPO REAL", 13, Color(0.68, 0.85, 0.90))
	title_vb.add_child(_summary_label)

	var close_btn := Button.new()
	close_btn.text = "✕  [Tab]"
	close_btn.custom_minimum_size = Vector2(96, 36)
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# --- Tab bar
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	main_vb.add_child(tabs)

	var tab_defs := [
		[Tab.INVENTORY, "1 · INVENTARIO"],
		[Tab.UPGRADES, "2 · MEJORAS (EQUIPO)"],
		[Tab.HABITAT, "3 · HÁBITAT (CASA)"],
	]
	for td: Array in tab_defs:
		var idx: int = td[0]
		var btn := Button.new()
		btn.text = td[1]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.add_theme_font_size_override("font_size", 15)
		btn.pressed.connect(func(): set_tab(idx))
		tabs.add_child(btn)
		_tab_buttons.append(btn)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(0.35, 0.9, 1.0, 0.35)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vb.add_child(sep)

	# --- Scrollable body area
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vb.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_content_box)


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
	is_open = true
	_root.visible = true
	g.player.arms.set_watch(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rebuild_content()
	Audio.play("ui_hover", -10.0, 0.04)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.visible = false
	var g := Game.instance
	if g and g.player and g.player.arms:
		g.player.arms.set_watch(false)
	var menu_open := g != null and g.menu != null and g.menu.mode != GameMenu.Mode.NONE
	var map_open := MapView.instance != null and MapView.instance.is_open
	if not menu_open and not map_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Audio.play("ui_click", -12.0, 0.04)


func set_tab(tab: int) -> void:
	active_tab = clampi(tab, 0, 2)
	Audio.play("ui_click", -12.0, 0.04)
	_rebuild_content()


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
			set_tab(Tab.INVENTORY)
			get_viewport().set_input_as_handled()
		elif kc == KEY_2:
			set_tab(Tab.UPGRADES)
			get_viewport().set_input_as_handled()
		elif kc == KEY_3:
			set_tab(Tab.HABITAT)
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
	_panel.scale = Vector2(lerpf(0.92, 1.0, s), lerpf(0.92, 1.0, s))
	_panel.pivot_offset = _panel.size * 0.5
	_rays.queue_redraw()
	_refresh_timer += delta
	if _refresh_timer >= 0.35:
		_refresh_timer = 0.0
		_update_header_summary()


func _update_header_summary() -> void:
	var g := Game.instance
	if g == null or g.player == null:
		return
	var pl := g.player
	var ft: Dictionary = Player.FLASHLIGHT_TIERS[pl.flashlight_tier]
	var mt: Dictionary = Player.MASK_TIERS[pl.mask_tier]
	_summary_label.text = "EN LÍNEA · TIEMPO REAL   |   O₂ %d/%ds (%s)   ·   Linterna %s   ·   Prof. %dm" % [
		int(ceil(pl.oxygen)), int(pl.max_oxygen()), mt["short"].get_slice(" ", 0),
		ft["short"].get_slice(" ", 0), int(pl.get_depth())]


func _rebuild_content() -> void:
	_update_header_summary()
	for i in _tab_buttons.size():
		var sel := i == active_tab
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.42, 0.52, 0.85) if sel else Color(0.04, 0.14, 0.20, 0.65)
		sb.border_color = Color(0.45, 0.98, 1.0, 0.95) if sel else Color(0.32, 0.78, 0.90, 0.28)
		sb.set_border_width_all(2 if sel else 1)
		sb.set_corner_radius_all(7)
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		_tab_buttons[i].add_theme_stylebox_override("normal", sb)
		_tab_buttons[i].add_theme_stylebox_override("hover", sb)
		_tab_buttons[i].add_theme_color_override("font_color", Color.WHITE if sel else Color(0.72, 0.88, 0.94))

	for c in _content_box.get_children():
		c.queue_free()

	match active_tab:
		Tab.INVENTORY:
			_build_inventory_tab()
		Tab.UPGRADES:
			_build_upgrades_tab()
		Tab.HABITAT:
			_build_habitat_tab()


func _build_inventory_tab() -> void:
	var pl := Game.instance.player
	_content_box.add_child(_lbl("RECURSOS RECOLECTADOS", 14, Color(0.55, 0.90, 0.98)))

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 10)
	_content_box.add_child(res_row)

	for r: Dictionary in RESOURCE_INFO:
		var card := _card()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		res_row.add_child(card)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		vb.add_child(top)
		top.add_child(HudIcons.rect(r["id"], 32))
		var name_l := _lbl(r["name"], 17, Color.WHITE)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_l)
		var qty := int(pl.inventory.get(r["id"], 0))
		var qty_l := _lbl(str(qty), 26, Color(1.0, 0.92, 0.55) if qty > 0 else Color(0.55, 0.68, 0.75))
		top.add_child(qty_l)

		var hint := _lbl(r["hint"], 12, Color(0.68, 0.82, 0.88))
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(hint)

	_content_box.add_child(_lbl("EQUIPO ACTUAL DEL BUZO", 14, Color(0.55, 0.90, 0.98)))

	var eq_row := HBoxContainer.new()
	eq_row.add_theme_constant_override("separation", 10)
	_content_box.add_child(eq_row)

	var ft: Dictionary = Player.FLASHLIGHT_TIERS[pl.flashlight_tier]
	var mt: Dictionary = Player.MASK_TIERS[pl.mask_tier]
	var eq_cards := [
		["flashlight", ft["name"], "Alcance %d m · Haz %d° · Tecla [F]" % [int(ft["range"]), int(ft["angle"])], ft["desc"], Tab.UPGRADES],
		["mask", mt["name"], "Reserva %d s O₂ · Eficiencia prof. %d%%" % [int(mt["max_oxygen"]), int(round((1.0 - float(mt["depth_factor"])) * 100.0))], mt["desc"], Tab.UPGRADES],
		["habitat", "Hábitat Submarino", "Módulos: %d · Generadores: %d · Casco: %d%%" % [Game.instance.base.modules.size(), Game.instance.base.generators.size(), int(Game.instance.base.hull)], "Construye tu refugio presurizado con aire y energía bajo el mar.", Tab.HABITAT],
	]
	for ec: Array in eq_cards:
		var card := _card()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eq_row.add_child(card)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		vb.add_child(top)
		top.add_child(HudIcons.rect(ec[0], 26))
		var tl := _lbl(ec[1], 15, Color(0.82, 0.98, 1.0))
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tl)

		vb.add_child(_lbl(ec[2], 13, Color(0.50, 0.95, 0.72)))
		var dl := _lbl(ec[3], 12, Color(0.68, 0.82, 0.88))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(dl)

		var target_tab: int = ec[4]
		var go_btn := Button.new()
		go_btn.text = "Ver mejoras →" if target_tab == Tab.UPGRADES else "Abrir catálogo →"
		go_btn.add_theme_font_size_override("font_size", 13)
		go_btn.custom_minimum_size = Vector2(0, 32)
		go_btn.pressed.connect(func(): set_tab(target_tab))
		vb.add_child(go_btn)


func _build_upgrades_tab() -> void:
	var pl := Game.instance.player
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	_content_box.add_child(cols)

	# Column 1: Flashlights
	var col_f := VBoxContainer.new()
	col_f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_f.add_theme_constant_override("separation", 6)
	cols.add_child(col_f)
	col_f.add_child(_section_header("flashlight", "LINTERNAS DE BUCEO"))
	for i in Player.FLASHLIGHT_TIERS.size():
		col_f.add_child(_upgrade_card("flashlight", i, Player.FLASHLIGHT_TIERS[i], pl.flashlight_tier))

	# Column 2: Oxygen Masks
	var col_m := VBoxContainer.new()
	col_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_m.add_theme_constant_override("separation", 6)
	cols.add_child(col_m)
	col_m.add_child(_section_header("mask", "MÁSCARAS Y OXÍGENO"))
	for i in Player.MASK_TIERS.size():
		col_m.add_child(_upgrade_card("mask", i, Player.MASK_TIERS[i], pl.mask_tier))


func _upgrade_card(kind: String, tier: int, spec: Dictionary, current_tier: int) -> PanelContainer:
	var pl := Game.instance.player
	var owned := tier <= current_tier
	var is_next := tier == current_tier + 1
	var cost: Dictionary = spec["cost"]
	var affordable := is_next and pl.can_afford(cost)

	var accent := Color(0.32, 0.92, 0.62, 0.75) if owned else (Color(0.35, 0.95, 1.0, 0.90) if affordable else Color(0.32, 0.65, 0.76, 0.30))
	var card := _card(accent, 0.56 if is_next else 0.40)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)
	var title := _lbl(spec["name"], 15, Color.WHITE if (owned or is_next) else Color(0.65, 0.78, 0.84))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var badge_txt: String = "EQUIPADO" if tier == current_tier else ("BASE" if owned else String(spec["short"]))
	var badge_col := Color(0.45, 1.0, 0.68) if owned else Color(0.55, 0.94, 1.0)
	top.add_child(_lbl(badge_txt, 12, badge_col))

	var stats_str := ""
	if kind == "flashlight":
		stats_str = "Alcance: %d m  ·  Haz: %d°  ·  Potencia: %.1f" % [int(spec["range"]), int(spec["angle"]), float(spec["energy"])]
	else:
		var save_pct := int(round((1.0 - float(spec["depth_factor"])) * 100.0))
		stats_str = "Oxígeno: %d s%s" % [int(spec["max_oxygen"]), ("  ·  -%d%% consumo profundo" % save_pct) if save_pct > 0 else ""]
	vb.add_child(_lbl(stats_str, 13, Color(0.62, 0.96, 0.85)))

	var dl := _lbl(spec["desc"], 12, Color(0.70, 0.82, 0.88))
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(dl)

	if not cost.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		vb.add_child(row)
		var cost_box := _cost_chips(cost)
		cost_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cost_box)

		if owned:
			row.add_child(_lbl("✓ Desbloqueado", 13, Color(0.45, 0.98, 0.65)))
		else:
			var btn := Button.new()
			btn.add_theme_font_size_override("font_size", 13)
			btn.custom_minimum_size = Vector2(146, 32)
			if is_next and affordable:
				btn.text = "CRAFTEAR"
				btn.pressed.connect(func():
					if pl.craft_upgrade(kind, tier):
						_rebuild_content()
				)
			elif is_next:
				btn.text = "Faltan materiales"
				btn.disabled = true
			else:
				btn.text = "Requiere Mk%d" % tier
				btn.disabled = true
			row.add_child(btn)
	return card


func _build_habitat_tab() -> void:
	var pl := Game.instance.player
	var base := Game.instance.base
	var status_txt := "HÁBITAT ACTUAL:  %d módulos  ·  %d generadores  ·  Energía %d/%d  ·  Casco %d%%" % [
		base.modules.size(), base.generators.size(), int(base.power), int(base.capacity()), int(base.hull)]
	_content_box.add_child(_lbl(status_txt, 13, Color(0.58, 0.95, 0.88)))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(grid)

	for i in Builder.PIECES.size():
		var p: Dictionary = Builder.PIECES[i]
		var info: Dictionary = HABITAT_INFO[i] if i < HABITAT_INFO.size() else {"name": p["name"], "desc": ""}
		var cost: Dictionary = p["cost"]
		var ok := pl.can_afford(cost)
		var card := _card(Color(0.35, 0.92, 1.0, 0.72) if ok else Color(0.32, 0.65, 0.76, 0.28), 0.50)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		card.add_child(vb)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		vb.add_child(top)
		top.add_child(HudIcons.rect("habitat", 22))
		var tl := _lbl("[%d] %s" % [i + 1, info["name"]], 15, Color.WHITE)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tl)

		var dl := _lbl(info["desc"], 12, Color(0.70, 0.82, 0.88))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(dl)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		vb.add_child(row)
		var chips := _cost_chips(cost)
		chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(chips)

		var idx := i
		var btn := Button.new()
		btn.text = "Construir" if ok else "Sin material"
		btn.disabled = not ok
		btn.add_theme_font_size_override("font_size", 13)
		btn.custom_minimum_size = Vector2(104, 30)
		btn.pressed.connect(func():
			close()
			if pl.builder:
				pl.builder.open_with_piece(idx)
		)
		row.add_child(btn)


func _section_header(icon_id: String, title: String) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.add_child(HudIcons.rect(icon_id, 22))
	hb.add_child(_lbl(title, 14, Color(0.55, 0.94, 1.0)))
	return hb


func _cost_chips(cost: Dictionary) -> HBoxContainer:
	var pl := Game.instance.player
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var names := {"titanium": "Ti", "copper": "Cu", "quartz": "Qz"}
	for k: String in cost:
		var need := int(cost[k])
		var have := int(pl.inventory.get(k, 0))
		var ok := have >= need
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 3)
		chip.add_child(HudIcons.rect(k, 16))
		chip.add_child(_lbl("%s %d/%d" % [names.get(k, k), have, need], 12, Color(0.50, 1.0, 0.68) if ok else Color(1.0, 0.52, 0.45)))
		hb.add_child(chip)
	return hb


func _card(border := Color(0.35, 0.85, 1.0, 0.35), alpha := 0.45) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.025, 0.10, 0.145, alpha)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 11
	sb.content_margin_right = 11
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _lbl(text: String, size := 14, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Draws glowing cyan projection rays connecting the 3D wrist dive computer
## directly up to the holographic panel (ARK forearm-implant projection feel!).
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
		var tl := Vector2(r.position.x + 10.0, r.position.y + r.size.y * 0.45)
		# Soft translucent cyan projector cone from wrist to holographic panel
		draw_colored_polygon(PackedVector2Array([origin, bl, br]), Color(0.22, 0.88, 1.0, a * 0.16))
		draw_colored_polygon(PackedVector2Array([origin, tl, bl]), Color(0.22, 0.88, 1.0, a * 0.08))
		draw_line(origin, bl, Color(0.45, 0.96, 1.0, a * 0.65), 1.6, true)
		draw_line(origin, br, Color(0.45, 0.96, 1.0, a * 0.42), 1.2, true)
		draw_circle(origin, 5.0, Color(0.55, 0.98, 1.0, a * 0.85))
		draw_arc(origin, 11.0 + sin(ui._t * 5.0) * 2.0, 0.0, TAU, 24, Color(0.45, 0.96, 1.0, a * 0.55), 1.5, true)
