class_name GameMenu
extends CanvasLayer
## Start menu and pause menu. Both sit over the live world behind a frosted
## blur (you can still see the reef), with the settings in a glass panel on
## the left side of the screen.

enum Mode { NONE, START, PAUSE }

## true on the very first launch; "Menú principal" sets it again before
## reloading the scene so the start menu shows over the fresh world.
static var show_start := true

var mode := Mode.NONE
var root: Control
var backdrop: ColorRect
var center_box: VBoxContainer
var panel_vb: VBoxContainer
var settings_box: VBoxContainer
var main_buttons: VBoxContainer
var menu_cam: Camera3D
var _cam_t := 0.0
var _controls := {}


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.load_settings()


func open_start() -> void:
	mode = Mode.START
	_build()
	var g := Game.instance
	g.hud.visible = false
	g.player.process_mode = Node.PROCESS_MODE_DISABLED
	g.player.arms.visible = false
	menu_cam = Camera3D.new()
	menu_cam.fov = 70
	menu_cam.far = g.player.camera.far
	g.add_child(menu_cam)
	menu_cam.make_current()
	_update_cam(0.0)
	Audio.music("music_menu", 1.5)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_pause() -> void:
	var g := Game.instance
	if mode != Mode.NONE or g.player.dead:
		return
	if InventoryUI.instance and InventoryUI.instance.is_open:
		InventoryUI.instance.close()
	if DevMenu.instance and DevMenu.instance.is_open:
		DevMenu.instance.close()
	mode = Mode.PAUSE
	_build()
	get_tree().paused = true
	Audio.set_duck(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	var g := Game.instance
	Settings.save()
	if mode == Mode.START:
		g.hud.visible = true
		g.player.process_mode = Node.PROCESS_MODE_INHERIT
		g.player.camera.make_current()
		if menu_cam:
			menu_cam.queue_free()
			menu_cam = null
		show_start = false
		Audio.music("music_ambient", 4.0)
	Audio.set_duck(false)
	get_tree().paused = false
	mode = Mode.NONE
	if root:
		root.queue_free()
		root = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("release_mouse"):
		return
	if MapView.instance and MapView.instance.is_open:
		MapView.instance.close()
		get_viewport().set_input_as_handled()
		return
	if DevMenu.instance and DevMenu.instance.is_open:
		DevMenu.instance.close()
		get_viewport().set_input_as_handled()
		return
	if InventoryUI.instance and InventoryUI.instance.is_open:
		InventoryUI.instance.close()
		get_viewport().set_input_as_handled()
		return
	if mode == Mode.PAUSE:
		close()
		get_viewport().set_input_as_handled()
	elif mode == Mode.START:
		if settings_box and settings_box.visible:
			_show_settings(false)
			get_viewport().set_input_as_handled()
	else:
		open_pause()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var g := Game.instance
	if g == null:
		return
	if mode == Mode.START:
		_update_cam(delta)
	# test screenshots keep counting frames while the game is paused
	if get_tree().paused:
		g._frame += 1
		g._check_test_exit()


func _update_cam(delta: float) -> void:
	_cam_t += delta
	var c := Game.SPAWN + Vector3(0, -4, 0)
	var a := _cam_t * 0.035 + 0.6
	var p := c + Vector3(cos(a) * 24.0, 2.0 + sin(_cam_t * 0.21) * 1.2, sin(a) * 24.0)
	p.y = maxf(p.y, Terrain.height_at(p.x, p.z) + 4.0)
	menu_cam.global_position = p
	var look := c + Vector3(sin(_cam_t * 0.13) * 4.0, -3.0, 0)
	menu_cam.look_at(look, Vector3.UP)


# ------------------------------------------------------------------ layout

func _build() -> void:
	if root:
		root.queue_free()
	_controls.clear()
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UIStyle.theme()
	add_child(root)
	var paused := mode == Mode.PAUSE
	backdrop = UIStyle.blur_backdrop(root, 2.0 if paused else 1.2, 0.35)
	# center: the big title of the current screen
	center_box = VBoxContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_box.offset_left = 460
	center_box.alignment = BoxContainer.ALIGNMENT_CENTER
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center_box)
	if paused:
		var t := UIStyle.label("PAUSA", 96, Color.WHITE, 22)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center_box.add_child(t)
		var s := UIStyle.label("Pulsa Esc para continuar", 18, UIStyle.DIM, 2)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center_box.add_child(s)
	else:
		var t := UIStyle.label("ABYSS OF", 34, UIStyle.ACCENT, 16)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center_box.add_child(t)
		var t2 := UIStyle.label("GALÁPAGOS", 92, Color.WHITE, 14)
		t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center_box.add_child(t2)
		var s := UIStyle.label("Sobrevive en las profundidades volcánicas", 19, UIStyle.DIM, 2)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center_box.add_child(s)
	# left: glass panel with the menu buttons and the settings
	panel_vb = UIStyle.side_panel(root)
	var head := UIStyle.label("MENÚ" if not paused else "JUEGO EN PAUSA", 15, UIStyle.ACCENT, 5)
	panel_vb.add_child(head)
	panel_vb.add_child(UIStyle.divider())
	main_buttons = VBoxContainer.new()
	main_buttons.add_theme_constant_override("separation", 8)
	panel_vb.add_child(main_buttons)
	if paused:
		_button(main_buttons, "Continuar", close)
		_button(main_buttons, "Menú principal", _to_main_menu)
		_button(main_buttons, "Salir del juego", _quit)
	else:
		_button(main_buttons, "Jugar", close)
		_button(main_buttons, "Configuración", func(): _show_settings(true))
		_button(main_buttons, "Salir", _quit)
	settings_box = VBoxContainer.new()
	settings_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_vb.add_child(settings_box)
	_build_settings(settings_box)
	if not paused:
		_show_settings(false)
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel_vb.add_child(spacer)
		var help := UIStyle.label("WASD nadar · Espacio/Ctrl subir/bajar · Shift sprint\nE recoger · F linterna · B construir · H ayuda", 14, UIStyle.DIM)
		panel_vb.add_child(help)
	(main_buttons.get_child(0) as Button).grab_focus.call_deferred()


func _show_settings(on: bool) -> void:
	if mode != Mode.START:
		return
	settings_box.visible = on
	for b in main_buttons.get_children():
		b.visible = not on
	if on:
		for b in panel_vb.get_children():
			if b is Label and b.text.begins_with("WASD"):
				b.visible = false


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 48)
	b.pressed.connect(func(): Audio.play("ui_click", -6.0, 0.0))
	b.pressed.connect(cb)
	b.mouse_entered.connect(func(): Audio.play("ui_hover", -14.0, 0.02))
	parent.add_child(b)
	return b


func _build_settings(vb: VBoxContainer) -> void:
	vb.add_theme_constant_override("separation", 6)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	vb.add_child(gap)
	vb.add_child(UIStyle.label("CONFIGURACIÓN", 15, UIStyle.ACCENT, 5))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	_section(list, "Controles")
	_slider(list, "mouse_sens", "Sensibilidad del ratón", 0.2, 3.0, 0.05, func(v): return "%.2fx" % v)
	_check(list, "invert_y", "Invertir eje Y")
	_section(list, "Vídeo")
	_option(list, "quality", "Calidad gráfica", Settings.QUALITY_NAMES)
	_slider(list, "render_scale", "Escala de render", 0.5, 1.0, 0.05, func(v): return "%d%%" % int(round(v * 100)))
	_slider(list, "fov", "Campo de visión", 60.0, 100.0, 1.0, func(v): return "%d°" % int(v))
	_slider(list, "brightness", "Brillo", 0.6, 1.6, 0.05, func(v): return "%d%%" % int(round(v * 100)))
	_check(list, "fullscreen", "Pantalla completa")
	_check(list, "vsync", "Sincronización vertical (VSync)")
	_check(list, "show_fps", "Mostrar FPS")
	_section(list, "Audio")
	_slider(list, "volume", "Volumen general", 0.0, 1.0, 0.01, func(v): return "%d%%" % int(round(v * 100)))
	_slider(list, "music_volume", "Música", 0.0, 1.0, 0.01, func(v): return "%d%%" % int(round(v * 100)))
	_slider(list, "sfx_volume", "Efectos de sonido", 0.0, 1.0, 0.01, func(v): return "%d%%" % int(round(v * 100)))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var reset := Button.new()
	reset.text = "Restablecer"
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.pressed.connect(_reset)
	row.add_child(reset)
	if mode == Mode.START:
		var back := Button.new()
		back.text = "Volver"
		back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back.pressed.connect(func(): _show_settings(false))
		row.add_child(back)


func _section(parent: Control, text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	parent.add_child(gap)
	parent.add_child(UIStyle.label(text.to_upper(), 13, UIStyle.DIM, 3))
	parent.add_child(UIStyle.divider())


func _slider(parent: Control, key: String, text: String, lo: float, hi: float, step: float, fmt: Callable) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var l := UIStyle.label(text, 16)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(l)
	var val := UIStyle.label("", 16, UIStyle.ACCENT)
	top.add_child(val)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Settings.get_value(key))
	s.custom_minimum_size = Vector2(0, 24)
	s.focus_mode = Control.FOCUS_NONE
	box.add_child(s)
	val.text = fmt.call(s.value)
	s.value_changed.connect(func(v):
		val.text = fmt.call(v)
		Settings.set_value(key, v))
	s.drag_ended.connect(func(_c): Settings.save())
	_controls[key] = s


func _check(parent: Control, key: String, text: String) -> void:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = bool(Settings.get_value(key))
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on):
		Settings.set_value(key, on)
		Settings.save())
	parent.add_child(c)
	_controls[key] = c


func _option(parent: Control, key: String, text: String, names: Array) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := UIStyle.label(text, 16)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var o := OptionButton.new()
	for n in names:
		o.add_item(n)
	o.selected = int(Settings.get_value(key))
	o.custom_minimum_size = Vector2(130, 0)
	o.focus_mode = Control.FOCUS_NONE
	o.item_selected.connect(func(i):
		Settings.set_value(key, i)
		Settings.save())
	row.add_child(o)
	_controls[key] = o


func _reset() -> void:
	Settings.reset()
	Settings.save()
	for k in _controls:
		var c: Control = _controls[k]
		var v: Variant = Settings.get_value(k)
		if c is HSlider:
			(c as HSlider).value = float(v)
		elif c is CheckButton:
			(c as CheckButton).set_pressed_no_signal(bool(v))
		elif c is OptionButton:
			(c as OptionButton).selected = int(v)


func _to_main_menu() -> void:
	Settings.save()
	show_start = true
	get_tree().paused = false
	get_tree().reload_current_scene()


func _quit() -> void:
	Settings.save()
	Audio.quit_game(get_tree())
