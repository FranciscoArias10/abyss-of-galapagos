class_name HUD
extends CanvasLayer
## Diver heads-up display: vitals, depth/biome, hazards, inventory, habitat
## status, build menu, interaction prompts, message log and screen effects.

const INFO := 0
const GOOD := 1
const WARN := 2
const DANGER := 3
const MSG_COLORS := [Color(0.8, 0.9, 1.0), Color(0.5, 1.0, 0.6), Color(1.0, 0.8, 0.3), Color(1.0, 0.3, 0.25)]

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float strength = 0.0;
uniform float inner = 0.35;
void fragment() {
	float d = distance(UV, vec2(0.5));
	float v = smoothstep(inner, 0.85, d);
	COLOR = vec4(tint.rgb, clamp(v * strength, 0.0, 1.0));
}
"""

const HELP_TEXT := """[b]ABYSS OF GALÁPAGOS — CONTROLS[/b]
WASD  swim   ·   Mouse  look   ·   Space / Ctrl  up / down   ·   Shift  sprint
E  harvest   ·   F  flashlight   ·   R  repair hull (inside habitat, 1 Titanium)
B  build mode  →  1-6 / wheel select piece, Left-click place, X deconstruct
Tab  reloj / inventario   ·   M  mapa   ·   H  toggle this help   ·   Esc  pausa

[b]SURVIVE[/b]  Oxygen refills at the surface or inside a powered habitat.
Below 160 m your suit is crushed. Vents scald. Your flashlight attracts the [color=#ff6a4a]Vent Wraiths[/color].
[b]GOAL[/b]  Gather Titanium, Copper and Quartz, build a habitat with a hatch,
power it (solar in the shallows, thermal by the vents) and reinforce its hull."""

var health_bar: ProgressBar
var oxygen_bar: ProgressBar
var stamina_bar: ProgressBar
var oxygen_text: Label
var depth_label: Label
var biome_label: Label
var hazard_label: Label
var inv_label: Label
var prompt_label: Label
var base_label: Label
var base_panel: PanelContainer
var build_box: HBoxContainer
var build_slots: Array[PanelContainer] = []
var build_reason: Label
var msg_box: VBoxContainer
var mask_mat: ShaderMaterial
var danger_mat: ShaderMaterial
var death_rect: ColorRect
var death_label: Label
var help_panel: PanelContainer
var title_label: Label
var crosshair: Label

var _messages: Array = []
var _flash := 0.0
var _t := 0.0
var show_fps := false
var _fps_label: Label
var health_text: Label
var stamina_text: Label
var hazard_icon: TextureRect
var light_icon: TextureRect
var inv_counts := {}


func _ready() -> void:
	layer = 10
	_build()


func _label(text: String, size := 16, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _bar(color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(250, 14)
	b.show_percentage = false
	b.max_value = 100.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	bg.set_corner_radius_all(3)
	bg.set_border_width_all(1)
	bg.border_color = Color(1, 1, 1, 0.15)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(3)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## Icon + (name ... value) + bar. Returns [bar, value_label].
func _vital_row(parent: Control, icon: String, title: String, tcol: Color, bcol: Color) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	parent.add_child(row)
	var ic := HudIcons.rect(icon, 30)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var name_l := _label(title, 13, tcol)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_l)
	var val := _label("", 13, Color(1, 1, 1, 0.9))
	top.add_child(val)
	var bar := _bar(bcol)
	bar.custom_minimum_size = Vector2(230, 12)
	col.add_child(bar)
	return [bar, val]


func _panel_style(alpha := 0.45) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.0, 0.05, 0.08, alpha)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(10)
	s.set_border_width_all(1)
	s.border_color = Color(0.4, 0.8, 1.0, 0.25)
	return s


func _overlay(shader_tint: Color, inner: float) -> ShaderMaterial:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("tint", shader_tint)
	mat.set_shader_parameter("inner", inner)
	r.material = mat
	add_child(r)
	return mat


func _build() -> void:
	mask_mat = _overlay(Color(0, 0.02, 0.04), 0.38)
	danger_mat = _overlay(Color(0.7, 0.0, 0.0), 0.2)

	# vitals (top-left): icon + name/value + bar per row
	var vit := VBoxContainer.new()
	vit.position = Vector2(22, 18)
	vit.add_theme_constant_override("separation", 8)
	add_child(vit)
	var hv := _vital_row(vit, "health", "SALUD", Color(1, 0.6, 0.55), Color(0.85, 0.2, 0.18))
	health_bar = hv[0]
	health_text = hv[1]
	var ov := _vital_row(vit, "oxygen", "OXÍGENO", Color(0.55, 0.9, 1.0), Color(0.2, 0.75, 1.0))
	oxygen_bar = ov[0]
	oxygen_text = ov[1]
	var sv := _vital_row(vit, "stamina", "ENERGÍA", Color(1, 0.9, 0.55), Color(0.95, 0.8, 0.25))
	stamina_bar = sv[0]
	stamina_text = sv[1]
	var hz := HBoxContainer.new()
	hz.add_theme_constant_override("separation", 8)
	hazard_icon = HudIcons.rect("warning", 26)
	hz.add_child(hazard_icon)
	hazard_label = _label("", 18, Color(1, 0.35, 0.25))
	hz.add_child(hazard_label)
	vit.add_child(hz)

	# depth (top-right)
	var dep := VBoxContainer.new()
	dep.anchor_left = 1.0
	dep.anchor_right = 1.0
	dep.offset_left = -360
	dep.offset_right = -24
	dep.offset_top = 18
	add_child(dep)
	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_END
	drow.add_theme_constant_override("separation", 10)
	dep.add_child(drow)
	drow.add_child(HudIcons.rect("depth", 34))
	depth_label = _label("0 m", 30, Color(0.7, 0.95, 1.0))
	depth_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	drow.add_child(depth_label)
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_END
	brow.add_theme_constant_override("separation", 6)
	dep.add_child(brow)
	brow.add_child(HudIcons.rect("biome", 20))
	biome_label = _label("", 16, Color(0.6, 0.85, 0.9))
	brow.add_child(biome_label)
	var sep := Control.new()
	sep.custom_minimum_size = Vector2(10, 0)
	brow.add_child(sep)
	light_icon = HudIcons.rect("flashlight", 22)
	brow.add_child(light_icon)

	# habitat status (right)
	base_panel = PanelContainer.new()
	base_panel.add_theme_stylebox_override("panel", _panel_style())
	base_panel.anchor_left = 1.0
	base_panel.anchor_right = 1.0
	base_panel.offset_left = -300
	base_panel.offset_right = -24
	base_panel.offset_top = 110
	base_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base_panel)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	base_panel.add_child(bh)
	var bic := HudIcons.rect("habitat", 30)
	bic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bh.add_child(bic)
	base_label = _label("", 14)
	bh.add_child(base_label)
	base_panel.visible = false

	# inventory (bottom-left)
	var invp := PanelContainer.new()
	invp.add_theme_stylebox_override("panel", _panel_style())
	invp.anchor_top = 1.0
	invp.anchor_bottom = 1.0
	invp.offset_left = 24
	invp.offset_top = -150
	invp.offset_bottom = -24
	invp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	invp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	invp.visible = false   # the inventory now lives on the dive watch (Tab)
	add_child(invp)
	var ivb := VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 5)
	invp.add_child(ivb)
	ivb.add_child(_label("INVENTARIO", 13, Color(0.6, 0.85, 0.95)))
	for item in [["titanium", "Titanio"], ["copper", "Cobre"], ["quartz", "Cuarzo"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(HudIcons.rect(item[0], 24))
		var nl := _label(item[1], 15)
		nl.custom_minimum_size = Vector2(70, 0)
		row.add_child(nl)
		var cl := _label("0", 16, Color(1, 1, 0.85))
		cl.custom_minimum_size = Vector2(28, 0)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(cl)
		inv_counts[item[0]] = cl
		ivb.add_child(row)

	# crosshair + prompt
	crosshair = _label("+", 22, Color(1, 1, 1, 0.7))
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.offset_left = -20
	crosshair.offset_right = 20
	crosshair.offset_top = -16
	crosshair.offset_bottom = 16
	add_child(crosshair)
	prompt_label = _label("", 18, Color(1, 1, 0.85))
	prompt_label.anchor_left = 0.0
	prompt_label.anchor_right = 1.0
	prompt_label.anchor_top = 0.5
	prompt_label.anchor_bottom = 0.5
	prompt_label.offset_top = 30
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(prompt_label)

	# messages (left middle)
	msg_box = VBoxContainer.new()
	msg_box.position = Vector2(24, 250)
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(msg_box)

	# build bar (bottom centre)
	var bwrap := VBoxContainer.new()
	bwrap.anchor_left = 0.5
	bwrap.anchor_right = 0.5
	bwrap.anchor_top = 1.0
	bwrap.anchor_bottom = 1.0
	bwrap.offset_left = -560
	bwrap.offset_right = 560
	bwrap.offset_top = -140
	bwrap.offset_bottom = -20
	bwrap.alignment = BoxContainer.ALIGNMENT_END
	bwrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bwrap)
	build_reason = _label("", 16, Color(1, 0.8, 0.4))
	build_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bwrap.add_child(build_reason)
	build_box = HBoxContainer.new()
	build_box.alignment = BoxContainer.ALIGNMENT_CENTER
	build_box.add_theme_constant_override("separation", 8)
	bwrap.add_child(build_box)
	for i in Builder.PIECES.size():
		var p: Dictionary = Builder.PIECES[i]
		var slot := PanelContainer.new()
		slot.add_theme_stylebox_override("panel", _panel_style(0.6))
		slot.custom_minimum_size = Vector2(170, 0)
		var l := _label("[%d] %s\n%s" % [i + 1, p["name"], Builder.cost_text(p["cost"])], 13)
		slot.add_child(l)
		build_box.add_child(slot)
		build_slots.append(slot)
	build_box.visible = false
	build_reason.visible = false

	# help
	help_panel = PanelContainer.new()
	help_panel.add_theme_stylebox_override("panel", _panel_style(0.7))
	help_panel.anchor_left = 0.5
	help_panel.anchor_right = 0.5
	help_panel.offset_left = -430
	help_panel.offset_right = 430
	help_panel.offset_top = 90
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.text = HELP_TEXT
	rt.add_theme_font_size_override("normal_font_size", 15)
	rt.add_theme_font_size_override("bold_font_size", 16)
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help_panel.add_child(rt)
	add_child(help_panel)

	title_label = _label("ABYSS OF GALÁPAGOS", 48, Color(0.75, 0.95, 1.0))
	title_label.anchor_left = 0.0
	title_label.anchor_right = 1.0
	title_label.offset_top = 20
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title_label)

	# death screen
	death_rect = ColorRect.new()
	death_rect.color = Color(0, 0, 0, 0.8)
	death_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_rect.visible = false
	add_child(death_rect)
	death_label = _label("", 30, Color(1, 0.4, 0.35))
	death_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	death_rect.add_child(death_label)


func message(text: String, kind := INFO) -> void:
	var l := _label(text, 17, MSG_COLORS[kind])
	msg_box.add_child(l)
	_messages.append([l, 6.0])
	while _messages.size() > 7:
		var old: Label = _messages.pop_front()[0]
		old.queue_free()


func flash_damage(amount: float) -> void:
	_flash = clampf(_flash + amount, 0.0, 1.2)


func show_death(cause: String) -> void:
	death_rect.visible = true
	death_label.text = "YOU DID NOT SURVIVE\n\n%s\n\nRespawning…  (half your materials are lost)" % cause


func hide_death() -> void:
	death_rect.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("help"):
		help_panel.visible = not help_panel.visible


func _process(delta: float) -> void:
	_t += delta
	var g := Game.instance
	if g == null or g.player == null:
		return
	if show_fps and _fps_label == null:
		_fps_label = _label("", 15, Color(0.7, 1.0, 0.8))
		_fps_label.position = Vector2(24, 150)
		add_child(_fps_label)
	if _fps_label:
		_fps_label.visible = show_fps
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	var pl := g.player
	health_bar.value = pl.health
	oxygen_bar.value = pl.oxygen / Player.MAX_OXYGEN * 100.0
	oxygen_text.text = "%ds" % int(pl.oxygen)
	health_text.text = "%d" % int(ceil(pl.health))
	stamina_text.text = "%d%%" % int(pl.stamina)
	stamina_bar.value = pl.stamina
	var depth := pl.get_depth()
	depth_label.text = "%d m" % int(depth)
	var dc := Color(0.7, 0.95, 1.0)
	if depth > Player.CRUSH_DEPTH:
		dc = Color(1, 0.25, 0.2) if fmod(_t, 0.5) < 0.25 else Color(1, 0.8, 0.3)
	elif depth > Player.CRUSH_DEPTH - 20.0:
		dc = Color(1, 0.75, 0.3)
	depth_label.add_theme_color_override("font_color", dc)
	biome_label.text = "HABITAT INTERIOR" if pl.in_base else Terrain.biome_at(pl.global_position)
	light_icon.modulate = Color(1, 1, 1, 1) if pl.flashlight_on else Color(0.5, 0.5, 0.5, 0.45)
	hazard_label.text = "\n".join(pl.hazards) if fmod(_t, 0.8) < 0.6 else ""
	hazard_icon.visible = not pl.hazards.is_empty() and fmod(_t, 0.8) < 0.6
	for k in inv_counts:
		(inv_counts[k] as Label).text = str(pl.inventory[k])

	# interaction prompt
	if pl.interact_target != null and is_instance_valid(pl.interact_target) and not pl.builder.active:
		prompt_label.text = "[E] Harvest %s" % pl.interact_target.display_name()
	else:
		prompt_label.text = ""

	# habitat status
	var base := g.base
	base_panel.visible = not base.modules.is_empty()
	if base_panel.visible:
		var st: String = ["ONLINE", "NO POWER", "HULL BREACH"][base.state]
		base_label.text = "HABITAT  —  %s\nPower  %d / %d   (%+.2f/s)\nIntegrity  %.1f%s\nHull  %d%%\nModules %d · Generators %d" % [
			st, int(base.power), int(base.capacity()), base.generation - base.consumption,
			base.integrity, "  (STRESSED)" if base.integrity < 0.0 else "",
			int(base.hull), base.modules.size(), base.generators.size()]
		base_label.add_theme_color_override("font_color", [Color(0.7, 1.0, 0.8), Color(1, 0.8, 0.4), Color(1, 0.35, 0.3)][base.state])

	# build mode
	var b := pl.builder
	build_box.visible = b.active
	build_reason.visible = b.active
	if b.active:
		for i in build_slots.size():
			var s := build_slots[i].get_theme_stylebox("panel") as StyleBoxFlat
			var sel := i == b.selected
			s.border_color = Color(1.0, 0.8, 0.2, 1.0) if sel else Color(0.4, 0.8, 1.0, 0.25)
			s.set_border_width_all(3 if sel else 1)
		var pv: Dictionary = b.placement
		build_reason.text = ("Ready — click to build" if pv.get("valid", false) else str(pv.get("reason", ""))) if not pv.is_empty() else ""
		build_reason.add_theme_color_override("font_color", Color(0.5, 1, 0.6) if pv.get("valid", false) else Color(1, 0.7, 0.35))

	# messages fade
	for i in range(_messages.size() - 1, -1, -1):
		var e: Array = _messages[i]
		e[1] -= delta
		var l: Label = e[0]
		l.modulate.a = clampf(e[1], 0.0, 1.0)
		if e[1] <= 0.0:
			l.queue_free()
			_messages.remove_at(i)

	# screen fx
	var underwater := pl.camera.global_position.y < 0.0 and not pl.in_base
	mask_mat.set_shader_parameter("strength", 0.75 if underwater else 0.25)
	_flash = maxf(0.0, _flash - delta * 1.5)
	var low := clampf((40.0 - pl.health) / 40.0, 0.0, 1.0) * (0.6 + 0.3 * sin(_t * 4.0))
	var o2 := clampf((15.0 - pl.oxygen) / 15.0, 0.0, 1.0) * 0.5
	danger_mat.set_shader_parameter("strength", clampf(_flash + low + o2, 0.0, 1.5))
	title_label.modulate.a = clampf(6.0 - _t, 0.0, 1.0)
	if _t > 20.0 and _t < 20.5 and help_panel.visible:
		help_panel.visible = false
