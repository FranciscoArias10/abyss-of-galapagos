class_name MapView
extends CanvasLayer
## Full-screen map toggled with M: the real Galápagos archipelago (island
## outlines from OpenStreetMap, assets/data/galapagos.json) with the dive site
## in the Bolívar Channel, plus a detailed chart of the dive zone showing the
## seafloor depth, the diver, the beacon, the habitat and the vent field.

static var instance: MapView

const DATA := "res://assets/data/galapagos.json"
# real-world location of the dive zone: Bolívar Channel, Isabela / Fernandina
const SITE := Vector2(-91.40, -0.26)
const LON_RANGE := Vector2(-92.12, -89.12)
const LAT_RANGE := Vector2(-1.48, 1.80)
const LOCAL_HALF := 350.0   # metres shown each side of the diver

var is_open := false
var islands: Array = []
var root: Control
var _arch: Control
var _local: Control
var _depth_tex: Texture2D
var _t := 0.0


func _ready() -> void:
	instance = self
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			islands = d.get("islands", [])
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.theme()
	add_child(root)
	UIStyle.blur_backdrop(root, 2.5, 0.0)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.04, 0.07, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	var title := UIStyle.label("MAPA — ISLAS GALÁPAGOS", 30, Color(0.85, 0.95, 1.0), 4)
	title.position = Vector2(60, 28)
	root.add_child(title)
	var hint := UIStyle.label("M o Esc para cerrar", 15, Color(0.6, 0.75, 0.85))
	hint.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hint.position = Vector2(-240, 40)
	root.add_child(hint)
	var credit := UIStyle.label("Contornos de las islas: © colaboradores de OpenStreetMap (ODbL)", 12, Color(0.55, 0.68, 0.78))
	credit.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	credit.position = Vector2(60, -34)
	root.add_child(credit)

	_arch = _Arch.new()
	_arch.view = self
	root.add_child(_arch)
	_local = _Local.new()
	_local.view = self
	root.add_child(_local)
	root.resized.connect(_layout)
	_layout()
	root.visible = false


func _layout() -> void:
	var s := root.size if root.size.x > 10 else Vector2(get_viewport().get_visible_rect().size)
	var h := s.y - 160.0
	var aw := minf(h * 0.93, s.x * 0.56)
	_arch.position = Vector2(60, 90)
	_arch.size = Vector2(aw, h)
	var lw := minf(s.x - aw - 160.0, h * 0.78)
	_local.position = Vector2(60 + aw + 40, 90)
	_local.size = Vector2(lw, lw + 120.0)


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	if is_open:
		return
	if InventoryUI.instance and InventoryUI.instance.is_open:
		InventoryUI.instance.close()
	is_open = true
	if _depth_tex == null:
		_depth_tex = _render_depth()
	_layout()
	root.visible = true
	Audio.play("ui_click", -8.0, 0.0)


func close() -> void:
	if not is_open:
		return
	is_open = false
	root.visible = false
	Audio.play("ui_hover", -10.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		var g := Game.instance
		if g and g.menu and g.menu.mode != GameMenu.Mode.NONE:
			return
		if g and g.player and g.player.dead:
			return
		toggle()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_open:
		return
	_t += delta
	_arch.queue_redraw()
	_local.queue_redraw()


## Depth / relief chart of the whole archipelago (made by tools/gen_world.py).
func _render_depth() -> Texture2D:
	return load("res://assets/data/world_chart.png") as Texture2D


## World position -> (lon, lat). 1 m in the game = 100 m real.
static func world_to_geo(p: Vector3) -> Vector2:
	var m := Terrain.meta
	return Vector2(float(m["origin_lon"]) + p.x / float(m["mx"]), float(m["origin_lat"]) - p.z / float(m["mz"]))

func geo_to_px(lon: float, lat: float, rect: Rect2) -> Vector2:
	var u := (lon - LON_RANGE.x) / (LON_RANGE.y - LON_RANGE.x)
	var v := (LAT_RANGE.y - lat) / (LAT_RANGE.y - LAT_RANGE.x)
	return rect.position + Vector2(u * rect.size.x, v * rect.size.y)


var local_center := Vector2.ZERO

func world_to_local(p: Vector3, rect: Rect2) -> Vector2:
	var u := (p.x - local_center.x + LOCAL_HALF) / (LOCAL_HALF * 2.0)
	var v := (p.z - local_center.y + LOCAL_HALF) / (LOCAL_HALF * 2.0)
	return rect.position + Vector2(u, v) * rect.size


class _Arch extends Control:
	var view: MapView

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		# keep the geographic aspect (1 degree of lon ~ 1 degree of lat at the equator)
		var geo := Vector2(MapView.LON_RANGE.y - MapView.LON_RANGE.x, MapView.LAT_RANGE.y - MapView.LAT_RANGE.x)
		var sc := minf(size.x / geo.x, size.y / geo.y)
		var r := Rect2((size - geo * sc) * 0.5, geo * sc)
		draw_rect(r, Color(0.03, 0.16, 0.27, 0.92))
		draw_rect(r, Color(0.45, 0.7, 0.85, 0.5), false, 1.5)
		# graticule
		var lon := -92.0
		while lon < MapView.LON_RANGE.y - 0.1:
			var a := view.geo_to_px(lon, MapView.LAT_RANGE.x, r)
			var b := view.geo_to_px(lon, MapView.LAT_RANGE.y, r)
			draw_line(a, b, Color(0.5, 0.75, 0.9, 0.12), 1.0)
			draw_string(font, a + Vector2(4, -6), "%s°O" % str(absf(lon)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.78, 0.9, 0.7))
			lon += 0.5
		var lat := -1.0
		while lat <= 1.5:
			var a := view.geo_to_px(MapView.LON_RANGE.x, lat, r)
			var b := view.geo_to_px(MapView.LON_RANGE.y, lat, r)
			var eq := absf(lat) < 0.01
			draw_line(a, b, Color(0.95, 0.8, 0.45, 0.45) if eq else Color(0.5, 0.75, 0.9, 0.12), 1.5 if eq else 1.0)
			var lbl := "Ecuador 0°" if eq else ("%s°%s" % [str(absf(lat)), "N" if lat > 0 else "S"])
			draw_string(font, a + Vector2(6, -5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.85, 0.6, 0.8) if eq else Color(0.6, 0.78, 0.9, 0.7))
			lat += 0.5
		# islands
		for isl: Dictionary in view.islands:
			for ring: Array in isl.get("polys", []):
				var pts := PackedVector2Array()
				for p: Array in ring:
					pts.append(view.geo_to_px(float(p[0]), float(p[1]), r))
				if pts.size() >= 3:
					if pts[0].distance_to(pts[pts.size() - 1]) < 0.01:
						pts.remove_at(pts.size() - 1)
					# shallow-water halo, land, coastline
					var halo := PackedVector2Array(pts)
					halo.append(pts[0])
					draw_polyline(halo, Color(0.25, 0.6, 0.7, 0.35), 5.0, true)
					if Geometry2D.triangulate_polygon(pts).size() > 0:
						draw_colored_polygon(pts, Color(0.58, 0.53, 0.4))
					draw_polyline(halo, Color(0.93, 0.87, 0.66), 1.2, true)
		# the submarine caves
		for s in Caves.sites():
			var mouth := MapView.world_to_geo((s["xf"] as Transform3D).origin)
			_Local.cave_mark(self, view.geo_to_px(mouth.x, mouth.y, r), 0.62)
		# the garden of the seahorses, with the name of its islet
		var gm := MapView.world_to_geo(Vector3(Camano.MIDDLE.x, 0.0, Camano.MIDDLE.y))
		var gp := view.geo_to_px(gm.x, gm.y, r) + Vector2(0, 7)
		_Local.garden_mark(self, gp, 0.72)
		draw_string_outline(font, gp + Vector2(-21, 20), "Camaño", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.02, 0.08, 0.14, 0.8))
		draw_string(font, gp + Vector2(-21, 20), "Camaño", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.80, 0.95, 0.70))
		for isl: Dictionary in view.islands:
			var poly_count: int = isl.get("polys", []).size()
			var c: Array = isl.get("center", [0, 0])
			var cp := view.geo_to_px(float(c[0]), float(c[1]), r)
			if poly_count == 0:
				draw_circle(cp, 2.0, Color(0.93, 0.87, 0.66))
			if isl.get("kind", "") == "island":
				var name_s: String = isl.get("name", "")
				var fs := 15 if name_s in ["Isabela", "Santa Cruz", "San Cristóbal", "Fernandina", "Santiago"] else 12
				var w := font.get_string_size(name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var off := Vector2(-w * 0.5, 4)
				if name_s == "Isabela":
					off = Vector2(8, 40)
				elif name_s == "Fernandina":
					off = Vector2(-w - 18, 4)
				elif poly_count > 0 and fs == 12:
					off = Vector2(8, -6)
				draw_string_outline(font, cp + off, name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.02, 0.08, 0.14, 0.8))
				draw_string(font, cp + off, name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.97, 0.88))
		# dive site marker
		var g := Game.instance
		var me := MapView.world_to_geo(g.player.global_position) if g and g.player else MapView.SITE
		var sp := view.geo_to_px(me.x, me.y, r)
		# dive start (Canal Bolívar)
		var bp := view.geo_to_px(MapView.world_to_geo(Vector3.ZERO).x, MapView.world_to_geo(Vector3.ZERO).y, r)
		draw_circle(bp, 3.0, Color(1.0, 0.85, 0.3))
		var pulse := fmod(view._t, 1.6) / 1.6
		draw_arc(sp, 6.0 + pulse * 22.0, 0, TAU, 40, Color(1.0, 0.45, 0.3, 0.8 * (1.0 - pulse)), 2.0, true)
		draw_circle(sp, 5.0, Color(1.0, 0.45, 0.3))
		draw_circle(sp, 2.0, Color.WHITE)
		var tag := "TÚ ESTÁS AQUÍ"
		var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var tpos := sp + Vector2(-tw - 12, -16)
		draw_line(sp + Vector2(-4, -4), tpos + Vector2(tw, 4), Color(1.0, 0.6, 0.45, 0.7), 1.0)
		draw_string_outline(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0.02, 0.08, 0.14, 0.85))
		draw_string(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.7, 0.55))
		# scale bar: 50 km real = 500 m in the game
		var km50 := 50.0 / 111.32 * r.size.x / (MapView.LON_RANGE.y - MapView.LON_RANGE.x)
		var sb := r.position + Vector2(20, r.size.y - 24)
		draw_line(sb, sb + Vector2(km50, 0), Color(0.9, 0.95, 1.0), 2.0)
		draw_line(sb + Vector2(0, -5), sb + Vector2(0, 5), Color(0.9, 0.95, 1.0), 2.0)
		draw_line(sb + Vector2(km50, -5), sb + Vector2(km50, 5), Color(0.9, 0.95, 1.0), 2.0)
		draw_string(font, sb + Vector2(0, -9), "50 km  (500 m nadando)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.95, 1.0))
		var key := sb + Vector2(km50 + 46, -3)
		_Local.cave_mark(self, key, 0.8)
		draw_string(font, key + Vector2(13, 5), "Cueva submarina", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.95, 1.0))
		key.x += 132.0
		_Local.garden_mark(self, key, 0.8)
		draw_string(font, key + Vector2(13, 5), "Jardín de algas", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.95, 1.0))
		# north arrow
		var na := r.position + Vector2(r.size.x - 34, 46)
		draw_colored_polygon(PackedVector2Array([na + Vector2(0, -20), na + Vector2(9, 8), na + Vector2(0, 2), na + Vector2(-9, 8)]), Color(0.9, 0.95, 1.0, 0.9))
		draw_string(font, na + Vector2(-5, -24), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.95, 1.0))


class _Local extends Control:
	var view: MapView

	## The sign of a cave: a black mouth under an arch of rock.
	static func cave_mark(on: CanvasItem, p: Vector2, s: float) -> void:
		var pts := PackedVector2Array([p + Vector2(-8, 6) * s])
		for i in 9:
			pts.append(p + Vector2(-cos(i * PI / 8.0) * 8.0, 1.0 - sin(i * PI / 8.0) * 8.5) * s)
		pts.append(p + Vector2(8, 6) * s)
		on.draw_colored_polygon(pts, Color(0.72, 0.86, 0.94))
		var hole := PackedVector2Array([p + Vector2(-4.6, 6) * s])
		for i in 9:
			hole.append(p + Vector2(-cos(i * PI / 8.0) * 4.6, 1.5 - sin(i * PI / 8.0) * 5.0) * s)
		hole.append(p + Vector2(4.6, 6) * s)
		on.draw_colored_polygon(hole, Color(0.01, 0.03, 0.06))

	## The sign of the garden of Camaño: a seahorse on algae green.
	static func garden_mark(on: CanvasItem, p: Vector2, s: float) -> void:
		on.draw_circle(p, 10.5 * s, Color(0.80, 0.95, 0.70), true, -1.0, true)
		on.draw_circle(p, 9.3 * s, Color(0.13, 0.30, 0.15), true, -1.0, true)
		var ink := Color(1.0, 0.82, 0.52)
		var line := func(at: Array, w: float) -> void:
			var pts := PackedVector2Array()
			for q: Vector2 in at:
				pts.append(p + q * s)
			on.draw_polyline(pts, ink, w * s, true)
		line.call([Vector2(-4.6, -3.6), Vector2(-1.6, -5.0)], 1.5)                          # snout
		line.call([Vector2(-1.8, -5.0), Vector2(0.4, -5.4), Vector2(1.4, -3.6)], 2.8)       # head
		line.call([Vector2(1.2, -4.2), Vector2(0.2, -1.6), Vector2(0.4, 1.0), Vector2(1.6, 2.8)], 3.6)
		line.call([Vector2(1.5, 2.4), Vector2(2.4, 4.4), Vector2(1.4, 6.2), Vector2(-0.6, 6.0), Vector2(-0.8, 4.6), Vector2(0.3, 4.3)], 1.5)

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var w := size.x
		var g := Game.instance
		if g == null or g.player == null:
			return
		var pl := g.player.global_position
		view.local_center = Vector2(pl.x, pl.z)
		var biome := Terrain.biome_at(pl)
		draw_string(font, Vector2(0, 18), "ALREDEDOR TUYO", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.85, 0.95, 1.0))
		draw_string(font, Vector2(0, 40), "%s · %d × %d m" % [biome, int(MapView.LOCAL_HALF * 2), int(MapView.LOCAL_HALF * 2)], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.6, 0.75, 0.85))
		var r := Rect2(Vector2(0, 54), Vector2(w, w))
		if view._depth_tex:
			var m := Terrain.meta
			var ww := float(m["w"]) * float(m["cell"])
			var tex_scale := view._depth_tex.get_width() / ww
			var x0 := (pl.x - MapView.LOCAL_HALF - float(m["x0"])) * tex_scale
			var z0 := (pl.z - MapView.LOCAL_HALF - float(m["z0"])) * tex_scale
			draw_rect(r, Color(0.02, 0.07, 0.17))
			draw_texture_rect_region(view._depth_tex, r, Rect2(x0, z0, MapView.LOCAL_HALF * 2.0 * tex_scale, MapView.LOCAL_HALF * 2.0 * tex_scale))
		draw_rect(r, Color(0.45, 0.7, 0.85, 0.6), false, 1.5)
		var small := 12
		var inside := func(q: Vector2) -> bool: return r.grow(-6).has_point(q)
		# island names
		for isl: Dictionary in Terrain.meta.get("islands", []):
			var c: Array = isl["center"]
			var q := view.world_to_local(Vector3(c[0], 0, c[1]), r)
			if inside.call(q):
				var nm: String = isl["name"]
				var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				draw_string_outline(font, q - Vector2(tw * 0.5, 0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0.05, 0.08, 0.1, 0.8))
				draw_string(font, q - Vector2(tw * 0.5, 0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.97, 0.88))
		# vents and trench
		var vp := view.world_to_local(Vector3(Terrain.VENT_CENTER.x, 0, Terrain.VENT_CENTER.y), r)
		if inside.call(vp):
			draw_circle(vp, 9.0, Color(1.0, 0.4, 0.15, 0.35))
			draw_circle(vp, 4.0, Color(1.0, 0.5, 0.2))
			draw_string(font, vp + Vector2(10, 4), "Fumarolas", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1.0, 0.75, 0.55))
		var tp := view.world_to_local(Vector3(Terrain.TRENCH.x, 0, Terrain.TRENCH.y), r)
		if inside.call(tp):
			draw_string(font, tp + Vector2(-30, 0), "Fosa", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(0.7, 0.85, 1.0))
		var bp := view.world_to_local(Vector3.ZERO, r)
		# the ways into the submarine caves
		for s in Caves.sites():
			for o: Array in Caves.info(s["id"])["openings"]:
				var q := view.world_to_local((s["xf"] as Transform3D) * Vector3(o[0], 0.0, o[1]), r)
				if inside.call(q):
					cave_mark(self, q, 1.0)
					var nm: String = s["name"]
					# its name on the side where there is room, clear of the beacon
					var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
					var at := q + Vector2(11, 5)
					if at.x + tw > r.end.x - 6 or (bp.x > q.x and bp.x < at.x + tw + 12.0 and absf(bp.y - q.y) < 18.0):
						at.x = q.x - 11 - tw
					draw_string_outline(font, at, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, small, 4, Color(0.02, 0.08, 0.14, 0.8))
					draw_string(font, at, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(0.75, 0.9, 1.0))
					break
		var gp := view.world_to_local(Vector3(Camano.MIDDLE.x, 0, Camano.MIDDLE.y), r)
		if inside.call(gp):
			garden_mark(self, gp, 1.0)
			draw_string_outline(font, gp + Vector2(14, 5), "Jardín de algas", HORIZONTAL_ALIGNMENT_LEFT, -1, small, 4, Color(0.02, 0.08, 0.14, 0.8))
			draw_string(font, gp + Vector2(14, 5), "Jardín de algas", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(0.80, 0.95, 0.70))
		# beacon (dive start)
		if inside.call(bp):
			draw_circle(bp, 5.0, Color(1.0, 0.85, 0.3))
			draw_string(font, bp + Vector2(8, -6), "Baliza", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1.0, 0.9, 0.6))
		# habitat
		if g.base and g.base.modules.size() > 0:
			var sum := Vector3.ZERO
			for mo in g.base.modules.values():
				sum += (mo as Node3D).global_position
			var hp := view.world_to_local(sum / g.base.modules.size(), r)
			if inside.call(hp):
				draw_rect(Rect2(hp - Vector2(5, 5), Vector2(10, 10)), Color(0.4, 1.0, 0.7))
				draw_string(font, hp + Vector2(9, 14), "Hábitat", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(0.6, 1.0, 0.8))
		# diver arrow (always at the centre)
		var pp := r.get_center()
		var fwd := -g.player.global_transform.basis.z
		var dir := Vector2(fwd.x, fwd.z).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.UP
		var side := Vector2(-dir.y, dir.x)
		draw_circle(pp, 12.0 + 4.0 * sin(view._t * 4.0), Color(1, 1, 1, 0.12))
		draw_colored_polygon(PackedVector2Array([pp + dir * 12.0, pp - dir * 7.0 + side * 7.0, pp - dir * 3.0, pp - dir * 7.0 - side * 7.0]), Color(1, 1, 1))
		var info := "Tú · %d m de profundidad · baliza a %d m" % [int(maxf(0.0, -pl.y)), int(Vector2(pl.x, pl.z).length())]
		draw_string(font, Vector2(0, r.end.y + 26), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.9, 0.97, 1.0))
		# depth legend
		var ly := r.end.y + 46
		for i in 5:
			var u := i / 4.0
			var col := Color(0.36, 0.78, 0.82).lerp(Color(0.07, 0.33, 0.55), sqrt(u)).lerp(Color(0.02, 0.06, 0.16), u * u)
			draw_rect(Rect2(Vector2(i * 70.0, ly), Vector2(70, 10)), col)
			draw_string(font, Vector2(i * 70.0, ly + 26), "%d m" % int(u * 190), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.65, 0.8, 0.9))