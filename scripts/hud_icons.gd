class_name HudIcons
extends RefCounted
## Original sci-fi icon set for the HUD, the wrist computer and the inventory.
## Every icon is composed here as SVG from layers on a 24 x 24 grid (line
## strokes, translucent fills) and rasterised once at the size needed, so it
## stays crisp at any resolution. All icons share one dark halo behind their
## strokes so they read over bright sand and dark water alike.

## Icon layers, drawn in order: [kind, colour, path, stroke width, opacity].
## kind "s" strokes the path, "f" fills it.
const GLYPHS := {
	# --- vitals (colours match their HUD rings)
	"health": [
		["f", "#ff6b5e", "M12 2.6L20.1 7.3V16.7L12 21.4L3.9 16.7V7.3Z", 0.0, 0.16],
		["s", "#ff6b5e", "M12 2.6L20.1 7.3V16.7L12 21.4L3.9 16.7V7.3Z", 1.7, 1.0],
		["s", "#ffe4df", "M6.2 12.4H8.8L10.3 9L12.9 15.4L14.7 11L15.8 12.4H17.8", 1.9, 1.0],
	],
	"oxygen": [
		["f", "#5fd8ff", "M8.2 10.2A3.8 3.8 0 0 1 15.8 10.2V18.4A2.6 2.6 0 0 1 13.2 21H10.8A2.6 2.6 0 0 1 8.2 18.4Z", 0.0, 0.16],
		["s", "#5fd8ff", "M8.2 10.2A3.8 3.8 0 0 1 15.8 10.2V18.4A2.6 2.6 0 0 1 13.2 21H10.8A2.6 2.6 0 0 1 8.2 18.4Z", 1.7, 1.0],
		["s", "#5fd8ff", "M10.4 6.4H13.6M12 6.4V3.6M10.6 3.6H13.4", 1.7, 1.0],
		["s", "#e6fbff", "M10.2 14.6a1.6 1.6 0 1 0 3.2 0a1.6 1.6 0 1 0 -3.2 0M12.2 18.1a0.9 0.9 0 1 0 1.8 0a0.9 0.9 0 1 0 -1.8 0", 1.3, 1.0],
	],
	"stamina": [
		["f", "#ffd24a", "M13.6 2.6L5.4 13.4H11.1L9.9 21.4L18.6 10.4H12.8Z", 0.0, 0.3],
		["s", "#ffd24a", "M13.6 2.6L5.4 13.4H11.1L9.9 21.4L18.6 10.4H12.8Z", 1.7, 1.0],
		["s", "#fff6cf", "M12.2 5.9L8.7 10.6", 1.2, 0.9],
	],
	"hunger": [
		["s", "#ffa04a", "M6.6 3.2V8.2M8.8 3.2V8.2M11 3.2V8.2M6.6 8.2A2.2 2.2 0 0 0 11 8.2M8.8 10.4V21", 1.8, 1.0],
		["f", "#ffa04a", "M17.4 3.2C15.6 4.8 14.9 7.4 14.9 10.2C14.9 11.6 15.8 12.6 17.4 12.6Z", 0.0, 0.25],
		["s", "#ffa04a", "M17.4 3.2C15.6 4.8 14.9 7.4 14.9 10.2C14.9 11.6 15.8 12.6 17.4 12.6V21", 1.8, 1.0],
	],
	"suit": [
		["f", "#4fe0c8", "M12 2.8L19.2 5.7V11.2C19.2 15.8 16.2 19.5 12 21.1C7.8 19.5 4.8 15.8 4.8 11.2V5.7Z", 0.0, 0.16],
		["s", "#4fe0c8", "M12 2.8L19.2 5.7V11.2C19.2 15.8 16.2 19.5 12 21.1C7.8 19.5 4.8 15.8 4.8 11.2V5.7Z", 1.7, 1.0],
		["s", "#dafff8", "M8.6 9.2L12 12.2L15.4 9.2M8.6 13.2L12 16.2L15.4 13.2", 1.8, 1.0],
	],
	# --- navigation and status
	"depth": [
		["s", "#7ef0ff", "M3.2 12a8.8 8.8 0 1 0 17.6 0a8.8 8.8 0 1 0 -17.6 0", 1.6, 1.0],
		["s", "#e6fbff", "M12 6.8V16.4M8.6 13L12 16.4L15.4 13", 2.0, 1.0],
		["s", "#7ef0ff", "M3.2 12H5.2M18.8 12H20.8", 1.6, 1.0],
	],
	"biome": [
		["f", "#6ff0c8", "M12 21.4C12 21.4 18.6 15.1 18.6 9.9A6.6 6.6 0 0 0 5.4 9.9C5.4 15.1 12 21.4 12 21.4Z", 0.0, 0.16],
		["s", "#6ff0c8", "M12 21.4C12 21.4 18.6 15.1 18.6 9.9A6.6 6.6 0 0 0 5.4 9.9C5.4 15.1 12 21.4 12 21.4Z", 1.7, 1.0],
		["s", "#e0fff5", "M12 6.9L14.4 8.3V11.1L12 12.5L9.6 11.1V8.3Z", 1.5, 1.0],
	],
	"flashlight": [
		["f", "#cfe6ee", "M3.2 9.8H10.2L12.8 7.4H15.4V16.6H12.8L10.2 14.2H3.2Z", 0.0, 0.14],
		["s", "#cfe6ee", "M3.2 9.8H10.2L12.8 7.4H15.4V16.6H12.8L10.2 14.2H3.2Z", 1.6, 1.0],
		["s", "#fff0a0", "M17.6 8.2L21.2 6.4M18 12H21.6M17.6 15.8L21.2 17.6", 1.8, 1.0],
	],
	"mask": [
		["f", "#7ef0ff", "M3.8 9.4C3.8 7.2 6.2 5.8 12 5.8S20.2 7.2 20.2 9.4V12.8C20.2 14.8 18.6 16.2 16.4 16.2C15 16.2 13.9 15.5 13.2 14.3C12.7 13.4 11.3 13.4 10.8 14.3C10.1 15.5 9 16.2 7.6 16.2C5.4 16.2 3.8 14.8 3.8 12.8Z", 0.0, 0.2],
		["s", "#7ef0ff", "M3.8 9.4C3.8 7.2 6.2 5.8 12 5.8S20.2 7.2 20.2 9.4V12.8C20.2 14.8 18.6 16.2 16.4 16.2C15 16.2 13.9 15.5 13.2 14.3C12.7 13.4 11.3 13.4 10.8 14.3C10.1 15.5 9 16.2 7.6 16.2C5.4 16.2 3.8 14.8 3.8 12.8Z", 1.7, 1.0],
		["s", "#7ef0ff", "M3.8 10.4H2.2M20.2 10.4H21.8", 1.6, 1.0],
		["s", "#ffffff", "M6.8 8.8C8.2 8.3 9.8 8.1 11.2 8.1", 1.3, 0.85],
	],
	"warning": [
		["f", "#ff6a4a", "M12 3.2L21.4 19.8H2.6Z", 0.0, 0.22],
		["s", "#ff6a4a", "M12 3.2L21.4 19.8H2.6Z", 1.8, 1.0],
		["s", "#ffffff", "M12 9.2V14.2", 2.2, 1.0],
		["s", "#ffffff", "M12 17.2V17.3", 2.6, 1.0],
	],
	"holo": [
		["s", "#66f0ff", "M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0", 1.6, 1.0],
		["f", "#66f0ff", "M8.2 12a3.8 3.8 0 1 0 7.6 0a3.8 3.8 0 1 0 -7.6 0", 0.0, 0.4],
		["s", "#66f0ff", "M8.2 12a3.8 3.8 0 1 0 7.6 0a3.8 3.8 0 1 0 -7.6 0", 1.2, 1.0],
		["s", "#aef7ff", "M12 1.8V4.6M12 19.4V22.2M1.8 12H4.6M19.4 12H22.2", 1.8, 1.0],
	],
	"fly": [
		["s", "#8fffd8", "M2.8 14.2L12 7.8L21.2 14.2M6.4 18.2L12 14.2L17.6 18.2", 2.0, 1.0],
	],
	# --- inventory categories and actions
	"gear": [
		["f", "#7ef0ff", "M3.6 8.4H20.4V19.6H3.6Z", 0.0, 0.15],
		["s", "#7ef0ff", "M3.6 8.4H20.4V19.6H3.6Z", 1.6, 1.0],
		["s", "#7ef0ff", "M9 8.4V5.8H15V8.4", 1.6, 1.0],
		["s", "#e6fbff", "M3.6 12.6H10.8M13.2 12.6H20.4M10.8 11.4V13.8H13.2V11.4Z", 1.4, 1.0],
	],
	"habitat": [
		["f", "#7ef0ff", "M7.4 7.6H16.6A4.4 4.4 0 0 1 16.6 16.4H7.4A4.4 4.4 0 0 1 7.4 7.6Z", 0.0, 0.15],
		["s", "#7ef0ff", "M7.4 7.6H16.6A4.4 4.4 0 0 1 16.6 16.4H7.4A4.4 4.4 0 0 1 7.4 7.6Z", 1.6, 1.0],
		["s", "#e6fbff", "M7.6 12a1.5 1.5 0 1 0 3 0a1.5 1.5 0 1 0 -3 0M13.4 12a1.5 1.5 0 1 0 3 0a1.5 1.5 0 1 0 -3 0", 1.3, 1.0],
		["s", "#7ef0ff", "M12 7.6V4.6M10.4 4.6H13.6M7.6 16.4L6 20.4M16.4 16.4L18 20.4M3 20.4H21", 1.6, 1.0],
	],
	"species": [
		["f", "#7ef0ff", "M2.6 12C5.2 8 9.8 6 13.8 7C15.8 7.5 17.4 8.8 18.6 10.2L21.6 8V16L18.6 13.8C17.4 15.2 15.8 16.5 13.8 17C9.8 18 5.2 16 2.6 12Z", 0.0, 0.16],
		["s", "#7ef0ff", "M2.6 12C5.2 8 9.8 6 13.8 7C15.8 7.5 17.4 8.8 18.6 10.2L21.6 8V16L18.6 13.8C17.4 15.2 15.8 16.5 13.8 17C9.8 18 5.2 16 2.6 12Z", 1.6, 1.0],
		["f", "#e6fbff", "M6.6 11.2a0.9 0.9 0 1 0 1.8 0a0.9 0.9 0 1 0 -1.8 0", 0.0, 1.0],
		["s", "#e6fbff", "M10.2 9.4C11 11.1 11 12.9 10.2 14.6", 1.3, 1.0],
	],
	"wrench": [
		["f", "#cfe6ee", "M14.7 6.3A4.5 4.5 0 0 0 8.9 12.1L4 17A1.8 1.8 0 0 0 6.6 19.6L11.5 14.7A4.5 4.5 0 0 0 17.3 8.9L14.9 11.3L12.3 8.7Z", 0.0, 0.15],
		["s", "#cfe6ee", "M14.7 6.3A4.5 4.5 0 0 0 8.9 12.1L4 17A1.8 1.8 0 0 0 6.6 19.6L11.5 14.7A4.5 4.5 0 0 0 17.3 8.9L14.9 11.3L12.3 8.7Z", 1.6, 1.0],
	],
	"close": [
		["s", "#d6f6ff", "M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5", 2.2, 1.0],
	],
	"check": [
		["s", "#6dff9c", "M5 12.6L9.6 17.2L19 7.6", 2.4, 1.0],
	],
	# --- resources and food
	"titanium": [
		["f", "#b9c8d2", "M3.4 15.2L7 8.6H17L20.6 15.2L17 19.4H7Z", 0.0, 0.3],
		["s", "#e2ebf0", "M3.4 15.2L7 8.6H17L20.6 15.2L17 19.4H7Z", 1.5, 1.0],
		["s", "#e2ebf0", "M7 8.6L9.6 15.2H14.4L17 8.6M9.6 15.2L7 19.4M14.4 15.2L17 19.4", 1.1, 0.8],
	],
	"copper": [
		["f", "#e08848", "M4.8 14.6L6.7 8.2L12.2 5.1L17.9 8.5L19.2 15.1L13.7 19.1L7.2 18.2Z", 0.0, 0.4],
		["s", "#ffb27a", "M4.8 14.6L6.7 8.2L12.2 5.1L17.9 8.5L19.2 15.1L13.7 19.1L7.2 18.2Z", 1.5, 1.0],
		["s", "#ffd0a8", "M6.7 8.2L12.4 11.5L17.9 8.5M12.4 11.5L13.7 19.1M12.4 11.5L4.8 14.6", 1.0, 0.8],
	],
	"quartz": [
		["f", "#bff4ff", "M4.6 21V13.2L7.1 9.8L9 12.4V21Z", 0.0, 0.28],
		["s", "#e2fbff", "M4.6 21V13.2L7.1 9.8L9 12.4V21Z", 1.4, 1.0],
		["f", "#bff4ff", "M15 21V11.6L17.6 8.4L20 11.6V21Z", 0.0, 0.28],
		["s", "#e2fbff", "M15 21V11.6L17.6 8.4L20 11.6V21Z", 1.4, 1.0],
		["f", "#bff4ff", "M12 2.6L15 7.2V21H9V7.2Z", 0.0, 0.32],
		["s", "#e2fbff", "M12 2.6L15 7.2V21H9V7.2Z", 1.4, 1.0],
		["s", "#ffffff", "M12 3.4V20.6", 1.0, 0.5],
	],
	"sea_lettuce": [
		["f", "#4fd068", "M12 21.2C11.4 16.8 6.5 14.6 6.5 9.6C6.5 6.4 8.9 3.8 12 2.8C15.1 3.8 17.5 6.4 17.5 9.6C17.5 14.6 12.6 16.8 12 21.2Z", 0.0, 0.3],
		["s", "#8cf59a", "M12 21.2C11.4 16.8 6.5 14.6 6.5 9.6C6.5 6.4 8.9 3.8 12 2.8C15.1 3.8 17.5 6.4 17.5 9.6C17.5 14.6 12.6 16.8 12 21.2Z", 1.6, 1.0],
		["s", "#d4ffd8", "M12 5.4V21M12 10.2L9.2 8.2M12 13.2L14.8 11.2M12 16.2L9 14.2", 1.1, 0.9],
	],
	"edible_clam": [
		["f", "#f2d4b0", "M3.4 14.2A8.6 8.6 0 0 1 20.6 14.2C20.6 16.8 17 18.8 12 18.8S3.4 16.8 3.4 14.2Z", 0.0, 0.3],
		["s", "#f7dcbc", "M3.4 14.2A8.6 8.6 0 0 1 20.6 14.2C20.6 16.8 17 18.8 12 18.8S3.4 16.8 3.4 14.2Z", 1.6, 1.0],
		["s", "#f7dcbc", "M12 5.8V18.6M8.4 6.8L9.8 18.4M15.6 6.8L14.2 18.4M5.4 9.6L7.8 18M18.6 9.6L16.2 18", 1.0, 0.7],
		["s", "#f7dcbc", "M9.6 20.6H14.4", 1.6, 1.0],
	],
}

const HALO := "#021219"

static var _cache := {}


static func has(id: String) -> bool:
	return GLYPHS.has(id)


## The SVG document of one icon: the shared halo first, then its layers.
static func svg(id: String) -> String:
	var halo := ""
	var body := ""
	for l: Array in GLYPHS[id]:
		var w: float = l[3]
		if l[0] == "s":
			halo += "<path d='%s' stroke-width='%.2f'/>" % [l[2], w + 2.4]
			body += "<path d='%s' fill='none' stroke='%s' stroke-width='%.2f' stroke-opacity='%.2f'/>" % [l[2], l[1], w, l[4]]
		else:
			halo += "<path d='%s' fill='%s' fill-opacity='0.35' stroke-width='2.4'/>" % [l[2], HALO]
			body += "<path d='%s' fill='%s' fill-opacity='%.2f'/>" % [l[2], l[1], l[4]]
	return ("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>"
		+ "<g fill='none' stroke='%s' stroke-opacity='0.6' stroke-linecap='round' stroke-linejoin='round'>%s</g>" % [HALO, halo]
		+ "<g stroke-linecap='round' stroke-linejoin='round'>%s</g></svg>" % body)


static func tex(id: String, px := 28) -> Texture2D:
	var key := "%s@%d" % [id, px]
	if _cache.has(key):
		return _cache[key]
	if not GLYPHS.has(id):
		push_warning("HudIcons: no icon '%s'" % id)
		return null
	var img := Image.new()
	img.load_svg_from_string(svg(id), px / 24.0)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func rect(id: String, px := 28) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex(id, px)
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
