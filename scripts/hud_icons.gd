class_name HudIcons
extends RefCounted
## Vector icons for the HUD, drawn as SVG and rasterised once at the size
## needed (crisp at any resolution). Each icon has a soft dark outline so it
## reads over bright sand and dark water alike.

const SVG := {
	"health": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M12 21.3l-1.5-1.3C5.3 15.4 2 12.4 2 8.6 2 5.5 4.4 3 7.5 3c1.7 0 3.4.8 4.5 2.1C13.1 3.8 14.8 3 16.5 3 19.6 3 22 5.5 22 8.6c0 3.8-3.3 6.8-8.5 11.4L12 21.3z' fill='#e8463c' stroke='#2a0505' stroke-width='1.2'/>
<path d='M6.2 6.2c-1.2.6-1.9 1.8-1.9 3' fill='none' stroke='#ffb0a8' stroke-width='1.4' stroke-linecap='round'/>
<path d='M7 12h3l1.3-2.6 2 5 1.4-2.4H17' fill='none' stroke='#fff' stroke-width='1.5' stroke-linecap='round' stroke-linejoin='round'/></svg>""",
	"oxygen": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<rect x='7' y='5' width='10' height='17' rx='5' fill='#2fa8e8' stroke='#03202e' stroke-width='1.2'/>
<rect x='10' y='2' width='4' height='3.4' rx='1' fill='#cfe9f5' stroke='#03202e' stroke-width='1'/>
<rect x='8.8' y='8' width='1.8' height='10' rx='.9' fill='#9fe0ff' opacity='.8'/>
<circle cx='13.2' cy='15.5' r='2.3' fill='none' stroke='#fff' stroke-width='1.3'/><circle cx='14' cy='10.6' r='1.3' fill='none' stroke='#fff' stroke-width='1.1'/></svg>""",
	"stamina": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M13.5 2L4.5 13.5h6L9 22l10.5-12.5h-6.2L13.5 2z' fill='#f2c53d' stroke='#2e2200' stroke-width='1.2' stroke-linejoin='round'/>
<path d='M12 5.5l-4.6 6' stroke='#fff3b8' stroke-width='1.3' stroke-linecap='round'/></svg>""",
	"depth": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<circle cx='12' cy='12' r='10' fill='#0b2f3d' stroke='#9fe6ff' stroke-width='1.6'/>
<path d='M12 5v10' stroke='#9fe6ff' stroke-width='2.2' stroke-linecap='round'/>
<path d='M7.8 11.5L12 16.5l4.2-5' fill='none' stroke='#9fe6ff' stroke-width='2.2' stroke-linecap='round' stroke-linejoin='round'/>
<path d='M6 19h12' stroke='#4fb8d8' stroke-width='1.2' stroke-linecap='round'/></svg>""",
	"biome": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M12 22s7-7.2 7-12.4C19 5.4 15.9 2.5 12 2.5S5 5.4 5 9.6C5 14.8 12 22 12 22z' fill='#5fcfb5' stroke='#062820' stroke-width='1.2'/>
<circle cx='12' cy='9.5' r='2.8' fill='#062820'/></svg>""",
	"flashlight": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M3 9.5h8l3-3h4v11h-4l-3-3H3z' fill='#d8dde0' stroke='#1a1e20' stroke-width='1.2' stroke-linejoin='round'/>
<path d='M19.5 7.5l3-2M20 12h3M19.5 16.5l3 2' stroke='#fff2a0' stroke-width='1.6' stroke-linecap='round'/></svg>""",
	"mask": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M4 9.5C4 7 6.2 5.5 12 5.5s8 1.5 8 4v4.2c0 2.1-1.7 3.6-4.1 3.6-1.4 0-2.5-.7-3.1-1.9-.4-.7-1.2-.7-1.6 0-.6 1.2-1.7 1.9-3.1 1.9-2.4 0-4.1-1.5-4.1-3.6V9.5z' fill='#28353c' stroke='#091318' stroke-width='1.2'/>
<path d='M6 9.8c0-1.4 1.6-2.3 6-2.3s6 .9 6 2.3v3.2c0 1.2-1.1 2.1-2.5 2.1-1 0-1.7-.5-2.2-1.5-.6-1-2-.9-2.6 0-.5 1-1.2 1.5-2.2 1.5-1.4 0-2.5-.9-2.5-2.1V9.8z' fill='#64dcff' stroke='#0d2b36' stroke-width='1'/>
<path d='M7.8 9.2c1.6-.6 3.5-.8 5.2-.7' fill='none' stroke='#dcf9ff' stroke-width='1.3' stroke-linecap='round'/>
<path d='M12 16.5v3.5m-2.5-1.5h5' stroke='#9fe6ff' stroke-width='1.4' stroke-linecap='round'/></svg>""",
	"titanium": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M3 16l4-8h10l4 8z' fill='#b9c4cc' stroke='#1c2328' stroke-width='1.2' stroke-linejoin='round'/>
<path d='M3 16h18v3H3z' fill='#7f8c95' stroke='#1c2328' stroke-width='1.2'/>
<path d='M8 10h7' stroke='#eef4f8' stroke-width='1.4' stroke-linecap='round'/></svg>""",
	"copper": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M5 15l2-7 6-3 6 4 1 7-6 4-7-1z' fill='#d1773a' stroke='#2e1406' stroke-width='1.2' stroke-linejoin='round'/>
<path d='M7 8l6-3 6 4-6 3z' fill='#f0a565'/><path d='M13 12v8' stroke='#8f4a1c' stroke-width='1'/>
<circle cx='9.5' cy='14' r='1' fill='#ffd2a6'/></svg>""",
	"quartz": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M9 21V8l3-6 3 6v13z' fill='#bdf3ff' stroke='#0a2a33' stroke-width='1.2' stroke-linejoin='round'/>
<path d='M4 21v-8l2.5-4 2.5 4v8zM15 21v-9l2.5-4 2.5 4v9z' fill='#8fdff5' stroke='#0a2a33' stroke-width='1.2' stroke-linejoin='round'/>
<path d='M12 3v18' stroke='#ffffff' stroke-width='1' opacity='.8'/></svg>""",
	"habitat": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M3 18a9 9 0 0118 0z' fill='#c9d3d6' stroke='#182024' stroke-width='1.2'/>
<circle cx='12' cy='13' r='2.6' fill='#6fe0ff' stroke='#182024' stroke-width='1'/>
<path d='M2 18h20v2.5H2z' fill='#7d898e' stroke='#182024' stroke-width='1.2'/></svg>""",
	"warning": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M12 2.5L22 20.5H2z' fill='#ff5a3c' stroke='#2b0702' stroke-width='1.3' stroke-linejoin='round'/>
<path d='M12 8.5v6' stroke='#fff' stroke-width='2.2' stroke-linecap='round'/><circle cx='12' cy='17.5' r='1.3' fill='#fff'/></svg>""",
	"hunger": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M5 12c0-4.2 3.2-7 7.5-7 3.8 0 6.5 2.4 6.5 5.5 0 2.8-2.2 5.2-5.5 5.8L12 20.5l-2.2-3.5C6.8 16.4 5 14.5 5 12z' fill='#f28b3c' stroke='#2b1203' stroke-width='1.2'/>
<path d='M9.5 9.2c1.2-.8 2.8-.9 4.2-.3' fill='none' stroke='#ffe0b8' stroke-width='1.4' stroke-linecap='round'/></svg>""",
	"suit": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M12 2.5L4.5 6v6.2c0 4.6 3.2 8.2 7.5 9.8 4.3-1.6 7.5-5.2 7.5-9.8V6L12 2.5z' fill='#45b8c8' stroke='#062229' stroke-width='1.2' stroke-linejoin='round'/>
<path d='M9 12.2l2.1 2.2 4.2-4.6' fill='none' stroke='#e6fcff' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'/></svg>""",
	"sea_lettuce": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M12 21c-1-4-5-6-5-11 0-3 2-6 5-7 3 1 5 4 5 7 0 5-4 7-5 11z' fill='#47b854' stroke='#0d2e11' stroke-width='1.2'/>
<path d='M12 20c-3-2-7-2-8-6 2-1 5 0 7 2M12 20c3-2 7-2 8-6-2-1-5 0-7 2' fill='#66d96f' stroke='#0d2e11' stroke-width='1'/>
<path d='M12 6v14' stroke='#b4f7b8' stroke-width='1.1' stroke-linecap='round'/></svg>""",
	"edible_clam": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M3 14c0-5 4-9 9-9s9 4 9 9c0 2.5-2.5 5-9 5s-9-2.5-9-5z' fill='#d6cbb8' stroke='#2b241c' stroke-width='1.2'/>
<path d='M6 14c1.5-2 3.5-3 6-3s4.5 1 6 3' fill='#f5a373' stroke='#5e2a12' stroke-width='1.1'/>
<path d='M12 5v6M8 6.5l2 5M16 6.5l-2 5' stroke='#857867' stroke-width='1'/></svg>""",
	"species": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M3 12c2.5-4 7-6 11-5 2 .5 3.6 1.8 4.8 3.2L22 8v8l-3.2-2.2C17.6 15.2 16 16.5 14 17c-4 1-8.5-1-11-5z' fill='#52c8e8' stroke='#072530' stroke-width='1.2' stroke-linejoin='round'/>
<circle cx='7.5' cy='11' r='1.3' fill='#072530'/></svg>""",
	"wrench": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<path d='M14.7 6.3a4.5 4.5 0 00-5.8 5.8L4 17a1.8 1.8 0 002.6 2.6l4.9-4.9a4.5 4.5 0 005.8-5.8l-2.4 2.4-2.6-2.6 2.4-2.4z' fill='#d0dde3' stroke='#162126' stroke-width='1.2' stroke-linejoin='round'/></svg>""",
	"holo": """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>
<circle cx='12' cy='12' r='8.5' fill='none' stroke='#66f0ff' stroke-width='1.6'/>
<circle cx='12' cy='12' r='4.2' fill='#66f0ff' opacity='.45'/>
<path d='M12 2v3M12 19v3M2 12h3M19 12h3' stroke='#aef7ff' stroke-width='1.8' stroke-linecap='round'/></svg>""",
}

static var _cache := {}


static func tex(id: String, px := 28) -> Texture2D:
	var key := "%s@%d" % [id, px]
	if _cache.has(key):
		return _cache[key]
	var img := Image.new()
	img.load_svg_from_string(String(SVG[id]), px / 24.0)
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
