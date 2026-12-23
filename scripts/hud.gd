class_name HUD
extends CanvasLayer
## Diver heads-up display, drawn as if on the inside of the dive mask:
## the mask's frame, a compass strip with depth and the time of day on top,
## round vitals gauges (oxygen, health, energy) bottom-left, notification
## cards, control hints, hazards, habitat status, build menu, and screen
## effects (water running down the glass after surfacing, damage flash).

const INFO := 0
const GOOD := 1
const WARN := 2
const DANGER := 3
const MSG_COLORS := [Color(0.8, 0.9, 1.0), Color(0.5, 1.0, 0.6), Color(1.0, 0.8, 0.3), Color(1.0, 0.3, 0.25)]
const ACCENT := Color(0.45, 0.9, 1.0)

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

# the dive mask as you see it from inside: dark rubber frame in the corners, a
# bright rim where the glass meets it, darkening near the rim and a faint
# reflection on the glass. While the hands move the mask, shift and zoom follow
# the 3D one (DiverArms.mask_frame)
const MASK_SHADER := """
shader_type canvas_item;
uniform float strength = 1.0;
uniform vec2 shift = vec2(0.0);
uniform float zoom = 1.0;
void fragment() {
	vec2 uv = (UV - 0.5 - shift) / zoom + 0.5;
	vec2 q = abs(uv - 0.5) * 2.0;
	float n = 4.2;
	float r = pow(pow(q.x / 1.04, n) + pow(q.y / 1.1, n), 1.0 / n);
	float glass = 1.0 - smoothstep(0.985, 1.0, r);
	// silicone skirt from the glass edge to the outer edge of the mask body
	float frame = smoothstep(0.985, 1.0, r) * (1.0 - smoothstep(1.26, 1.30, r));
	float rim = exp(-pow((r - 0.975) / 0.008, 2.0));
	float shade = smoothstep(0.78, 0.985, r) * 0.35 * glass;
	// reflection streak across the upper-left glass
	float streak = exp(-pow((uv.x * 0.8 + uv.y - 0.42) / 0.035, 2.0)) * smoothstep(0.55, 0.1, uv.y) * 0.06 * glass;
	vec3 rubber = vec3(0.012, 0.02, 0.026) + vec3(0.03, 0.06, 0.07) * smoothstep(1.06, 1.0, r);
	vec3 col = mix(vec3(0.0, 0.02, 0.03), rubber, frame);
	col = mix(col, vec3(0.55, 0.85, 0.95), rim * 0.35 * (1.0 - frame));
	col = mix(col, vec3(0.8, 0.95, 1.0), streak);
	float a = max(max(frame, shade), max(rim * 0.35, streak));
	COLOR = vec4(col, a * strength);
}
"""

# water left on the mask after surfacing: a sheet that runs off, beads stuck
# to the glass and drops sliding down, each refracting (upside-down lens) what
# is behind it. Where the hand has passed (behind its edge `wipe`, and as far as
# the fingertips reach, `wipe_arc`) the glass is clean but for a few beads and the
# fingers' smears, and the water they pushed stays along the rim of that arc.
const WET_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float wet = 0.0;
uniform vec4 wipe = vec4(0.0, 0.0, 1.0, 0.0);   // a point of the hand's trailing edge and the way to the clean glass
uniform vec3 wipe_arc = vec3(0.0);              // centre and radius (0: not wiped yet); from the view's centre, in its heights
uniform float t = 0.0;
uniform float aspect = 1.7778;
vec2 h2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}
// how far inside the arc the fingertips reach a point is
float inside(vec2 q) {
	return wipe_arc.z - length(q - wipe_arc.xy);
}
// 1 where the hand has passed
float cleaned(vec2 q) {
	return smoothstep(0.02, 0.09, dot(q - wipe.xy, wipe.zw)) * smoothstep(0.0, 0.03, inside(q));
}
// one layer of beads: offset (refraction) in xy, coverage in z. There are `density`
// of them (x on the wet glass, y where the hand has passed, z along the edge it left)
vec3 beads(vec2 p, vec2 shift, float scale, vec3 density3, float amount) {
	vec2 g = (p + shift) * scale;
	vec2 id = floor(g);
	vec2 r = h2(id);
	vec2 r2 = h2(id + 17.3);
	vec2 at = 0.5 + (r - 0.5) * 0.6;
	vec2 d = fract(g) - at;
	vec2 q = (id + at) / scale - shift - vec2(aspect, 1.0) * 0.5;   // a drop is there or not, never half of it
	float clean = cleaned(q);
	float edge = smoothstep(0.02, 0.09, dot(q - wipe.xy, wipe.zw)) * step(0.001, wipe_arc.z) * smoothstep(0.028, 0.006, abs(inside(q) + 0.004));
	float density = max(mix(density3.x, density3.y, clean), density3.z * edge);
	float rad = min(0.12 + r2.x * 0.22, min(min(at.x, 1.0 - at.x), min(at.y, 1.0 - at.y))) * smoothstep(0.0, 0.4, amount - r.y * 0.5);
	d.y *= 1.0 + 0.35 * step(0.0, d.y);   // a little heavier at the bottom
	float l = length(d);
	float m = smoothstep(rad, rad * 0.75, l) * step(1.0 - density, r2.y);
	// a drop is a small lens: it shows the scene flipped and squeezed
	return vec3(-d / max(rad, 0.01) * 0.035 / scale * 14.0 * m, m);
}
void fragment() {
	vec2 p = UV * vec2(aspect, 1.0);
	vec2 q = p - vec2(aspect, 1.0) * 0.5;
	float clean = cleaned(q);
	float sheet = smoothstep(0.55, 1.0, wet) * (1.0 - clean);
	vec2 off = vec2(0.0);
	float cover = 0.0;
	// three sizes of beads; richer coverage so water on the mask glass reads immediately
	vec3 b1 = beads(p, vec2(0.0), 6.5, vec3(0.32, 0.03, 0.0), wet);
	vec3 b2 = beads(p, vec2(3.1), 13.5, vec3(0.42, 0.06, 0.30), wet);
	vec3 b3 = beads(p, vec2(7.7), 25.0, vec3(0.48, 0.12, 0.85), wet);
	off += (b1.xy + b2.xy + b3.xy) * 1.25;
	cover = max(b1.z, max(b2.z, b3.z));
	// drops running down, each with a glistening trail
	for (int k = 0; k < 3; k++) {
		float sc = k == 0 ? 5.5 : (k == 1 ? 9.5 : 14.0);
		vec2 pp = p * sc + vec2(float(k) * 0.43, 0.0);
		float ci = floor(pp.x);
		vec2 rr = h2(vec2(ci, float(k) * 7.3));
		float y = (fract(t * (0.10 + rr.y * 0.22) + rr.x) * 1.35 - 0.15) * sc;
		vec2 c = vec2(ci + 0.5 + (rr.x - 0.5) * 0.5, y);
		vec2 dd = pp - c;
		float drop = smoothstep(0.34, 0.18, length(dd * vec2(1.0, 0.78)));
		float trail = smoothstep(0.06, 0.012, abs(dd.x)) * step(dd.y, 0.0) * smoothstep(-3.0, 0.0, dd.y) * 0.52;
		float on = step(0.28, rr.y) * smoothstep(0.10, 0.45, wet) * (1.0 - clean * 0.85);
		off += (-dd * 0.06 * drop / sc * 7.5 + vec2(dd.x, 0.0) * 0.024 * trail) * on;
		cover = max(cover, max(drop, trail) * on);
	}
	// the fingers leave smears for a moment, along the way they went
	float around = length(q - wipe_arc.xy);
	float smear = clean * exp(-dot(q - wipe.xy, wipe.zw) * 4.0) * smoothstep(0.1, 0.4, wet);
	off += normalize(q - wipe_arc.xy) * sin(around * 210.0 + 2.5 * sin(around * 57.0)) * 0.0035 * smear;
	// the sheet ripples and blurs everything slightly like real seawater running off glass
	off += vec2(sin(UV.y * 40.0 + t * 2.0), cos(UV.x * 31.0 - t * 1.7)) * 0.0085 * sheet;
	float blur = sheet * 3.4 + (1.0 - clean) * smoothstep(0.15, 0.65, wet) * 1.05;
	vec3 col = textureLod(screen, SCREEN_UV + off, blur * (1.0 - cover * 0.85)).rgb;
	// a drop is clear water: subtle dark rim + cool crisp specular highlight + faint aqua sheen
	float edge_d = cover * (1.0 - cover) * 4.0;
	col *= 1.0 - 0.15 * edge_d;
	col += vec3(0.32, 0.38, 0.40) * smoothstep(0.008, 0.028, -off.y) * cover;
	col = mix(col, col * vec3(0.92, 0.98, 1.02) + vec3(0.02, 0.05, 0.06), sheet * 0.45);
	float a = max(max(sheet, cover), max((1.0 - clean) * smoothstep(0.08, 0.45, wet) * 0.72, smear));
	COLOR = vec4(col, a * clamp(wet * 4.5, 0.0, 1.0));
}
"""

# the sight going when the air runs out (Player.sight_lost): it blurs and greys, and
# the dark closes in from the edges until there is only the light overhead, then nothing
const SIGHT_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float lost = 0.0;
uniform float t = 0.0;
uniform float aspect = 1.7778;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.46)) * vec2(aspect * 0.8, 1.0);
	float a = atan(p.y, p.x);
	float r = length(p) + 0.018 * sin(a * 3.0 + t * 0.6) + 0.012 * sin(a * 5.0 - t * 0.9);
	float rim = mix(1.05, -0.62, lost);
	float dark = smoothstep(rim, rim + 0.62, r);
	vec3 col = textureLod(screen, SCREEN_UV, lost * mix(1.2, 4.2, smoothstep(0.05, 0.75, r))).rgb;
	float g = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(g) * vec3(0.82, 0.97, 1.06), 0.75 * smoothstep(0.1, 0.8, lost));
	COLOR = vec4(mix(col, vec3(0.0, 0.006, 0.011), dark * dark * (3.0 - 2.0 * dark)), 1.0);
}
"""

const HELP_TEXT := """[b]ABYSS OF GALÁPAGOS — CONTROLES[/b]
WASD  mover/nadar   ·   Ratón  mirar   ·   Espacio / Ctrl  subir / bajar (Ctrl/C agacharse en tierra)   ·   Shift  esprintar
E  recolectar   ·   F  linterna   ·   G  poner/quitar máscara   ·   Q  comer comida marina   ·   R  reparar traje / casco
B  construir hábitat (1-6 pieza, Clic colocar, X desmantelar)   ·   Tab / I  inventario 3D y especies   ·   M  mapa   ·   F9  Dev Menu

[b]SUPERVIVENCIA[/b]  Sin regeneración automática de salud: recolecta y come algas, ostras, erizos o langostinos (Q / Inventario) para curarte y saciar el hambre.
Quitarse la máscara bajo el agua drena O₂ y energía muy rápido. Las mordidas del Vent Wraith dañan tu traje (repáralo con Titanio + Cobre)."""

var hazard_label: Label
var prompt_label: Label
var base_label: Label
var base_panel: PanelContainer
var build_box: HBoxContainer
var build_slots: Array[PanelContainer] = []
var build_reason: Label
var msg_box: VBoxContainer
var mask_mat: ShaderMaterial
var frame_mat: ShaderMaterial
var wet_mat: ShaderMaterial
var wet_rect: ColorRect
var danger_mat: ShaderMaterial
var sight_mat: ShaderMaterial
var sight_rect: ColorRect
var _sight_copy: BackBufferCopy
var death_box: VBoxContainer
var death_title: Label
var death_line: Label
var _death_t := -1.0          # seconds since the last words were asked for (< 0: none)
var _wake := 0.0              # 1 .. 0 coming to after dying
var _dash: Array[CanvasItem] = []   # what goes out with the diver
var help_panel: PanelContainer
var title_label: Label
var crosshair: Control
var compass: _Compass
var vitals: _Vitals
var hints: Label
var biome_label: Label
var light_icon: TextureRect
var fly_badge: HBoxContainer
var dread := 0.0               # horror proximity intensity (0..1) driven by nearby Vent Wraith

var wet := 0.0                 # water on the mask glass (0 dry .. 1 just surfaced)
var wiped := 0.0               # 0 .. 1: how much of the glass the hand has wiped
var _messages: Array = []
var _flash := 0.0
var _bare_eyes := 0.0
var _t := 0.0
var _frame_vis := 1.0
var show_fps := false
var _fps_label: Label


func _ready() -> void:
	layer = 10
	_build()


func _label(text: String, size := 16, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel_style(alpha := 0.45) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.02, 0.1, 0.14, alpha)
	s.set_corner_radius_all(10)
	s.set_content_margin_all(10)
	s.set_border_width_all(1)
	s.border_color = Color(0.45, 0.85, 1.0, 0.3)
	return s


func _overlay(code: String) -> ShaderMaterial:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	r.material = mat
	add_child(r)
	return mat


func _build() -> void:
	wet_mat = _overlay(WET_SHADER)
	wet_rect = get_child(get_child_count() - 1)
	mask_mat = _overlay(VIGNETTE_SHADER)
	mask_mat.set_shader_parameter("tint", Color(0, 0.02, 0.04))
	mask_mat.set_shader_parameter("inner", 0.42)
	danger_mat = _overlay(VIGNETTE_SHADER)
	danger_mat.set_shader_parameter("tint", Color(0.7, 0.0, 0.0))
	danger_mat.set_shader_parameter("inner", 0.2)
	frame_mat = _overlay(MASK_SHADER)
	# the water on the glass (WET_SHADER) copies the screen before the mask is drawn on
	# it; the sight has to blur what there is now, mask and all
	_sight_copy = BackBufferCopy.new()
	_sight_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_sight_copy.visible = false
	add_child(_sight_copy)
	sight_mat = _overlay(SIGHT_SHADER)
	sight_rect = get_child(get_child_count() - 1)
	sight_rect.visible = false
	var overlays := get_child_count()

	# compass + depth + clock (top centre)
	compass = _Compass.new()
	compass.hud = self
	compass.anchor_left = 0.5
	compass.anchor_right = 0.5
	compass.offset_left = -330
	compass.offset_right = 330
	compass.offset_top = 14
	compass.offset_bottom = 120
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(compass)

	# hazards under the compass
	hazard_label = _label("", 19, Color(1, 0.4, 0.3))
	hazard_label.anchor_left = 0.0
	hazard_label.anchor_right = 1.0
	hazard_label.offset_top = 124
	hazard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hazard_label)

	# vitals gauges (bottom-left: Health, Stamina, Oxygen dial, Hunger, Suit integrity)
	vitals = _Vitals.new()
	vitals.hud = self
	vitals.anchor_top = 1.0
	vitals.anchor_bottom = 1.0
	vitals.offset_left = 72
	vitals.offset_right = 460
	vitals.offset_top = -255
	vitals.offset_bottom = -78
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vitals)

	# fly mode indicator (top-left under FPS)
	fly_badge = HBoxContainer.new()
	fly_badge.position = Vector2(70, 66)
	fly_badge.add_theme_constant_override("separation", 6)
	fly_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_badge.add_child(HudIcons.rect("fly", 18))
	fly_badge.add_child(_label("MODO VUELO ACTIVO  [ñ ×3]", 14, Color(0.55, 1.0, 0.85)))
	fly_badge.visible = false
	add_child(fly_badge)

	# biome + flashlight (top-right, inside the mask)
	var tr := HBoxContainer.new()
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_left = -420
	tr.offset_right = -70
	tr.offset_top = 40
	tr.alignment = BoxContainer.ALIGNMENT_END
	tr.add_theme_constant_override("separation", 8)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	tr.add_child(HudIcons.rect("biome", 20))
	biome_label = _label("", 16, Color(0.7, 0.92, 1.0))
	tr.add_child(biome_label)
	light_icon = HudIcons.rect("flashlight", 22)
	tr.add_child(light_icon)

	# habitat status (right)
	base_panel = PanelContainer.new()
	base_panel.add_theme_stylebox_override("panel", _panel_style())
	base_panel.anchor_left = 1.0
	base_panel.anchor_right = 1.0
	base_panel.offset_left = -330
	base_panel.offset_right = -70
	base_panel.offset_top = 80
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

	# crosshair: a small ring
	crosshair = _Reticle.new()
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -12
	crosshair.offset_right = 12
	crosshair.offset_top = -12
	crosshair.offset_bottom = 12
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair)
	prompt_label = _label("", 18, Color(1, 1, 0.85))
	prompt_label.anchor_left = 0.0
	prompt_label.anchor_right = 1.0
	prompt_label.anchor_top = 0.5
	prompt_label.anchor_bottom = 0.5
	prompt_label.offset_top = 30
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(prompt_label)

	# notification cards (left middle)
	msg_box = VBoxContainer.new()
	msg_box.position = Vector2(56, 300)
	msg_box.add_theme_constant_override("separation", 6)
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(msg_box)

	# control hints (bottom centre)
	hints = _label("Inventario (Tab)  ·  Máscara (G)  ·  Comer (Q)  ·  Agacharse (Ctrl)  ·  Construir (B)  ·  Linterna (F)  ·  Dev (F9)", 13, Color(0.85, 0.95, 1.0, 0.85))
	hints.anchor_left = 0.0
	hints.anchor_right = 1.0
	hints.anchor_top = 1.0
	hints.anchor_bottom = 1.0
	hints.offset_top = -78
	hints.offset_bottom = -52
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hints)

	# build bar (bottom centre)
	var bwrap := VBoxContainer.new()
	bwrap.anchor_left = 0.5
	bwrap.anchor_right = 0.5
	bwrap.anchor_top = 1.0
	bwrap.anchor_bottom = 1.0
	bwrap.offset_left = -560
	bwrap.offset_right = 560
	bwrap.offset_top = -170
	bwrap.offset_bottom = -64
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
	help_panel.offset_top = 150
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
	title_label.anchor_top = 0.68
	title_label.anchor_bottom = 0.68
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title_label)

	for i in range(overlays, get_child_count()):
		if get_child(i) is CanvasItem:
			_dash.append(get_child(i))

	# the last words, on the dark
	death_box = VBoxContainer.new()
	death_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_box.alignment = BoxContainer.ALIGNMENT_CENTER
	death_box.add_theme_constant_override("separation", 14)
	death_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_box.visible = false
	add_child(death_box)
	death_title = _label("", 46, Color(0.86, 0.95, 1.0))
	death_line = _label("", 20, Color(0.62, 0.8, 0.88))
	for l: Label in [death_title, death_line, _label("Pierdes la mitad de tus materiales", 15, Color(0.45, 0.58, 0.64))]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		death_box.add_child(l)


## A notification card: coloured accent on the left, text on a dark glass.
func message(text: String, kind := INFO) -> void:
	var card := PanelContainer.new()
	var st := _panel_style(0.55)
	st.border_width_left = 4
	st.border_color = MSG_COLORS[kind]
	st.content_margin_left = 14
	st.content_margin_top = 7
	st.content_margin_bottom = 7
	card.add_theme_stylebox_override("panel", st)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(text, 15, MSG_COLORS[kind].lerp(Color.WHITE, 0.45))
	l.add_theme_constant_override("outline_size", 0)
	card.add_child(l)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	msg_box.add_child(card)
	_messages.append([card, 7.0])
	while _messages.size() > 5:
		var old: Control = _messages.pop_front()[0]
		old.queue_free()


func flash_damage(amount: float) -> void:
	_flash = clampf(_flash + amount, 0.0, 1.2)


## Water on the glass (called when the diver's head breaks the surface).
func splash_mask(amount := 1.0) -> void:
	wet = maxf(wet, amount)
	_reset_wipe()


## How much water there is on the glass to look through (0 with the head under water).
func drops() -> float:
	return wet if wet_rect.visible else 0.0


## The hand is wiping the visor: `edge` is a point of its trailing edge and `side` the
## way to the glass it leaves clean, `arc` what its fingertips reach (centre, radius);
## from the centre of the view, y down, in view heights. `done` goes from 0 to 1.
func wipe_mask(edge: Vector2, side: Vector2, arc: Vector3, done: float) -> void:
	wiped = maxf(wiped, done)
	wet_mat.set_shader_parameter("wipe", Vector4(edge.x, edge.y, side.x, side.y))
	wet_mat.set_shader_parameter("wipe_arc", arc)


func _reset_wipe() -> void:
	wiped = 0.0
	wet_mat.set_shader_parameter("wipe_arc", Vector3.ZERO)


## What it says once everything is dark (Player.sight_lost).
func show_death(cause: String, line := "") -> void:
	death_title.text = cause
	death_line.text = line
	death_line.visible = line != ""
	_death_t = 0.0


func hide_death() -> void:
	_death_t = -1.0
	_wake = 1.0


## The sight and the dash as the diver dies and comes to.
func _update_sight(pl: Player, delta: float) -> void:
	var lost := maxf(pl.sight_lost(), _wake * _wake)
	_wake = maxf(0.0, _wake - delta / 1.8)
	sight_rect.visible = lost > 0.004
	_sight_copy.visible = sight_rect.visible
	if sight_rect.visible:
		var vs := get_viewport().get_visible_rect().size
		sight_mat.set_shader_parameter("lost", lost)
		sight_mat.set_shader_parameter("t", _t)
		sight_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	var a := move_toward(_dash[0].modulate.a, 0.0 if pl.dead or _wake > 0.5 else 1.0, delta * 1.6)
	if a != _dash[0].modulate.a:
		for d in _dash:
			d.modulate.a = a
	if _death_t >= 0.0 and lost > 0.97:
		_death_t += delta
	death_box.visible = _death_t > 0.0
	if death_box.visible:
		death_title.modulate.a = smoothstep(0.0, 1.0, _death_t)
		death_line.modulate.a = smoothstep(0.7, 1.7, _death_t)
		death_box.get_child(2).modulate.a = smoothstep(1.5, 2.4, _death_t)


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
		_fps_label.position = Vector2(70, 40)
		add_child(_fps_label)
	if _fps_label:
		_fps_label.visible = show_fps
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	var pl := g.player
	compass.queue_redraw()
	vitals.queue_redraw()
	biome_label.text = "HABITAT INTERIOR" if pl.in_base else Terrain.biome_at(pl.global_position)
	light_icon.modulate = Color(1, 1, 1, 1) if pl.flashlight_on else Color(0.5, 0.5, 0.5, 0.45)
	hazard_label.text = "   ·   ".join(pl.hazards) if not pl.hazards.is_empty() and fmod(_t, 0.8) < 0.6 else ""

	# interaction prompt
	if pl.interact_target != null and is_instance_valid(pl.interact_target) and not pl.builder.active:
		prompt_label.text = "[E] Recoger %s" % pl.interact_target.display_name()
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
	hints.visible = not b.active
	if b.active:
		for i in build_slots.size():
			var s := build_slots[i].get_theme_stylebox("panel") as StyleBoxFlat
			var sel := i == b.selected
			s.border_color = Color(1.0, 0.8, 0.2, 1.0) if sel else Color(0.4, 0.8, 1.0, 0.25)
			s.set_border_width_all(3 if sel else 1)
		var pv: Dictionary = b.placement
		build_reason.text = ("Ready — click to build" if pv.get("valid", false) else str(pv.get("reason", ""))) if not pv.is_empty() else ""
		build_reason.add_theme_color_override("font_color", Color(0.5, 1, 0.6) if pv.get("valid", false) else Color(1, 0.7, 0.35))

	# notification cards fade
	for i in range(_messages.size() - 1, -1, -1):
		var e: Array = _messages[i]
		e[1] -= delta
		var c: Control = e[0]
		c.modulate.a = clampf(e[1], 0.0, 1.0)
		if e[1] <= 0.0:
			c.queue_free()
			_messages.remove_at(i)

	# screen fx
	if fly_badge:
		fly_badge.visible = pl.fly_mode
	var cam_wave := Water.wave_height(pl.camera.global_position.x, pl.camera.global_position.z)
	var underwater := pl.camera.global_position.y < cam_wave - 0.04 and not pl.in_base
	var deep_submerged := pl.camera.global_position.y < cam_wave - 0.12 and not pl.in_base
	# the mask's frame goes with the 3D mask the hands take off or bring back
	var lift := pl.mask_lift()
	# bare eyes under water: the view reddens once the mask is out of the way
	_bare_eyes = move_toward(_bare_eyes, 1.0 if underwater and lift > 0.7 and not pl.fly_mode else 0.0, delta * 2.0)
	mask_mat.set_shader_parameter("strength", lerpf(0.55, 0.88, lift) if underwater else 0.15)
	_frame_vis = move_toward(_frame_vis, 0.0 if pl.dead and not underwater else 1.0, delta * 3.8)
	_update_sight(pl, delta)
	var frame := pl.arms.mask_frame()
	frame_mat.set_shader_parameter("shift", frame[0])
	frame_mat.set_shader_parameter("zoom", frame[1])
	frame_mat.set_shader_parameter("strength", _frame_vis * float(frame[2]))
	var vs := get_viewport().get_visible_rect().size
	# Snappy natural clearing (~2.2 s un-wiped, ~1.2 s once wiped); clears immediately if mask removed
	wet = maxf(0.0, wet - delta * lerpf(0.32, 0.95, wiped * wiped))
	if deep_submerged or lift > 0.2:
		# a wave over the head right after a dive leaves the glass as wet as it was,
		# until the hand has wiped it
		wet = maxf(wet, 0.85) if wet > 0.0 and lift <= 0.2 and pl.surfacing_t < 2.5 and wiped < 0.6 else 0.0
		_reset_wipe()
	wet_rect.visible = wet > 0.005 and not deep_submerged
	if wet_rect.visible:
		wet_mat.set_shader_parameter("wet", wet * (1.0 - lift / 0.2))
		wet_mat.set_shader_parameter("t", _t)
		wet_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_flash = maxf(0.0, _flash - delta * 1.5)
	dread = move_toward(dread, 0.0, delta * 1.2)
	# red is for wounds: out of air the sight just goes (_update_sight)
	var hurt := 1.0 - maxf(minf(pl.choke * 4.0, 1.0), minf(maxf(pl.dying, 0.0), 1.0))
	var low := clampf((40.0 - pl.health) / 40.0, 0.0, 1.0) * (0.6 + 0.3 * sin(_t * 4.0)) * hurt
	var o2 := clampf((pl.max_oxygen() * 0.20 - pl.oxygen) / maxf(pl.max_oxygen() * 0.20, 1.0), 0.0, 1.0) * 0.5 * hurt
	var dread_pulse := dread * (0.35 + 0.25 * absf(sin(_t * 5.2)))
	danger_mat.set_shader_parameter("strength", clampf(_flash + low + o2 + dread_pulse + 0.28 * _bare_eyes, 0.0, 1.5))
	title_label.self_modulate.a = clampf(6.0 - _t, 0.0, 1.0)
	if _t > 20.0 and _t < 20.5 and help_panel.visible:
		help_panel.visible = false


## Compass strip: headings slide past the centre marker; depth and the clock
## sit underneath.
class _Compass extends Control:
	var hud: HUD
	const NAMES := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SO", 270: "O", 315: "NO"}

	func _draw() -> void:
		var g := Game.instance
		if g == null or g.player == null:
			return
		var pl := g.player
		var font := ThemeDB.fallback_font
		var w := size.x
		var cx := w * 0.5
		var fwd := -pl.global_transform.basis.z
		var heading := fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
		var span := 150.0      # degrees shown across the strip
		var y0 := 22.0
		# soft band, fading at the ends
		for i in 24:
			var a := 1.0 - absf((i + 0.5) / 24.0 - 0.5) * 2.0
			draw_rect(Rect2(w * i / 24.0, 4, w / 24.0 + 1, 34), Color(0.0, 0.08, 0.12, 0.38 * a * a))
		var start := int(floor((heading - span * 0.5) / 5.0)) * 5
		for deg in range(start, int(heading + span * 0.5) + 5, 5):
			var x := cx + (deg - heading) / span * w
			var a := clampf(1.0 - absf(x - cx) / (w * 0.5), 0.0, 1.0)
			if a <= 0.0:
				continue
			var d := posmod(deg, 360)
			var col := Color(0.85, 0.97, 1.0, a)
			if NAMES.has(d):
				var s: String = NAMES[d]
				var fs := 22 if s.length() == 1 else 17
				var sw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(font, Vector2(x - sw * 0.5, y0 + 8), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.85, 0.45, a) if d == 0 else col)
			elif d % 15 == 0:
				var s := str(d)
				var sw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
				draw_string(font, Vector2(x - sw * 0.5, y0 + 5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(col, a * 0.75))
			else:
				draw_line(Vector2(x, y0 - 4), Vector2(x, y0 + 2), Color(col, a * 0.5), 1.0)
		# centre marker
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 7, 0), Vector2(cx + 7, 0), Vector2(cx, 8)]), HUD.ACCENT)
		draw_line(Vector2(w * 0.12, 40), Vector2(w * 0.88, 40), Color(0.6, 0.9, 1.0, 0.25), 1.0)
		# depth (big) with an arc beneath, clock beside it
		var depth := pl.get_depth()
		var crush := pl.effective_crush_depth()
		var dc := Color(0.85, 0.97, 1.0)
		if depth > crush:
			dc = Color(1, 0.25, 0.2) if fmod(hud._t, 0.5) < 0.25 else Color(1, 0.8, 0.3)
		elif depth > crush - 20.0:
			dc = Color(1, 0.75, 0.3)
		var ds := "%d m" % int(depth)
		var dw := font.get_string_size(ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		draw_string_outline(font, Vector2(cx - dw * 0.5, 78), ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 4, Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(cx - dw * 0.5, 78), ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, dc)
		draw_arc(Vector2(cx, 58), 46.0, deg_to_rad(35), deg_to_rad(145), 24, Color(HUD.ACCENT, 0.7), 2.5, true)
		# clock: sun or moon symbol + time
		var day := g.daylight > 0.5
		var ix := cx + 86.0
		if day:
			draw_circle(Vector2(ix, 66), 6.0, Color(1.0, 0.85, 0.4))
			for k in 8:
				var a := TAU * k / 8.0
				draw_line(Vector2(ix, 66) + Vector2(cos(a), sin(a)) * 8.5, Vector2(ix, 66) + Vector2(cos(a), sin(a)) * 11.0, Color(1.0, 0.85, 0.4), 1.5)
		else:
			draw_circle(Vector2(ix, 66), 7.0, Color(0.8, 0.88, 1.0))
			draw_circle(Vector2(ix + 3.5, 63.5), 6.0, Color(0.02, 0.06, 0.1))
		var ct := g.clock_text()
		draw_string_outline(font, Vector2(ix + 16, 72), ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(ix + 16, 72), ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.95, 1.0, 0.9))


## Round gauges: a large oxygen dial and smaller health / energy rings.
class _Vitals extends Control:
	var hud: HUD

	func _ring(c: Vector2, r: float, v: float, col: Color, width: float) -> void:
		draw_circle(c, r + width * 0.5 + 3.0, Color(0.0, 0.06, 0.09, 0.55))
		draw_arc(c, r, 0.0, TAU, 48, Color(col, 0.18), width, true)
		if v > 0.001:
			draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(v, 0.0, 1.0), 64, col, width, true)

	func _text(font: Font, s: String, center: Vector2, fs: int, col: Color) -> void:
		var sz := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2(center.x - sz.x * 0.5, center.y + fs * 0.35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func _draw() -> void:
		var g := Game.instance
		if g == null or g.player == null:
			return
		var pl := g.player
		var font := ThemeDB.fallback_font
		var t := hud._t
		# Left column: Health + Stamina; Right side of O2 dial: Hunger + Suit integrity
		var hc := Vector2(36, 50)
		var hv := pl.health / 100.0
		var hcol := Color(0.95, 0.3, 0.28) if hv > 0.35 or fmod(t, 0.6) < 0.4 else Color(1, 0.7, 0.6)
		_ring(hc, 25.0, hv, hcol, 4.8)
		var hi := HudIcons.tex("health", 22)
		if hi:
			draw_texture_rect(hi, Rect2(hc - Vector2(11, 11), Vector2(22, 22)), false)
		var sc := Vector2(36, 122)
		_ring(sc, 25.0, pl.stamina / 100.0, Color(0.98, 0.82, 0.3), 4.8)
		var si := HudIcons.tex("stamina", 22)
		if si:
			draw_texture_rect(si, Rect2(sc - Vector2(11, 11), Vector2(22, 22)), false)
		# Hunger ring
		var hgc := Vector2(256, 50)
		var hgv := pl.hunger / 100.0
		var hgcol := Color(0.96, 0.58, 0.22) if hgv > 0.25 or fmod(t, 0.6) < 0.4 else Color(1.0, 0.32, 0.24)
		_ring(hgc, 25.0, hgv, hgcol, 4.8)
		var hgi := HudIcons.tex("hunger", 22)
		if hgi:
			draw_texture_rect(hgi, Rect2(hgc - Vector2(11, 11), Vector2(22, 22)), false)
		# Suit integrity ring
		var stc := Vector2(256, 122)
		var stv := pl.suit_integrity / 100.0
		var stcol := Color(0.32, 0.88, 0.76) if stv > 0.5 else (Color(1.0, 0.72, 0.24) if stv > 0.25 else Color(1.0, 0.28, 0.25))
		_ring(stc, 25.0, stv, stcol, 4.8)
		var sti := HudIcons.tex("suit", 22)
		if sti:
			draw_texture_rect(sti, Rect2(stc - Vector2(11, 11), Vector2(22, 22)), false)
		# oxygen dial (scales dynamically with upgraded diving masks!)
		var oc := Vector2(146, 86)
		var o2_cap := pl.max_oxygen()
		var o2 := pl.oxygen / o2_cap
		var ocol := Color(0.35, 0.88, 1.0) if o2 > 0.25 else (Color(1.0, 0.35, 0.25) if fmod(t, 0.5) < 0.3 else Color(1.0, 0.75, 0.4))
		_ring(oc, 60.0, o2, ocol, 9.0)
		# tick marks around the dial
		for i in 20:
			var a := -PI * 0.5 + TAU * i / 20.0
			var d := Vector2(cos(a), sin(a))
			draw_line(oc + d * 47.0, oc + d * 51.0, Color(0.7, 0.95, 1.0, 0.35), 1.5)
		var o2_tag := "O₂" if pl.mask_tier == 0 else ("O₂ Mk%d" % (pl.mask_tier + 1))
		_text(font, o2_tag, oc + Vector2(0, -20), 18 if pl.mask_tier > 0 else 20, Color(0.75, 0.95, 1.0, 0.85))
		_text(font, str(int(ceil(pl.oxygen))), oc + Vector2(0, 12), 34, Color(1, 1, 1))
		_text(font, "/ %ds" % int(o2_cap), oc + Vector2(0, 36), 12, Color(0.75, 0.95, 1.0, 0.65))


class _Reticle extends Control:
	func _draw() -> void:
		var c := size * 0.5
		draw_arc(c, 7.0, 0.0, TAU, 32, Color(1, 1, 1, 0.55), 1.5, true)
		draw_circle(c, 1.5, Color(1, 1, 1, 0.7))
