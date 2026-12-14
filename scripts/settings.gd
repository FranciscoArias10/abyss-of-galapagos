class_name Settings
extends RefCounted
## Player settings: saved to user://settings.cfg and applied live.

const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Bajo", "Medio", "Alto", "Ultra"]

static var mouse_sens := 1.0        # multiplier
static var invert_y := false
static var fov := 78.0
static var fullscreen := false
static var vsync := true
static var quality := 2             # 0..3
static var render_scale := 1.0      # 0.5..1.0
static var brightness := 1.0        # exposure multiplier
static var volume := 0.8            # 0..1
static var music_volume := 0.7
static var sfx_volume := 0.9
static var show_fps := false
static var _loaded := false

static var DEFAULTS := {
	"mouse_sens": 1.0, "invert_y": false, "fov": 78.0, "fullscreen": false, "vsync": true,
	"quality": 2, "render_scale": 1.0, "brightness": 1.0, "volume": 0.8, "show_fps": false, "music_volume": 0.7, "sfx_volume": 0.9,
}


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for k in DEFAULTS:
		set_value(k, cf.get_value("settings", k, DEFAULTS[k]), false)


static func save() -> void:
	var cf := ConfigFile.new()
	for k in DEFAULTS:
		cf.set_value("settings", k, get_value(k))
	cf.save(PATH)


static func get_value(k: String) -> Variant:
	match k:
		"mouse_sens": return mouse_sens
		"invert_y": return invert_y
		"fov": return fov
		"fullscreen": return fullscreen
		"vsync": return vsync
		"quality": return quality
		"render_scale": return render_scale
		"brightness": return brightness
		"volume": return volume
		"show_fps": return show_fps
		"music_volume": return music_volume
		"sfx_volume": return sfx_volume
	return null


static func set_value(k: String, v: Variant, apply_now := true) -> void:
	match k:
		"mouse_sens": mouse_sens = float(v)
		"invert_y": invert_y = bool(v)
		"fov": fov = float(v)
		"fullscreen": fullscreen = bool(v)
		"vsync": vsync = bool(v)
		"quality": quality = int(v)
		"render_scale": render_scale = float(v)
		"brightness": brightness = float(v)
		"volume": volume = float(v)
		"show_fps": show_fps = bool(v)
		"music_volume": music_volume = float(v)
		"sfx_volume": sfx_volume = float(v)
	if apply_now:
		apply()


static func reset() -> void:
	for k in DEFAULTS:
		set_value(k, DEFAULTS[k], false)
	apply()


## Pushes the settings into the window, renderer, environment and player.
static func apply() -> void:
	var g := Game.instance
	if g == null or not g.is_inside_tree():
		return
	var win := g.get_window()
	var want_fs := Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
	if not DisplayServer.get_name().begins_with("headless") and win.mode != want_fs:
		win.mode = want_fs
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var vp := g.get_viewport()
	vp.scaling_3d_scale = render_scale
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X][quality]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if quality == 0 else Viewport.SCREEN_SPACE_AA_FXAA
	if g.env:
		g.env.tonemap_exposure = 1.1 * brightness
		g.env.ssao_enabled = quality >= 2
		g.env.volumetric_fog_enabled = quality >= 1
		g.env.volumetric_fog_length = [32.0, 40.0, 48.0, 64.0][quality]
		g.env.glow_enabled = quality >= 1
	if g.sun:
		g.sun.shadow_enabled = quality >= 1
		g.sun.directional_shadow_max_distance = [40.0, 50.0, 60.0, 90.0][quality]
	RenderingServer.directional_shadow_atlas_set_size([2048, 2048, 4096, 8192][quality], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		[RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][quality])
	var flora_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mmi in WorldDecor.flora:
		if is_instance_valid(mmi):
			mmi.cast_shadow = flora_shadow
			mmi.visibility_range_end = [60.0, 80.0, 95.0, 140.0][quality]
	if g.player and g.player.camera:
		g.player.camera.fov = fov
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(bus, volume <= 0.001)
	Audio.apply_volumes()
	if g.hud:
		g.hud.show_fps = show_fps
