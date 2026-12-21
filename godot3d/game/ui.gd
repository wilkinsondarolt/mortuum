# The look shared by every flat screen (hud.gd and stage.gd): dark cut-cornered plates edged in
# tarnished bronze, lapidary capitals over a book face, and icons drawn from shapes. Everything
# draws on the CanvasItem passed as `on`, in whatever transform it has set. The colours follow the
# look chosen (look()): the 1995 one's crypt purples and bronze, or the king's slate, gold and
# soul-light.
class_name UI
extends RefCounted

static var INK: Color          # plate fill
static var PLATE: Color        # its lighter top
static var BRONZE: Color       # edges
static var BRONZE_DIM: Color
static var BONE: Color         # main text
static var ASH: Color          # quiet text
static var BLOOD: Color
static var BLOOD_HOT: Color
static var EMBER: Color        # highlights
static var SOUL: Color
static var STEEL: Color
static var ACCENT: Color       # a lit button's glow and the mark under the open page's
static var SHADE: Color        # behind text and over the scene: the darkest dark, its alpha unused
static var KEY: Color          # a keycap's face and edge
static var KEY_EDGE: Color
static var BUTTON: Array       # a button's top and bottom; lit, the same
static var BUTTON_LIT: Array
static var KING := false

const LOOKS := {
	classic = {
		INK = "#0d0812", PLATE = "#231828", BRONZE = "#a3855a", BRONZE_DIM = "#54432f", BONE = "#ece2cc",
		ASH = "#a497ad", BLOOD = "#a8121f", BLOOD_HOT = "#ff3b46", EMBER = "#f2b74a", SOUL = "#6fb4ff",
		STEEL = "#b9c6dc", ACCENT = "#ff3b46", SHADE = "#050009", KEY = "#2c2233", KEY_EDGE = "#8d8296",
		BUTTON = ["#2e2336", "#140d1a"], BUTTON_LIT = ["#4a1c28", "#1c0c14"],
	},
	# the king's: cold slate plates, gold edges, snow-white text and soul-light for what is lit
	king = {
		INK = "#0c0e13", PLATE = "#232934", BRONZE = "#c9a04a", BRONZE_DIM = "#5e4a26", BONE = "#eef2f8",
		ASH = "#94a0b2", BLOOD = "#a8121f", BLOOD_HOT = "#ff3b46", EMBER = "#ffd36a", SOUL = "#9cc8f0",
		STEEL = "#c4d0e2", ACCENT = "#9cc8f0", SHADE = "#020408", KEY = "#252b36", KEY_EDGE = "#8a96a8",
		BUTTON = ["#262c38", "#10131a"], BUTTON_LIT = ["#1c3048", "#0b131e"],
	},
}


# Takes up the colours of a look; the screens redraw every frame and pick them up from there.
static func look(king: bool) -> void:
	KING = king
	var p: Dictionary = LOOKS.king if king else LOOKS.classic
	INK = Color(p.INK); PLATE = Color(p.PLATE); BRONZE = Color(p.BRONZE); BRONZE_DIM = Color(p.BRONZE_DIM)
	BONE = Color(p.BONE); ASH = Color(p.ASH); BLOOD = Color(p.BLOOD); BLOOD_HOT = Color(p.BLOOD_HOT)
	EMBER = Color(p.EMBER); SOUL = Color(p.SOUL); STEEL = Color(p.STEEL); ACCENT = Color(p.ACCENT)
	SHADE = Color(p.SHADE); KEY = Color(p.KEY); KEY_EDGE = Color(p.KEY_EDGE)
	BUTTON = [Color(p.BUTTON[0]), Color(p.BUTTON[1])]
	BUTTON_LIT = [Color(p.BUTTON_LIT[0]), Color(p.BUTTON_LIT[1])]
	_boxes.clear()


static func _static_init() -> void:
	look(false)


# A colour of the original's in the king's look, as the 2D remake has them: reds stay, warm ones go
# gold, cold ones soul-light, greys take a little of it. The 1995 look leaves them be.
static func tint(c: Color) -> Color:
	if not KING: return c
	var out: Color
	if c.s < 0.25: out = c.lerp(Color("#e4f4ff"), 0.25)
	elif c.h < 0.05 or c.h >= 0.93: out = Color("#d0404e")
	elif c.h < 0.19: out = Color("#ffe8a0") if c.v > 0.9 and c.s < 0.6 else Color("#e0b040")
	elif c.h < 0.45: out = Color("#e4f4ff")
	elif c.h < 0.72: out = SOUL
	else: out = Color("#c8a0f0")
	out.a = c.a
	return out


# The darkest dark of the look, at `alpha`.
static func shade(alpha: float) -> Color:
	return Color(SHADE, alpha)

static var _fonts := {}
static var _textures := {}
static var _boxes := {}


# "display": spaced capitals for titles and labels; "body", "bold", "italic": the reading face;
# "logo": the same, heavier still, for the title.
static func font(kind := "body") -> Font:
	if not _fonts.has(kind):
		var f := SystemFont.new()
		if kind == "display":
			f.font_names = PackedStringArray(["Optima", "Candara", "Palatino Linotype", "Book Antiqua", "URW Palladio L", "P052", "Georgia", "serif"])
		else:
			f.font_names = PackedStringArray(["Palatino", "Palatino Linotype", "Book Antiqua", "URW Palladio L", "P052", "TeX Gyre Pagella", "Georgia", "DejaVu Serif", "serif"])
		f.font_italic = kind == "italic"
		var v := FontVariation.new()
		v.base_font = f
		# the system's bold cuts are not always found, so the weight is put on here
		if kind == "display":
			v.variation_embolden = 0.55
			v.spacing_glyph = 2
		elif kind == "bold": v.variation_embolden = 0.7
		elif kind == "logo": v.variation_embolden = 1.2
		_fonts[kind] = v
	return _fonts[kind]


static func width(t: String, size: int, kind := "body") -> float:
	return font(kind).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


# A line of text with a dark edge so it reads over anything. pos.y is the baseline.
static func text(on: CanvasItem, t: String, pos: Vector2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, kind := "body", edge := 4) -> void:
	var f := font(kind)
	var x := pos.x
	var w := -1.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= 1000; w = 2000
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= 2000; w = 2000
	if edge > 0:
		on.draw_string_outline(f, Vector2(x, pos.y + 1), t, align, w, size, edge, shade(color.a * 0.75))
	on.draw_string(f, Vector2(x, pos.y), t, align, w, size, color)


# Wrapped text in a column `wide`; pos.y is the first baseline. Returns the height it took.
static func paragraph(on: CanvasItem, t: String, pos: Vector2, wide: float, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, kind := "body") -> float:
	var f := font(kind)
	on.draw_multiline_string_outline(f, pos + Vector2(0, 1), t, align, wide, size, -1, 4, shade(color.a * 0.75))
	on.draw_multiline_string(f, pos, t, align, wide, size, -1, color)
	return f.get_multiline_string_size(t, align, wide, size).y


static func cut_rect(r: Rect2, cut: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), Vector2(b.x, b.y - cut),
		Vector2(b.x - cut, b.y), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), Vector2(a.x, a.y + cut)])


static func _outline(on: CanvasItem, pts: PackedVector2Array, color: Color, wide := 1.5) -> void:
	var loop := pts.duplicate()
	loop.append(pts[0])
	on.draw_polyline(loop, color, wide, true)


# A shape filled from `top` to `bottom`, top to bottom.
static func _shade(on: CanvasItem, pts: PackedVector2Array, r: Rect2, top: Color, bottom: Color) -> void:
	var cols := PackedColorArray()
	for p in pts: cols.append(top.lerp(bottom, clampf((p.y - r.position.y) / maxf(1, r.size.y), 0, 1)))
	on.draw_polygon(pts, cols)


# The panel everything sits on: a dark plate with cut corners and a bronze edge.
static func plate(on: CanvasItem, r: Rect2, cut := 10.0, alpha := 0.86, edge := BRONZE, crest := false) -> void:
	var pts := cut_rect(r, cut)
	_shade(on, pts, r, Color(PLATE, alpha), Color(INK, alpha))
	_outline(on, cut_rect(r.grow(-3.5), maxf(1, cut - 2)), Color(edge, 0.22), 1.0)
	_outline(on, pts, Color(edge, 0.95), 1.5)
	if crest:      # a stud in the middle of the top edge
		diamond(on, Vector2(r.get_center().x, r.position.y), 6, INK)
		diamond(on, Vector2(r.get_center().x, r.position.y), 6, edge, false)
		diamond(on, Vector2(r.get_center().x, r.position.y), 2.5, edge)


static func diamond(on: CanvasItem, c: Vector2, r: float, color: Color, filled := true) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	if filled: on.draw_colored_polygon(pts, color)
	else: _outline(on, pts, color, 1.2)


# A thin line fading out both ways from a diamond: under headings.
static func rule(on: CanvasItem, c: Vector2, half: float, color: Color) -> void:
	for s in [-1.0, 1.0]:
		on.draw_polyline_colors(PackedVector2Array([c + Vector2(s * 9, 0), c + Vector2(s * half, 0)]),
			PackedColorArray([color, Color(color, 0)]), 1.2, true)
	diamond(on, c, 3.5, color)


# A sunken trough filled to `frac`, cut into `parts` if more than one.
static func gauge(on: CanvasItem, r: Rect2, frac: float, color: Color, parts := 1) -> void:
	on.draw_rect(r.grow(2), Color(0, 0, 0, 0.7))
	on.draw_rect(r.grow(2), Color(BRONZE_DIM, 0.9), false, 1.0)
	var f := Rect2(r.position, Vector2(r.size.x * clampf(frac, 0, 1), r.size.y))
	if f.size.x > 0.5:
		_shade(on, PackedVector2Array([f.position, Vector2(f.end.x, f.position.y), f.end, Vector2(f.position.x, f.end.y)]),
			f, color.lightened(0.25), color.darkened(0.45))
		on.draw_rect(Rect2(f.position + Vector2(0, 1), Vector2(f.size.x, maxf(1, r.size.y * 0.18))), Color(1, 1, 1, 0.28))
	for i in range(1, parts):
		var x := r.position.x + r.size.x * i / parts
		on.draw_line(Vector2(x, r.position.y - 2), Vector2(x, r.end.y + 2), Color(0, 0, 0, 0.9), 2.0)


static func _box(key: String, fill: Color, edge: Color, radius: int) -> StyleBoxFlat:
	if not _boxes.has(key):
		var b := StyleBoxFlat.new()
		b.bg_color = fill
		b.border_color = edge
		b.set_border_width_all(1)
		b.border_width_bottom = 2
		b.set_corner_radius_all(radius)
		b.anti_aliasing = true
		_boxes[key] = b
	return _boxes[key]


static func keycap_width(label: String, high := 18.0) -> float:
	return maxf(high, width(label, int(high * 0.62), "bold") + high * 0.6)


# A key of the keyboard, its left edge and middle at `pos`. Returns how wide it came out.
static func keycap(on: CanvasItem, label: String, pos: Vector2, high := 18.0, lit := true) -> float:
	var size := int(high * 0.62)
	var w := keycap_width(label, high)
	on.draw_style_box(_box("key", KEY, KEY_EDGE, 4), Rect2(pos.x, pos.y - high / 2, w, high))
	var f := font("bold")
	on.draw_string(f, Vector2(pos.x, pos.y + size * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, w, size, BONE if lit else ASH)
	return w


# A menu button: a stone plate that lights up under the pointer. `on_page` marks the one whose
# page is showing, `off` one that does nothing now.
static func button(on: CanvasItem, r: Rect2, label: String, hover := false, on_page := false, off := false, size := 18) -> void:
	var pts := cut_rect(r, 8)
	if hover and not off:
		on.draw_texture_rect(glow(), r.grow_individual(30, 22, 30, 22), false, Color(ACCENT, 0.3))
		_shade(on, pts, r, BUTTON_LIT[0], BUTTON_LIT[1])
	else: _shade(on, pts, r, Color(BUTTON[0], 0.94), Color(BUTTON[1], 0.94))
	var edge := EMBER if hover and not off else BRONZE if on_page else BRONZE_DIM.lightened(0.15)
	_outline(on, cut_rect(r.grow(-3.5), 6), Color(edge, 0.25), 1.0)
	_outline(on, pts, edge, 1.5)
	var col := Color(ASH, 0.45) if off else EMBER if hover or on_page else BONE
	var mid := r.get_center()
	text(on, label, Vector2(mid.x + 1, mid.y + size * 0.36), size, col, HORIZONTAL_ALIGNMENT_CENTER, "display", 3)
	if on_page: on.draw_line(Vector2(r.position.x + 14, r.end.y - 6), Vector2(r.end.x - 14, r.end.y - 6), Color(ACCENT, 0.9), 2.0, true)
	if hover and not off:
		var half := width(label, size, "display") / 2 + 14
		diamond(on, mid + Vector2(-half, 0), 3.5, EMBER)
		diamond(on, mid + Vector2(half, 0), 3.5, EMBER)


# --- soft light: textures made once ---

static func _radial(key: String, offsets: Array, alphas: Array, reach: float) -> Texture2D:
	if not _textures.has(key):
		var g := Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		g.offsets = PackedFloat32Array(offsets)
		var cols := PackedColorArray()
		for a in alphas: cols.append(Color(1, 1, 1, a))
		g.colors = cols
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5 + reach, 0.5)
		t.width = 256; t.height = 256
		_textures[key] = t
	return _textures[key]


# Clear in the middle, solid at the corners: draw it over the whole screen in a colour.
static func vignette() -> Texture2D:
	return _radial("vignette", [0.0, 0.5, 1.0], [0.0, 0.0, 1.0], 0.72)


# Solid in the middle, clear at the rim.
static func glow() -> Texture2D:
	return _radial("glow", [0.0, 1.0], [1.0, 0.0], 0.5)


# A dark band that fades out to both sides, behind text over the 3D view.
static func band(on: CanvasItem, r: Rect2, alpha := 0.55) -> void:
	if not _textures.has("band"):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		var t := GradientTexture1D.new()
		t.gradient = g
		_textures["band"] = t
	on.draw_texture_rect(_textures["band"], r, false, shade(alpha))


# --- icons: drawn in a square of half-size `s` round `c` ---

static func _xf(pts: Array, c: Vector2, s: float, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts: out.append(c + Vector2(p[0], p[1]).rotated(rot) * s)
	return out


static func icon(on: CanvasItem, name: String, c: Vector2, s: float, col: Color) -> void:
	var shade := Color(col.darkened(0.45), col.a)
	var tilt := 0.62
	match name:
		"life":                       # a drop of blood
			var pts := PackedVector2Array([c + Vector2(0, -s)])
			for i in 15:
				var a := -0.5 + (PI + 1.0) * i / 14.0
				pts.append(c + Vector2(0, 0.34 * s) + Vector2(cos(a), sin(a)) * 0.62 * s)
			on.draw_colored_polygon(pts, col)
			on.draw_arc(c + Vector2(0, 0.34 * s), 0.36 * s, 0.2, 1.2, 6, Color(1, 1, 1, 0.4 * col.a), maxf(1, s * 0.14), true)
		"shield":
			on.draw_colored_polygon(_xf([[-0.8, -0.82], [0, -1], [0.8, -0.82], [0.8, 0.05], [0.46, 0.66], [0, 1], [-0.46, 0.66], [-0.8, 0.05]], c, s), col)
			on.draw_colored_polygon(_xf([[0, -1], [0.8, -0.82], [0.8, 0.05], [0.46, 0.66], [0, 1]], c, s), shade)
		"soul":                       # the pentagram the souls fill
			on.draw_arc(c, s * 0.94, 0, TAU, 28, col, maxf(1.2, s * 0.13), true)
			var star := PackedVector2Array()
			for i in 6: star.append(c + Vector2.UP.rotated(TAU * 2 * i / 5.0) * s * 0.94)
			on.draw_polyline(star, col, maxf(1.0, s * 0.11), true)
		"sword":
			on.draw_colored_polygon(_xf([[-0.13, 0.3], [-0.13, -0.7], [0, -1.05], [0.13, -0.7], [0.13, 0.3]], c, s, tilt), col)
			on.draw_colored_polygon(_xf([[-0.5, 0.3], [0.5, 0.3], [0.5, 0.46], [-0.5, 0.46]], c, s, tilt), shade)
			on.draw_colored_polygon(_xf([[-0.08, 0.46], [0.08, 0.46], [0.08, 0.86], [-0.08, 0.86]], c, s, tilt), shade)
			on.draw_circle(c + Vector2(0, 0.95).rotated(tilt) * s, s * 0.13, col)
		"mace":
			on.draw_colored_polygon(_xf([[-0.08, -0.2], [0.08, -0.2], [0.08, 1], [-0.08, 1]], c, s, tilt), shade)
			var head := c + Vector2(0, -0.5).rotated(tilt) * s
			for i in 8:
				var d := Vector2.UP.rotated(TAU * i / 8.0)
				var side := d.orthogonal() * 0.14 * s
				on.draw_colored_polygon(PackedVector2Array([head + d * 0.25 * s + side, head + d * 0.66 * s, head + d * 0.25 * s - side]), col)
			on.draw_circle(head, s * 0.36, col)
			on.draw_circle(head + Vector2(0.08, 0.08) * s, s * 0.2, shade)
		"axe":
			on.draw_colored_polygon(_xf([[-0.08, -0.95], [0.08, -0.95], [0.08, 1], [-0.08, 1]], c, s, tilt), shade)
			on.draw_colored_polygon(_xf([[0.08, -0.8], [0.5, -1.0], [0.9, -0.4], [0.56, 0.24], [0.08, -0.02]], c, s, tilt), col)
			on.draw_colored_polygon(_xf([[-0.08, -0.64], [-0.44, -0.42], [-0.08, -0.2]], c, s, tilt), col)
		"hammer":
			on.draw_colored_polygon(_xf([[-0.09, -0.5], [0.09, -0.5], [0.09, 1], [-0.09, 1]], c, s, tilt), shade)
			on.draw_colored_polygon(_xf([[-0.66, -1], [0.66, -1], [0.66, -0.4], [-0.66, -0.4]], c, s, tilt), col)
			on.draw_colored_polygon(_xf([[-0.66, -0.62], [0.66, -0.62], [0.66, -0.4], [-0.66, -0.4]], c, s, tilt), shade)
		"dragon":                     # a tongue of flame
			on.draw_colored_polygon(_xf([[0.08, -1], [0.46, -0.35], [0.7, 0.25], [0.46, 0.8], [0, 1], [-0.46, 0.8], [-0.7, 0.25], [-0.52, -0.2], [-0.26, 0.08], [-0.2, -0.45]], c, s), col)
			on.draw_colored_polygon(_xf([[0.04, -0.2], [0.32, 0.38], [0.2, 0.8], [0, 0.9], [-0.24, 0.76], [-0.3, 0.4]], c, s), Color(col.lightened(0.6), col.a))
		"lightning":
			on.draw_colored_polygon(_xf([[0.2, -1], [-0.55, 0.12], [-0.06, 0.12], [-0.3, 1], [0.58, -0.22], [0.1, -0.22], [0.52, -1]], c, s), col)
		"apocalypse":                 # a black sun
			var pts := PackedVector2Array()
			for i in 24: pts.append(c + Vector2.UP.rotated(TAU * i / 24.0) * s * (1.0 if i % 2 == 0 else 0.56))
			on.draw_colored_polygon(pts, col)
			on.draw_circle(c, s * 0.36, Color(INK, col.a))
			on.draw_circle(c, s * 0.14, col)
		"gate":                       # the gateway's arch
			var arch := PackedVector2Array([c + Vector2(-0.6, 1) * s, c + Vector2(-0.6, -0.25) * s])
			for i in range(1, 12): arch.append(c + Vector2(0, -0.25 * s) + Vector2.LEFT.rotated(PI * i / 12.0) * 0.6 * s)
			arch.append(c + Vector2(0.6, -0.25) * s)
			arch.append(c + Vector2(0.6, 1) * s)
			on.draw_colored_polygon(arch, Color(col, col.a * 0.3))
			on.draw_polyline(arch, col, maxf(1.5, s * 0.2), true)
		"dash":
			for dx in [-0.55, 0.15]:
				on.draw_polyline(_xf([[dx - 0.3, -0.6], [dx + 0.3, 0], [dx - 0.3, 0.6]], c, s), col, maxf(1.5, s * 0.24), true)
