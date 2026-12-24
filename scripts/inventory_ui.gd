class_name InventoryUI
extends CanvasLayer
## Holographic inventory projected from the wrist dive computer. Three tabs
## (gear and supplies, habitat modules, marine species encyclopedia), a grid
## of rotating 3D item cards with a live crafting check, and an inspector for
## the selected card. The look: cut-corner glass panels, thin cyan frames and
## the line icons of HudIcons; no emoji glyphs anywhere.

static var instance: InventoryUI

enum Tab { GEAR, HABITAT, SPECIES }

const ACCENT := Color(0.36, 0.92, 1.0)
const TEXT := Color(0.86, 0.95, 1.0)
const BODY := Color(0.75, 0.86, 0.92)
const DIM := Color(0.55, 0.71, 0.79)
const GOOD := Color(0.42, 1.0, 0.64)
const BAD := Color(1.0, 0.38, 0.32)
const GOLD := Color(1.0, 0.88, 0.5)

const TABS := [
	{"icon": "gear", "name": "INVENTARIO Y EQUIPO", "sub": "Equipo, alimentos y materiales recolectados"},
	{"icon": "habitat", "name": "HÁBITAT", "sub": "Módulos para construir tu base submarina"},
	{"icon": "species", "name": "ENCICLOPEDIA MARINA", "sub": "Fauna registrada en las islas Galápagos"},
]

const ITEM_NAMES := {
	"flashlight": "Linterna", "mask": "Máscara", "suit": "Traje",
	"sea_lettuce": "Alga comestible", "edible_clam": "Ostra perlera",
	"green_urchin": "Erizo verde", "slipper_lobster": "Langostino",
	"titanium": "Titanio", "copper": "Cobre", "quartz": "Cuarzo",
}

## Raw materials: [role, description].
const MATERIALS := {
	"titanium": ["Estructural", "Metal resistente extraído de rocas volcánicas del arrecife. Base para trajes, máscaras y hábitats."],
	"copper": ["Conductor", "Conductor eléctrico abundante cerca de fumarolas y rocas. Clave para linternas, energía y reparaciones."],
	"quartz": ["Óptico", "Cristal óptico translúcido para lentes de linterna, visores de máscara y paneles solares."],
}

const HABITAT_INFO := [
	{"id": "room", "name": "Sala de Hábitat", "desc": "Módulo principal presurizado con aire respirable."},
	{"id": "corridor", "name": "Pasillo", "desc": "Conecta módulos y amplía la estructura del hábitat."},
	{"id": "hatch", "name": "Escotilla", "desc": "Acceso hermético para entrar y salir de la base."},
	{"id": "solar", "name": "Panel Solar", "desc": "Genera energía en aguas someras iluminadas."},
	{"id": "thermal", "name": "Generador Térmico", "desc": "Alta energía junto a fumarolas hidrotermales."},
	{"id": "reinforce", "name": "Refuerzo de Casco", "desc": "Aumenta la integridad estructural contra presión y ataques."},
]

const PANEL_SHADER := """
shader_type canvas_item;
// Holographic glass: fine scanlines and a slow light sweep down the panel.
uniform float t = 0.0;
void fragment() {
	float scan = 0.93 + 0.07 * sin(FRAGCOORD.y * 1.4 - t * 6.0);
	float sweep = exp(-pow((SCREEN_UV.y - fract(t * 0.11) * 1.3 + 0.15) * 22.0, 2.0));
	COLOR.rgb = COLOR.rgb * scan + vec3(0.05, 0.22, 0.28) * sweep * COLOR.a;
}
"""

var is_open := false
var active_tab: int = Tab.GEAR
var selected_id := "flashlight"

var _root: Control
var _rays: _HoloRays
var _panel: PanelContainer
var _panel_mat: ShaderMaterial
var _hdr_icon: TextureRect
var _hdr_sub: Label
var _res_strip: HBoxContainer
var _grid_box: GridContainer
var _inspector_box: VBoxContainer
var _tab_buttons: Array[Button] = []
var _cards := {}   # card id -> its PanelContainer, restyled when the selection moves
var _hover_id := ""
var _open_t := 0.0
var _t := 0.0

static var _theme: Theme
static var _caps_font: FontVariation


func _ready() -> void:
	instance = self
	layer = 35
	_build()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _inv_theme()
	_root.visible = false
	add_child(_root)

	_rays = _HoloRays.new()
	_rays.ui = self
	_rays.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_rays)

	# Glass panel between the depth readout (top) and the vitals (bottom left)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -500
	_panel.offset_right = 540
	_panel.offset_top = 150
	_panel.offset_bottom = -250
	var ps := _cut_box(Color(0.012, 0.055, 0.08, 0.88), Color(ACCENT, 0.75), 22, 4)
	ps.border_width_top = 2
	ps.set_content_margin_all(0)
	ps.shadow_color = Color(0.0, 0.5, 0.68, 0.22)
	ps.shadow_size = 22
	_panel.add_theme_stylebox_override("panel", ps)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sh := Shader.new()
	sh.code = PANEL_SHADER
	_panel_mat = ShaderMaterial.new()
	_panel_mat.shader = sh
	_panel.material = _panel_mat
	_root.add_child(_panel)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	_panel.add_child(margin)
	var frame := _Frame.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(frame)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 10)
	margin.add_child(main_vb)

	# Header: the open tab's icon and purpose, stock of every resource, close
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main_vb.add_child(header)
	_hdr_icon = HudIcons.rect("gear", 30)
	_hdr_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_hdr_icon)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(_caps("ORDENADOR DE BUCEO", 16, Color.WHITE))
	_hdr_sub = _lbl("", 12, DIM)
	titles.add_child(_hdr_sub)

	_res_strip = HBoxContainer.new()
	_res_strip.add_theme_constant_override("separation", 6)
	_res_strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_res_strip)

	var close_btn := Button.new()
	close_btn.text = "Tab"
	close_btn.icon = HudIcons.tex("close", 14)
	close_btn.tooltip_text = "Cerrar"
	close_btn.custom_minimum_size = Vector2(72, 32)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# Tabs: icon, name and the number key that opens each one
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	main_vb.add_child(tabs)
	for i in TABS.size():
		var btn := Button.new()
		btn.text = String(TABS[i]["name"])
		btn.icon = HudIcons.tex(String(TABS[i]["icon"]), 20)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.add_theme_font_size_override("font_size", 14)
		var idx := i
		btn.pressed.connect(func(): set_tab(idx))
		var key := _keycap(str(i + 1))
		key.anchor_left = 1.0
		key.anchor_right = 1.0
		key.anchor_top = 0.5
		key.anchor_bottom = 0.5
		key.offset_left = -30
		key.offset_right = -12
		key.offset_top = -9
		key.offset_bottom = 9
		key.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		key.grow_vertical = Control.GROW_DIRECTION_BOTH
		btn.add_child(key)
		tabs.add_child(btn)
		_tab_buttons.append(btn)

	# Card grid (left) and the inspector of the selected card (right)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	main_vb.add_child(split)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.85
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)

	_grid_box = GridContainer.new()
	_grid_box.columns = 3
	_grid_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_box.add_theme_constant_override("h_separation", 8)
	_grid_box.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid_box)

	var insp_panel := PanelContainer.new()
	var is_box := _cut_box(Color(0.015, 0.07, 0.1, 0.62), Color(ACCENT, 0.35), 14, 2)
	is_box.set_content_margin_all(12)
	insp_panel.add_theme_stylebox_override("panel", is_box)
	insp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_panel_mat.set_shader_parameter("t", _t)
	var s := _open_t * _open_t * (3.0 - 2.0 * _open_t)
	_panel.modulate.a = s
	_panel.scale = Vector2.ONE * lerpf(0.93, 1.0, s)
	_panel.pivot_offset = _panel.size * 0.5
	_rays.queue_redraw()


func _rebuild_all() -> void:
	var tab: Dictionary = TABS[active_tab]
	_hdr_icon.texture = HudIcons.tex(String(tab["icon"]), 30)
	_hdr_sub.text = String(tab["sub"])
	_rebuild_resource_strip()
	for i in _tab_buttons.size():
		_style_tab(_tab_buttons[i], i == active_tab)
	_cards.clear()
	_hover_id = ""
	for c in _grid_box.get_children():
		c.queue_free()
	match active_tab:
		Tab.GEAR:
			_populate_gear_grid()
		Tab.HABITAT:
			_populate_habitat_grid()
		Tab.SPECIES:
			_populate_species_grid()
	_rebuild_inspector()


func _style_tab(btn: Button, sel: bool) -> void:
	var sb := _cut_box(Color(0.05, 0.24, 0.31, 0.88) if sel else Color(0.02, 0.08, 0.11, 0.6),
		Color(ACCENT, 0.95) if sel else Color(ACCENT, 0.22), 9, 2)
	sb.border_width_bottom = 3 if sel else 1
	sb.content_margin_left = 12
	sb.content_margin_right = 40
	var hv := sb.duplicate() as StyleBoxFlat
	if not sel:
		hv.bg_color = Color(0.04, 0.15, 0.2, 0.75)
		hv.border_color = Color(ACCENT, 0.6)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hv)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("hover_pressed", hv)
	var fc := Color.WHITE if sel else DIM
	for k in ["font_color", "font_focus_color", "font_pressed_color"]:
		btn.add_theme_color_override(k, fc)
	var ic := Color.WHITE if sel else Color(1, 1, 1, 0.55)
	for k in ["icon_normal_color", "icon_focus_color", "icon_pressed_color"]:
		btn.add_theme_color_override(k, ic)


func _rebuild_resource_strip() -> void:
	for c in _res_strip.get_children():
		c.queue_free()
	var pl := Game.instance.player
	for rid in ["titanium", "copper", "quartz"] + Player.FOOD_ITEMS.keys():
		var qty := int(pl.inventory.get(rid, 0))
		var chip := PanelContainer.new()
		var cs := _cut_box(Color(0.0, 0.04, 0.06, 0.55), Color(ACCENT, 0.22), 6, 1)
		cs.content_margin_left = 6
		cs.content_margin_right = 8
		cs.content_margin_top = 2
		cs.content_margin_bottom = 2
		chip.add_theme_stylebox_override("panel", cs)
		chip.tooltip_text = _item_name(rid)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(HudIcons.rect(rid, 20))
		hb.add_child(_lbl(str(qty), 14, GOLD if qty > 0 else DIM))
		chip.add_child(hb)
		_res_strip.add_child(chip)


# ------------------------------------------------------------------ cards

func _populate_gear_grid() -> void:
	var pl := Game.instance.player

	# Flashlight and mask: the next tier's model and its crafting check
	var f_next := mini(pl.flashlight_tier + 1, Player.FLASHLIGHT_TIERS.size() - 1)
	var f_maxed := pl.flashlight_tier >= Player.FLASHLIGHT_TIERS.size() - 1
	_add_item_card("flashlight", "Mk%d" % (pl.flashlight_tier + 1), "flashlight",
		AssetFactory.flashlight_item_mesh(f_next),
		{} if f_maxed else Player.FLASHLIGHT_TIERS[f_next]["cost"],
		"Mejorar Mk%d" % (f_next + 1), "wrench", "Mk3" if f_maxed else "",
		func():
			if pl.craft_upgrade("flashlight", f_next):
				_rebuild_all()
	)

	var m_next := mini(pl.mask_tier + 1, Player.MASK_TIERS.size() - 1)
	var m_maxed := pl.mask_tier >= Player.MASK_TIERS.size() - 1
	_add_item_card("mask", "Mk%d" % (pl.mask_tier + 1), "mask",
		AssetFactory.mask_item_mesh(m_next),
		{} if m_maxed else Player.MASK_TIERS[m_next]["cost"],
		"Mejorar Mk%d" % (m_next + 1), "wrench", "Mk3" if m_maxed else "",
		func():
			if pl.craft_upgrade("mask", m_next):
				_rebuild_all()
	)

	# Suit: live repair check against its cost
	var s_full := pl.suit_integrity >= 99.5
	_add_item_card("suit", "%d%%" % int(pl.suit_integrity), "suit",
		AssetFactory.suit_item_mesh(),
		{} if s_full else Player.SUIT_REPAIR_COST,
		"Reparar", "wrench", "100%" if s_full else "",
		func():
			if pl.repair_suit():
				_rebuild_all()
	)

	for food: String in Player.FOOD_ITEMS:
		_add_food_card(food)

	for mat_id in ["titanium", "copper", "quartz"]:
		var om := AssetFactory.get_mesh("ore_%s_0" % mat_id, func(): return AssetFactory.ore_mesh(mat_id, 800))
		_add_item_card(mat_id, "x%d" % int(pl.inventory.get(mat_id, 0)), mat_id, om, {}, "", "", "", Callable())


func _populate_habitat_grid() -> void:
	var pl := Game.instance.player
	for i in Builder.PIECES.size():
		var p: Dictionary = Builder.PIECES[i]
		var info: Dictionary = HABITAT_INFO[i]
		var idx := i
		_add_item_card("hab_%d" % i, "[%d]" % (i + 1), "", _habitat_preview_parts(String(info["id"])),
			p["cost"], "Construir", "habitat", "",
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
		var tag: String = {"edible": "COMESTIBLE", "endangered": "EN PELIGRO", "vulnerable": "VULNERABLE", "monster": "HOSTIL"}.get(status, "PROTEGIDA")
		_new_card(sid, tag, col, "", String(sp["name"]), SpeciesData.preview(sid), 0, col)


## The habitat module as the base builds it: Sculta kit pieces, each turned
## to its side; [mesh, transform] pairs for the card's turntable.
func _habitat_preview_parts(pid: String) -> Array:
	match pid:
		"room":
			return _kit_parts([["base_room_floor", 0], ["base_room_roof", 0], ["base_room_frame", 0],
				["base_room_hatch", 0], ["base_room_window", 1], ["base_room_window", 2], ["base_room_window", 3]])
		"corridor":
			return _kit_parts([["base_corr_floor", 0], ["base_corr_roof", 0], ["base_corr_frame", 0],
				["base_corr_door", 0], ["base_corr_arm", 0], ["base_corr_door", 2], ["base_corr_arm", 2],
				["base_corr_window", 1], ["base_corr_window", 3]])
		"hatch":
			return _kit_parts([["base_room_hatch", 0]])
		"reinforce":
			return _kit_parts([["base_room_reinforce", 0]])
		"solar":
			return [[AssetFactory.get_mesh("solar_panel", AssetFactory.solar_panel_mesh), Transform3D.IDENTITY]]
		_:
			return [[AssetFactory.get_mesh("thermal_gen", AssetFactory.thermal_gen_mesh), Transform3D.IDENTITY]]


func _kit_parts(list: Array) -> Array:
	var out := []
	for e: Array in list:
		var m := AssetFactory.get_mesh(String(e[0]), func(): return null)
		if m:
			out.append([m, Transform3D(BaseModule.side_basis(int(e[1])), Vector3.ZERO)])
	return out


## A card with a crafting check underneath: the action button when the cost
## can be paid, the missing materials in red when not, or the done label.
func _add_item_card(id: String, tag: String, icon_id: String, model: Variant, cost: Dictionary,
		action: String, action_icon: String, done: String, on_action: Callable) -> void:
	var pl := Game.instance.player
	var title: String = ITEM_NAMES.get(id, "")
	if id.begins_with("hab_"):
		title = String(HABITAT_INFO[int(id.trim_prefix("hab_"))]["name"])
	var footer := _new_card(id, tag, ACCENT, icon_id, title, model)
	if not cost.is_empty():
		if pl.can_afford(cost) and on_action.is_valid():
			footer.add_child(_action_button(action, action_icon, on_action))
		else:
			_missing_chips(footer, cost)
	elif done != "":
		footer.add_child(HudIcons.rect("check", 16))
		footer.add_child(_lbl(done, 13, GOOD))
	elif MATERIALS.has(id):
		footer.add_child(_caps(String(MATERIALS[id][0]).to_upper(), 11, DIM))


func _add_food_card(id: String) -> void:
	var pl := Game.instance.player
	var cnt := int(pl.inventory.get(id, 0))
	var footer := _new_card(id, "x%d" % cnt, GOOD if cnt > 0 else BAD, id, _item_name(id), SpeciesData.preview_mesh(id))
	if cnt > 0:
		footer.add_child(_action_button("Comer", "hunger", func():
			if pl.eat_food(id):
				_rebuild_all()
		))
	else:
		_missing_chips(footer, {id: 1})


## Builds a selectable card in the grid: a rotating model with its tag chip
## and item icon over the corners, the item name, and a footer row (returned)
## that the caller fills; footer_h 0 leaves the footer out. model is a Mesh or
## an Array of [mesh, transform] parts.
func _new_card(id: String, tag: String, tag_col: Color, icon_id: String, title: String,
		model: Variant, footer_h := 28, tint := ACCENT) -> HBoxContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 142 + footer_h)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.set_meta("tint", tint)
	_grid_box.add_child(card)
	_cards[id] = card
	card.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_select(id)
	)
	card.mouse_entered.connect(func(): _set_hover(id, true))
	card.mouse_exited.connect(func(): _set_hover(id, false))
	card.draw.connect(func(): _draw_card_marks(card, id))
	_style_card(card, id)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 96)
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(holder)
	var slot := _ModelSlot3D.new()
	slot.set_anchors_preset(Control.PRESET_FULL_RECT)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if model is Array:
		slot.setup_parts(model)
	else:
		slot.setup(model)
	holder.add_child(slot)
	if tag != "":
		var chip := _chip(tag, tag_col)
		chip.position = Vector2(6, 4)
		holder.add_child(chip)
	if icon_id != "":
		var ic := HudIcons.rect(icon_id, 18)
		ic.modulate = Color(1, 1, 1, 0.85)
		ic.anchor_left = 1.0
		ic.anchor_right = 1.0
		ic.offset_left = -20
		ic.offset_right = -2
		ic.offset_top = 2
		ic.offset_bottom = 20
		holder.add_child(ic)

	var name_l := _lbl(title, 12, TEXT)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.clip_text = true
	vb.add_child(name_l)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.custom_minimum_size = Vector2(0, footer_h)
	footer.add_theme_constant_override("separation", 6)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.visible = footer_h > 0
	vb.add_child(footer)
	return footer


func _style_card(card: PanelContainer, id: String) -> void:
	var sel := id == selected_id
	var hov := id == _hover_id
	var tint: Color = card.get_meta("tint", ACCENT)
	var bg := Color(0.05, 0.2, 0.26, 0.8) if sel else (Color(0.035, 0.13, 0.17, 0.72) if hov else Color(0.02, 0.085, 0.12, 0.58))
	var border := Color(ACCENT, 0.95) if sel else (Color(tint, 0.65) if hov else Color(tint, 0.28))
	var sb := _cut_box(bg, border, 12, 2)
	sb.set_border_width_all(2 if sel else 1)
	sb.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", sb)
	card.queue_redraw()


## Corner accents of the selected card, drawn over its panel.
func _draw_card_marks(card: Control, id: String) -> void:
	if id != selected_id:
		return
	var w := card.size.x
	var h := card.size.y
	var c := Color(0.62, 1.0, 1.0, 0.95)
	var k := 12.0
	card.draw_line(Vector2(3, 17), Vector2(17, 3), c, 2.0, true)
	card.draw_line(Vector2(w - 3, h - 17), Vector2(w - 17, h - 3), c, 2.0, true)
	card.draw_polyline(PackedVector2Array([Vector2(w - 3 - k, 3), Vector2(w - 3, 3), Vector2(w - 3, 3 + k)]), c, 2.0)
	card.draw_polyline(PackedVector2Array([Vector2(3, h - 3 - k), Vector2(3, h - 3), Vector2(3 + k, h - 3)]), c, 2.0)


func _set_hover(id: String, on: bool) -> void:
	if on:
		_hover_id = id
	elif _hover_id == id:
		_hover_id = ""
	if _cards.has(id) and is_instance_valid(_cards[id]):
		_style_card(_cards[id], id)


## Moves the selection without rebuilding the grid (its 3D previews stay).
func _select(id: String) -> void:
	if id == selected_id:
		return
	selected_id = id
	Audio.play("ui_hover", -14.0, 0.05)
	for cid: String in _cards:
		if is_instance_valid(_cards[cid]):
			_style_card(_cards[cid], cid)
	_rebuild_inspector()


func _missing_chips(box: HBoxContainer, cost: Dictionary) -> void:
	var pl := Game.instance.player
	for k: String in cost:
		var need := int(cost[k])
		var have := int(pl.inventory.get(k, 0))
		if have < need:
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation", 2)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.add_child(HudIcons.rect(k, 16))
			chip.add_child(_lbl("%d/%d" % [have, need], 12, BAD))
			box.add_child(chip)


# ------------------------------------------------------------------ inspector

func _rebuild_inspector() -> void:
	for c in _inspector_box.get_children():
		c.queue_free()
	var pl := Game.instance.player
	if active_tab == Tab.SPECIES:
		_inspect_species()
	elif active_tab == Tab.HABITAT or selected_id.begins_with("hab_"):
		_inspect_habitat()
	else:
		match selected_id:
			"flashlight":
				_inspect_upgrade_ladder("flashlight", Player.FLASHLIGHT_TIERS, pl.flashlight_tier)
			"mask":
				_inspect_upgrade_ladder("mask", Player.MASK_TIERS, pl.mask_tier)
			"suit":
				_inspect_suit()
			"sea_lettuce", "edible_clam", "green_urchin", "slipper_lobster":
				_inspect_food(selected_id)
			_:
				_inspect_material(selected_id)


func _inspect_species() -> void:
	var found: Dictionary = SpeciesData.ENTRIES[0]
	for sp: Dictionary in SpeciesData.ENTRIES:
		if String(sp["id"]) == selected_id:
			found = sp
			break
	var col := SpeciesData.status_color(String(found["status"]))
	_insp_header("species", String(found["name"]), String(found["sci"]), Color(0.65, 0.85, 0.92))
	var badge := _chip(String(found["badge"]), col)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_insp_model(SpeciesData.preview(String(found["id"])))
	_inspector_box.add_child(badge)
	_section("COMESTIBILIDAD")
	_inspector_box.add_child(_lbl(String(found["edible_text"]), 13, col, true))
	_section("HÁBITAT")
	_inspector_box.add_child(_lbl(String(found["depth"]), 13, Color(0.85, 0.95, 0.98), true))
	_section("DESCRIPCIÓN")
	_inspector_box.add_child(_lbl(String(found["desc"]), 13, BODY, true))


func _inspect_habitat() -> void:
	var pl := Game.instance.player
	var idx := clampi(int(selected_id.trim_prefix("hab_")), 0, Builder.PIECES.size() - 1)
	var p: Dictionary = Builder.PIECES[idx]
	var info: Dictionary = HABITAT_INFO[idx]
	_insp_header("habitat", String(info["name"]), "MÓDULO DE HÁBITAT  ·  TECLA %d" % (idx + 1))
	_inspector_box.add_child(_lbl(String(info["desc"]), 13, BODY, true))
	_section("MATERIALES REQUERIDOS")
	_inspector_box.add_child(_cost_chips_full(p["cost"]))
	var ok := pl.can_afford(p["cost"])
	var btn := _action_button("Construir en el mar  [B]" if ok else "Faltan materiales", "habitat" if ok else "", func():
		close()
		if pl.builder:
			pl.builder.open_with_piece(idx)
	)
	btn.disabled = not ok
	_big_button(btn)


func _inspect_suit() -> void:
	var pl := Game.instance.player
	var integ := pl.suit_integrity
	var col := GOOD if integ > 60.0 else (GOLD if integ > 25.0 else BAD)
	_insp_header("suit", "Traje de Buceo Presurizado", "EQUIPO  ·  INTEGRIDAD %d%%" % int(integ), col)
	_insp_model(AssetFactory.suit_item_mesh(), 250.0)
	_inspector_box.add_child(_bar(integ / 100.0, col))
	_inspector_box.add_child(_lbl("Profundidad segura: %d m" % int(pl.effective_crush_depth()), 13, Color(0.68, 0.92, 0.98)))
	_inspector_box.add_child(_lbl("Las mordidas de monstruos abisales rasgan el traje, reduciendo tu resistencia a la presión y provocando fugas de oxígeno. Repáralo con materiales del océano.", 13, BODY, true))
	_section("COSTE DE REPARACIÓN (+45%)")
	_inspector_box.add_child(_cost_chips_full(Player.SUIT_REPAIR_COST))
	var full := integ >= 99.5
	var ok := not full and pl.can_afford(Player.SUIT_REPAIR_COST)
	var label := "Reparar traje (+45%)" if ok else ("Traje al 100%" if full else "Faltan materiales")
	var rb := _action_button(label, "wrench" if ok else ("check" if full else ""), func():
		if pl.repair_suit():
			_rebuild_all()
	)
	rb.disabled = not ok
	_big_button(rb)


func _inspect_food(id: String) -> void:
	var pl := Game.instance.player
	var spec: Dictionary = Player.FOOD_ITEMS[id]
	var qty := int(pl.inventory.get(id, 0))
	_insp_header(id, String(spec["name"]), "ALIMENTO  ·  EN INVENTARIO: %d" % qty, GOOD if qty > 0 else BAD)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 6)
	stats.add_child(HudIcons.rect("hunger", 18))
	stats.add_child(_lbl("+%d hambre" % int(spec["hunger"]), 14, GOLD))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	stats.add_child(gap)
	stats.add_child(HudIcons.rect("health", 18))
	stats.add_child(_lbl("+%d salud" % int(spec["health"]), 14, Color(1.0, 0.62, 0.56)))
	_inspector_box.add_child(stats)
	_inspector_box.add_child(_lbl(String(spec["desc"]), 13, BODY, true))
	var eb := _action_button("Comer ahora  [Q]" if qty > 0 else "Sin existencias", "hunger" if qty > 0 else "", func():
		if pl.eat_food(id):
			_rebuild_all()
	)
	eb.disabled = qty <= 0
	_big_button(eb)


func _inspect_material(id: String) -> void:
	var pl := Game.instance.player
	var info: Array = MATERIALS.get(id, ["Material", "Material marino recolectado."])
	_insp_header(id if HudIcons.has(id) else "", _item_name(id),
		"MATERIAL %s  ·  CANTIDAD: %d" % [String(info[0]).to_upper(), int(pl.inventory.get(id, 0))], GOLD)
	_inspector_box.add_child(_lbl(String(info[1]), 13, BODY, true))
	# Everything this material goes into, read from the real recipes
	var uses := PackedStringArray()
	for tiers: Array in [Player.FLASHLIGHT_TIERS, Player.MASK_TIERS]:
		for t: Dictionary in tiers:
			if (t["cost"] as Dictionary).has(id):
				uses.append(String(t["name"]))
	if Player.SUIT_REPAIR_COST.has(id):
		uses.append("Reparación del traje")
	for i in Builder.PIECES.size():
		if (Builder.PIECES[i]["cost"] as Dictionary).has(id):
			uses.append(String(HABITAT_INFO[i]["name"]))
	if not uses.is_empty():
		_section("SE USA EN")
		_inspector_box.add_child(_lbl("  ·  ".join(uses), 13, Color(0.68, 0.92, 0.98), true))


func _inspect_upgrade_ladder(kind: String, tiers: Array, current_tier: int) -> void:
	var pl := Game.instance.player
	var cur: Dictionary = tiers[current_tier]
	_insp_header(kind, String(cur["name"]), "EQUIPO  ·  NIVEL %d DE %d" % [current_tier + 1, tiers.size()])
	_inspector_box.add_child(_lbl(String(cur["desc"]), 13, BODY, true))
	_section("MEJORAS")
	for i in tiers.size():
		var sp: Dictionary = tiers[i]
		var owned := i <= current_tier
		var is_next := i == current_tier + 1
		var border := Color(GOOD, 0.6) if owned else (Color(ACCENT, 0.85) if is_next else Color(0.4, 0.6, 0.7, 0.25))
		var c := PanelContainer.new()
		var cs := _cut_box(Color(0.03, 0.15, 0.2, 0.75) if is_next else Color(0.02, 0.1, 0.13, 0.6), border, 9, 2)
		cs.set_content_margin_all(8)
		c.add_theme_stylebox_override("panel", cs)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		c.add_child(vb)
		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 5)
		vb.add_child(hdr)
		var tl := _lbl(String(sp["name"]), 13, Color.WHITE if (owned or is_next) else DIM, true)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_child(tl)
		if i == current_tier:
			hdr.add_child(HudIcons.rect("check", 14))
			hdr.add_child(_caps("EQUIPADO", 10, GOOD))
		elif owned:
			hdr.add_child(_caps("BASE", 10, GOOD))
		else:
			hdr.add_child(_caps(String(sp["short"]), 10, Color(0.55, 0.94, 1.0) if is_next else DIM))
		if not (sp["cost"] as Dictionary).is_empty() and not owned:
			vb.add_child(_cost_chips_full(sp["cost"]))
			if is_next:
				var ok := pl.can_afford(sp["cost"])
				var ti := i
				var btn := _action_button("Craftear y equipar" if ok else "Faltan materiales", "wrench" if ok else "", func():
					if pl.craft_upgrade(kind, ti):
						_rebuild_all()
				)
				btn.disabled = not ok
				vb.add_child(btn)
		_inspector_box.add_child(c)


func _insp_header(icon_id: String, title: String, subtitle: String, sub_col := DIM) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	_inspector_box.add_child(hb)
	if icon_id != "":
		var tile := PanelContainer.new()
		var ts := _cut_box(Color(0.03, 0.14, 0.18, 0.8), Color(ACCENT, 0.5), 8, 2)
		ts.set_content_margin_all(5)
		tile.add_theme_stylebox_override("panel", ts)
		tile.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		tile.add_child(HudIcons.rect(icon_id, 30))
		hb.add_child(tile)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	vb.add_child(_lbl(title, 18, Color.WHITE, true))
	vb.add_child(_caps(subtitle, 11, sub_col))
	_inspector_box.add_child(_divider())


## The selected thing up close, turning in the inspector.
func _insp_model(model: Variant, height := 190.0) -> void:
	var slot := _ModelSlot3D.new()
	slot.custom_minimum_size = Vector2(0, height)
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if model is Array:
		slot.setup_parts(model)
	else:
		slot.setup(model)
	_inspector_box.add_child(slot)


func _section(title: String) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(3, 12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(bar)
	hb.add_child(_caps(title, 11, Color(0.6, 0.92, 1.0)))
	_inspector_box.add_child(hb)


func _cost_chips_full(cost: Dictionary) -> HBoxContainer:
	var pl := Game.instance.player
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	for k: String in cost:
		var need := int(cost[k])
		var have := int(pl.inventory.get(k, 0))
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.tooltip_text = _item_name(k)
		chip.add_child(HudIcons.rect(k, 18))
		chip.add_child(_lbl("%d/%d" % [have, need], 13, GOOD if have >= need else BAD))
		hb.add_child(chip)
	return hb


# ------------------------------------------------------------------ widgets

func _item_name(id: String) -> String:
	return String(ITEM_NAMES.get(id, id.capitalize()))


func _action_button(text: String, icon_id: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	if icon_id != "":
		b.icon = HudIcons.tex(icon_id, 16)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 28)
	b.pressed.connect(cb)
	return b


func _big_button(b: Button) -> void:
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 14)
	_inspector_box.add_child(b)


func _chip(text: String, col: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := _cut_box(Color(0.0, 0.03, 0.05, 0.72), Color(col, 0.6), 5, 1)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(_caps(text, 11, col))
	return pc


func _keycap(text: String) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.03, 0.05, 0.6)
	sb.border_color = Color(ACCENT, 0.45)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _lbl(text, 11, Color(0.7, 0.92, 1.0))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc.add_child(l)
	return pc


func _bar(frac: float, col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.max_value = 1.0
	pb.step = 0.0
	pb.value = clampf(frac, 0.0, 1.0)
	pb.custom_minimum_size = Vector2(0, 8)
	pb.add_theme_stylebox_override("background", _cut_box(Color(1, 1, 1, 0.07), Color(0, 0, 0, 0), 0, 0))
	pb.add_theme_stylebox_override("fill", _cut_box(col, Color(0, 0, 0, 0), 0, 0))
	return pb


func _divider() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(ACCENT, 0.22)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _lbl(text: String, size := 14, color := Color.WHITE, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Label in the letter-spaced face used for titles, tags and section names.
func _caps(text: String, size: int, color: Color) -> Label:
	var l := _lbl(text, size, color)
	if _caps_font == null:
		_caps_font = FontVariation.new()
		_caps_font.base_font = ThemeDB.fallback_font
		_caps_font.spacing_glyph = 1
	l.add_theme_font_override("font", _caps_font)
	return l


## Flat box with two chamfered corners (top-left, bottom-right) of size big
## and two small ones: corner_detail 1 turns the corner radii into straight cuts.
static func _cut_box(bg: Color, border: Color, big: int, small: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.corner_detail = 1
	sb.corner_radius_top_left = big
	sb.corner_radius_bottom_right = big
	sb.corner_radius_top_right = small
	sb.corner_radius_bottom_left = small
	return sb


static func _inv_theme() -> Theme:
	if _theme:
		return _theme
	var t := UIStyle.theme().duplicate() as Theme
	t.set_stylebox("normal", "Button", _btn_box(Color(0.04, 0.17, 0.22, 0.85), Color(ACCENT, 0.5)))
	t.set_stylebox("hover", "Button", _btn_box(Color(0.07, 0.28, 0.35, 0.92), Color(ACCENT, 1.0)))
	var pressed := _btn_box(Color(0.12, 0.42, 0.5, 0.95), Color(0.75, 1.0, 1.0))
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", _btn_box(Color(0.03, 0.07, 0.09, 0.55), Color(0.5, 0.62, 0.68, 0.22)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.52, 0.6, 0.64, 0.85))
	t.set_color("icon_disabled_color", "Button", Color(1, 1, 1, 0.35))
	t.set_font_size("font_size", "Button", 13)
	t.set_constant("h_separation", "Button", 6)
	var tip := _cut_box(Color(0.02, 0.07, 0.1, 0.95), Color(ACCENT, 0.6), 6, 1)
	tip.content_margin_left = 8
	tip.content_margin_right = 8
	tip.content_margin_top = 4
	tip.content_margin_bottom = 4
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 13)
	_theme = t
	return t


static func _btn_box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := _cut_box(bg, border, 7, 2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


## Accent lines along the panel's cut corners, brackets on the square ones
## and a row of tick marks on the top edge.
class _Frame extends Control:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := Color(0.55, 0.97, 1.0, 0.9)
		draw_line(Vector2(3, 27), Vector2(27, 3), c, 2.0, true)
		draw_line(Vector2(w - 3, h - 27), Vector2(w - 27, h - 3), c, 2.0, true)
		var k := 18.0
		draw_polyline(PackedVector2Array([Vector2(w - 7 - k, 7), Vector2(w - 7, 7), Vector2(w - 7, 7 + k)]), c, 2.0)
		draw_polyline(PackedVector2Array([Vector2(7, h - 7 - k), Vector2(7, h - 7), Vector2(7 + k, h - 7)]), c, 2.0)
		for i in 5:
			draw_rect(Rect2(w * 0.5 - 34.0 + i * 14.0, 4.0, 8.0, 2.0), Color(c, 0.55))


## Isolated turntable SubViewport showing one rotating 3D item or creature.
## The model is scaled to fill the frame at every angle of the turn.
class _ModelSlot3D extends SubViewportContainer:
	const FOV := 32.0
	const DIST := 3.0
	const FILL := 0.88
	var _pivot: Node3D
	var _model: Node3D
	var _tilt := 0.0
	var _aabb: AABB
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

	func setup(mesh: Mesh) -> void:
		setup_parts([[mesh, Transform3D.IDENTITY]] if mesh else [])

	## parts: [mesh, transform] pairs shown together as one model; a third entry says how an
	## animal holds itself (SpeciesData.preview).
	func setup_parts(parts: Array) -> void:
		stretch = true
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_2X
		vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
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
		cam.fov = FOV
		var cam_pos := Vector3(0.0, DIST * 0.26, DIST)
		cam.transform = Transform3D(Basis.looking_at(-cam_pos.normalized(), Vector3.UP), cam_pos)
		vp.add_child(cam)

		var stand := Node3D.new()
		vp.add_child(stand)
		_pivot = Node3D.new()
		_pivot.rotation.y = 0.6
		stand.add_child(_pivot)
		var model := Node3D.new()
		for p: Array in parts:
			var m: Mesh = p[0]
			if m == null:
				continue
			var xf: Transform3D = p[1]
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.transform = xf
			var how: Dictionary = p[2] if p.size() > 2 else {}
			if how.has("skin"):
				mi.set_surface_override_material(0, how["skin"])
			for k: String in how.get("show", {}):
				mi.set_instance_shader_parameter(k, how["show"][k])
			_tilt = maxf(_tilt, how.get("tilt", 0.0))
			model.add_child(mi)
			var b: AABB = xf * (how.get("box", m.get_aabb()) as AABB)
			_aabb = b if _model == null else _aabb.merge(b)
			_model = model
		_pivot.add_child(model)
		stand.rotation.x = _tilt
		_fit()

	## Scale so that the model's height and the radius it sweeps around the
	## vertical axis both stay inside the view, the nearest point included.
	func _fit() -> void:
		if _model == null:
			return
		var aspect := size.x / size.y if size.y > 1.0 else 1.8
		var half_h := maxf(_aabb.size.y * 0.5, 0.001)
		var rad := maxf(0.5 * Vector2(_aabb.size.x, _aabb.size.z).length(), 0.001)
		half_h = half_h * cos(_tilt) + rad * sin(_tilt)
		var kv := tan(deg_to_rad(FOV * 0.5)) * FILL
		var kh := kv * aspect
		var s := minf(kv * DIST / (half_h + kv * rad), kh * DIST / (rad * sqrt(1.0 + kh * kh)))
		_model.scale = Vector3.ONE * s
		_model.position = -_aabb.get_center() * s

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_fit()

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
