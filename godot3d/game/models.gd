# Low-poly figures built from Godot's primitive meshes, coloured after the 1995 sprites. Every
# model faces -Z, stands on y = 0, and names the parts that animate.
class_name Models
extends RefCounted

static var _mats := {}
static var king := true             # the skeleton king of our concept art in the snow, or the 1995 crypt's red-hooded skull


# In the king's look the colour of magic and light moves into his palette by its hue, as the 2D
# remake's texts do: magentas, purples and blues to soul-light, greens and cyans to its palest,
# oranges and yellows to gold; blood stays red, and white stays white.
const SOUL := Color("#9cc8f0")
const SOUL_LIGHT := Color("#e4f4ff")
const GOLD := Color("#e0b040")
const GLOW := Color("#ffd040")

static func tint(c: Color) -> Color:
	if not king or c.s < 0.2: return c
	var out := c
	if c.h < 0.05 or c.h >= 0.95: return c
	elif c.h < 0.17: out = GLOW
	elif c.h < 0.58: out = SOUL_LIGHT
	else: out = SOUL
	out.a = c.a
	return out


static func mat(color: Color, glow := 0.0, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s" % [color.to_html(), glow, rough, metal]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal
		if color.a < 1: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow > 0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


static func part(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	if name != "": mi.name = name
	parent.add_child(mi)
	return mi


static func box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new(); b.size = Vector3(x, y, z); return b

static func sphere(r: float, h := -1.0) -> SphereMesh:
	var s := SphereMesh.new(); s.radius = r; s.height = 2 * r if h < 0 else h
	s.radial_segments = 12; s.rings = 6; return s

static func cyl(top: float, bottom: float, h: float, sides := 10) -> CylinderMesh:
	var c := CylinderMesh.new(); c.top_radius = top; c.bottom_radius = bottom; c.height = h
	c.radial_segments = sides; c.rings = 1; return c

static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new(); c.radius = r; c.height = h; c.radial_segments = 10; c.rings = 4; return c


static func node(name := "") -> Node3D:
	var n := Node3D.new()
	if name != "": n.name = name
	return n


# --- the player's weapons (its body is in skull_rig.gd) ---

# Weapons lie along -Z from the hand at the origin. Returns [node, reach].
static func weapon(kind: int) -> Array:
	var root := node("Weapon")
	var steel := mat(Color("#c8ccd4"), 0, 0.3, 0.8)
	var wood := mat(Color("#5a3818"), 0, 0.9)
	var gold := mat(Color("#c8a040"), 0, 0.4, 0.6)
	match kind:
		1 when not king:   # sword: long, thin, thrusts well
			part(root, box(0.07, 0.025, 1.35), steel, Vector3(0, 0, -0.8))
			part(root, box(0.32, 0.05, 0.06), gold, Vector3(0, 0, -0.1))
			part(root, cyl(0.03, 0.03, 0.22), mat(Color("#2040c0")), Vector3(0, 0, 0.02), Vector3(PI / 2, 0, 0))
			return [root, 1.5]
		1:   # the king's sword: a rapier, as long, with a swept hilt
			part(root, box(0.04, 0.018, 1.3), steel, Vector3(0, 0, -0.8))
			part(root, cyl(0.0, 0.02, 0.12, 4), steel, Vector3(0, 0, -1.51), Vector3(-PI / 2, 0, 0))
			part(root, cyl(0.012, 0.012, 0.36, 6), steel, Vector3(0, 0, -0.13), Vector3(0, 0, PI / 2))      # quillons
			for s in [-1, 1]: part(root, sphere(0.022), steel, Vector3(0.18 * s, 0, -0.13))
			var ring := TorusMesh.new()
			ring.inner_radius = 0.045; ring.outer_radius = 0.06; ring.rings = 12; ring.ring_segments = 4
			for s in [-1, 1]: part(root, ring, steel, Vector3(0.06 * s, 0, -0.2))
			var bow := [Vector3(0, 0, -0.13), Vector3(0, 0.08, -0.1), Vector3(0, 0.11, -0.01), Vector3(0, 0.08, 0.09), Vector3(0, 0.015, 0.13)]
			for i in bow.size() - 1:      # the knuckle bow, guard to pommel
				var bar := part(root, cyl(0.009, 0.009, 1.0, 5), steel)
				Rig.bone(bar, bow[i], bow[i + 1], true)
			part(root, cyl(0.022, 0.026, 0.22, 6), mat(Color("#2e241e"), 0, 0.8), Vector3(0, 0, 0.01), Vector3(PI / 2, 0, 0))
			part(root, sphere(0.035), steel, Vector3(0, 0, 0.14))
			return [root, 1.5]
		2:   # mace: short, a spiked ball
			part(root, cyl(0.035, 0.035, 0.85), wood, Vector3(0, 0, -0.42), Vector3(PI / 2, 0, 0))
			part(root, sphere(0.17), steel, Vector3(0, 0, -0.95))
			for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
				part(root, cyl(0.0, 0.05, 0.16, 6), steel, Vector3(0, 0, -0.95) + d * 0.18, Vector3(PI / 2, 0, 0) if d.y == 0 else Vector3.ZERO)
			return [root, 1.12]
		3:   # axe: heavy blade on a long haft
			part(root, cyl(0.035, 0.035, 1.2), wood, Vector3(0, 0, -0.6), Vector3(PI / 2, 0, 0))
			part(root, box(0.5, 0.05, 0.32), steel, Vector3(-0.18, 0, -1.08))
			return [root, 1.3]
		_:   # the potion's war hammer
			part(root, cyl(0.045, 0.045, 1.1), wood, Vector3(0, 0, -0.55), Vector3(PI / 2, 0, 0))
			part(root, box(0.55, 0.32, 0.32), mat(Color("#706870"), 0, 0.5, 0.6), Vector3(0, 0, -1.15))
			return [root, 1.35]


# --- the angels (the other enemies are in enemy_rig.gd) ---

static func angel() -> Node3D:
	var root := node("Angel")
	if not king:
		var white := mat(Color("#f4f0ff"), 1.5)
		part(root, capsule(0.25, 1.1), white, Vector3(0, 0.6, 0))
		part(root, sphere(0.18), white, Vector3(0, 1.3, 0))
		part(root, cyl(0.2, 0.2, 0.03, 12), mat(Color("#ffe060"), 4), Vector3(0, 1.58, 0))      # halo
		for s in [-1, 1]:
			part(root, box(1.0, 0.05, 0.4), white, Vector3(0.6 * s, 0.95, 0.2), Vector3(0, 0, 0.35 * s), "Wing")
		return root
	# the king's look: gold armour over a white robe, a ring of light, and white wings edged in gold
	var gold := mat(GOLD, 0.4, 0.35, 0.8)
	var robe := mat(Color("#ecEAE4"), 0.6)
	part(root, cyl(0.12, 0.34, 0.9, 10), robe, Vector3(0, 0.45, 0))
	part(root, cyl(0.22, 0.2, 0.42, 10), gold, Vector3(0, 1.02, 0))                     # breastplate
	for s in [-1, 1]: part(root, sphere(0.12), gold, Vector3(0.22 * s, 1.2, 0))           # pauldrons
	part(root, sphere(0.16), mat(Color("#f0d8b0"), 0.3), Vector3(0, 1.38, 0))
	part(root, cyl(0.17, 0.17, 0.1, 10), gold, Vector3(0, 1.46, 0))                      # the helm's band
	var halo := TorusMesh.new()
	halo.inner_radius = 0.17; halo.outer_radius = 0.22; halo.rings = 20; halo.ring_segments = 6
	part(root, halo, mat(Color("#fff4b0"), 4), Vector3(0, 1.66, 0))
	for s in [-1, 1]:
		var wing := node("Wing%s" % ("L" if s < 0 else "R"))
		wing.position = Vector3(0.18 * s, 1.15, 0.12)
		wing.rotation = Vector3(0, 0, 0.3 * s)
		root.add_child(wing)
		for i in 4:                                        # feathers, longest at the tip
			var l := 0.5 + 0.18 * i
			part(wing, box(l, 0.03, 0.16), mat(Color("#f4f8ff"), 0.8), Vector3((0.2 + 0.2 * i) * s, -0.05 * i, 0.06 * i), Vector3(0, 0, -0.08 * i * s))
		part(wing, box(1.1, 0.05, 0.05), gold, Vector3(0.55 * s, 0.02, -0.08))             # the gilded leading edge
	return root


# --- things ---

static func soul() -> Node3D:
	var root := node("Soul")
	if not king:
		part(root, sphere(0.18), mat(Color("#70b0ff"), 5))
		part(root, sphere(0.3), mat(Color(0.4, 0.6, 1.0, 0.25), 2))
		return root
	# a small skull of soul-light, hollow-eyed, in a pale flame
	var light := mat(SOUL_LIGHT, 4)
	part(root, sphere(0.15), light, Vector3(0, 0, 0))
	part(root, cyl(0.0, 0.12, 0.3, 8), mat(SOUL, 3), Vector3(0, 0.2, 0.04), Vector3(-0.35, 0, 0))   # the flame off it
	for s in [-1, 1]: part(root, sphere(0.04), mat(Color("#2a3a5a")), Vector3(0.055 * s, 0.02, -0.13))
	part(root, sphere(0.3), mat(Color(SOUL, 0.22), 2))
	return root


static func potion() -> Node3D:
	var root := node("Potion")
	var glass := mat(Color(1, 1, 1, 0.35), 0, 0.1)
	part(root, sphere(0.2), glass, Vector3(0, 0.25, 0))
	part(root, cyl(0.06, 0.06, 0.2), glass, Vector3(0, 0.5, 0))
	part(root, sphere(0.16), mat(Color.RED, 3), Vector3(0, 0.25, 0), Vector3.ZERO, "Liquid")
	if king:                                               # a gold ring at the neck and a cork
		part(root, cyl(0.075, 0.075, 0.04), mat(GOLD, 0.3, 0.35, 0.8), Vector3(0, 0.55, 0))
		part(root, cyl(0.05, 0.055, 0.07), mat(Color("#5c3e24")), Vector3(0, 0.62, 0))
	return root


static func gateway() -> Node3D:
	var root := node("Gateway")
	var ring := TorusMesh.new()
	ring.inner_radius = 0.75
	ring.outer_radius = 0.95
	ring.rings = 24
	ring.ring_segments = 8
	part(root, ring, mat(GOLD, 2, 0.35, 0.8) if king else mat(Color("#ff30ff"), 4), Vector3(0, 1.0, 0), Vector3(PI / 2, 0, 0), "Ring")
	var disc := CylinderMesh.new()
	disc.top_radius = 0.75; disc.bottom_radius = 0.75; disc.height = 0.02; disc.radial_segments = 24
	part(root, disc, mat(Color(0.6, 0.1, 0.8, 0.0), 3), Vector3(0, 1.0, 0), Vector3(PI / 2, 0, 0), "Portal")
	return root


static func door() -> Node3D:
	var root := node("Door")
	var stone := mat(Color("#2a2c34") if king else Color("#302830"))
	part(root, box(0.3, 2.6, 0.5), stone, Vector3(-0.85, 1.3, 0))
	part(root, box(0.3, 2.6, 0.5), stone, Vector3(0.85, 1.3, 0))
	part(root, box(2.0, 0.35, 0.5), stone, Vector3(0, 2.6, 0))
	part(root, box(1.4, 2.4, 0.06), mat(SOUL, 2.5) if king else mat(Color("#c010c0"), 2.5), Vector3(0, 1.2, 0), Vector3.ZERO, "Glow")
	if king:                                               # a portcullis before the light, gold above it
		var iron := mat(Color("#454a54"), 0, 0.5, 0.7)
		for i in 5: part(root, box(0.06, 2.4, 0.06), iron, Vector3(-0.56 + 0.28 * i, 1.2, -0.08))
		for y in [0.6, 1.5]: part(root, box(1.4, 0.06, 0.06), iron, Vector3(0, y, -0.08))
		part(root, box(2.04, 0.08, 0.54), mat(GOLD, 0.3, 0.35, 0.8), Vector3(0, 2.4, 0))
		for s in [-1, 1]: part(root, box(0.34, 0.12, 0.56), mat(Color("#eaf0f8")), Vector3(0.85 * s, 2.64, 0))     # snow on the posts
		part(root, box(2.04, 0.08, 0.56), mat(Color("#eaf0f8")), Vector3(0, 2.81, 0))
	return root


static func bolt() -> Node3D:
	var root := node("Bolt")
	part(root, cyl(0.02, 0.02, 0.6), mat(Color("#8a6030")), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	part(root, cyl(0.0, 0.045, 0.12, 6), mat(Color("#e0e0e8"), 0, 0.3, 0.8), Vector3(0, 0, -0.33), Vector3(-PI / 2, 0, 0))
	if king:                                               # white fletching
		for r in [0.0, PI / 2]: part(root, box(0.1, 0.005, 0.14), mat(Color("#f4f8ff")), Vector3(0, 0, 0.25), Vector3(0, 0, r))
	return root


static func orb(color: Color, r: float) -> Node3D:
	var root := node("Orb")
	color = tint(color)
	part(root, sphere(r), mat(color, 6))
	part(root, sphere(r * 1.7), mat(Color(color, 0.25), 2))
	return root


# The summoning's flash: a glowing five-pointed star that lies flat.
static func pentagram(r: float) -> Node3D:
	var root := node("Pentagram")
	var glow := mat(Color(GOLD, 0.85), 4) if king else mat(Color(1.0, 0.25, 1.0, 0.8), 4)
	for i in 5:
		var a := TAU * i / 5
		var b := TAU * (i + 2) / 5
		var p := Vector3(sin(a), 0, -cos(a)) * r
		var q := Vector3(sin(b), 0, -cos(b)) * r
		part(root, box(0.05, 0.03, p.distance_to(q)), glow, (p + q) / 2, Vector3(0, atan2(q.x - p.x, q.z - p.z), 0))
	return root


static func lightning() -> Node3D:
	var root := node("Lightning")
	part(root, capsule(0.09, 1.3), mat(SOUL_LIGHT if king else Color("#a0f0ff"), 8), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	return root
