# Low-poly figures built from Godot's primitive meshes, coloured after the 1995 sprites. Every
# model faces -Z, stands on y = 0, and names the parts that animate.
class_name Models
extends RefCounted

static var _mats := {}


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


# --- the player: a hooded skull in a blood-red cloak ---

static func skull() -> Node3D:
	var root := node("Skull")
	var cloak := mat(Color("#7a0a14"), 0, 0.9)
	var bone := mat(Color("#e8e0c8"), 0, 0.6)
	part(root, cyl(0.22, 0.55, 1.25, 8), cloak, Vector3(0, 0.62, 0))
	part(root, cyl(0.0, 0.42, 0.5, 8), cloak, Vector3(0, 1.45, 0.06))                 # hood
	var head := node("Head")
	head.position = Vector3(0, 1.42, -0.06)
	root.add_child(head)
	part(head, sphere(0.25), bone)
	part(head, box(0.3, 0.1, 0.2), bone, Vector3(0, -0.2, -0.04), Vector3.ZERO, "Jaw")
	for s in [-1, 1]:
		part(head, sphere(0.075), mat(Color.BLACK), Vector3(0.09 * s, 0.03, -0.2))
		part(head, sphere(0.035), mat(Color("#ff2010"), 6), Vector3(0.09 * s, 0.03, -0.24), Vector3.ZERO, "Eye")
	part(root, capsule(0.08, 0.55), bone, Vector3(-0.42, 1.0, -0.05), Vector3(0.3, 0, 0.5))   # arms
	part(root, capsule(0.08, 0.55), bone, Vector3(0.42, 1.0, -0.05), Vector3(0.3, 0, -0.5))
	return root


# Weapons lie along -Z from the hand at the origin. Returns [node, reach].
static func weapon(kind: int) -> Array:
	var root := node("Weapon")
	var steel := mat(Color("#c8ccd4"), 0, 0.3, 0.8)
	var wood := mat(Color("#5a3818"), 0, 0.9)
	var gold := mat(Color("#c8a040"), 0, 0.4, 0.6)
	match kind:
		1:   # sword: long, thin, thrusts well
			part(root, box(0.07, 0.025, 1.35), steel, Vector3(0, 0, -0.8))
			part(root, box(0.32, 0.05, 0.06), gold, Vector3(0, 0, -0.1))
			part(root, cyl(0.03, 0.03, 0.22), mat(Color("#2040c0")), Vector3(0, 0, 0.02), Vector3(PI / 2, 0, 0))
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


# --- the enemies ---

static func spearman() -> Node3D:
	var root := node("Spearman")
	var skin := mat(Color("#e0a070"))
	part(root, capsule(0.3, 1.2), mat(Color("#c86818")), Vector3(0, 0.62, 0))
	part(root, sphere(0.2), skin, Vector3(0, 1.38, 0))
	part(root, cyl(0.05, 0.24, 0.22, 8), mat(Color("#8a8a90"), 0, 0.4, 0.6), Vector3(0, 1.55, 0))   # helmet
	var spear := node("Spear")
	spear.position = Vector3(0.3, 1.0, 0)
	root.add_child(spear)
	part(spear, cyl(0.025, 0.025, 1.9), mat(Color("#6a4020")), Vector3(0, 0, -0.55), Vector3(PI / 2, 0, 0))
	part(spear, cyl(0.0, 0.07, 0.3, 6), mat(Color("#d0d0d8"), 0, 0.3, 0.8), Vector3(0, 0, -1.6), Vector3(-PI / 2, 0, 0))
	return root


static func crossbowman() -> Node3D:
	var root := node("Crossbowman")
	part(root, capsule(0.3, 1.2), mat(Color("#2f6a30")), Vector3(0, 0.62, 0))
	part(root, sphere(0.2), mat(Color("#e0a070")), Vector3(0, 1.38, 0))
	part(root, cyl(0.0, 0.26, 0.38, 8), mat(Color("#1d4a20")), Vector3(0, 1.58, 0.02))     # hood
	var bow := node("Bow")
	bow.position = Vector3(0, 1.05, -0.3)
	root.add_child(bow)
	part(bow, box(0.08, 0.08, 0.7), mat(Color("#6a4020")), Vector3(0, 0, -0.1))
	part(bow, box(0.7, 0.05, 0.06), mat(Color("#403030")), Vector3(0, 0, -0.4))
	return root


static func magician() -> Node3D:
	var root := node("Magician")
	var robe := mat(Color("#5a1878"))
	part(root, cyl(0.15, 0.5, 1.4, 8), robe, Vector3(0, 0.7, 0))
	part(root, sphere(0.19), mat(Color("#d8b090")), Vector3(0, 1.5, 0))
	part(root, cyl(0.0, 0.26, 0.7, 8), robe, Vector3(0, 1.9, 0))                           # hat
	part(root, cyl(0.03, 0.03, 1.8), mat(Color("#4a3020")), Vector3(0.45, 0.9, -0.1))       # staff
	part(root, sphere(0.12), mat(Color("#60ff90"), 4), Vector3(0.45, 1.85, -0.1), Vector3.ZERO, "Orb")
	return root


static func angel() -> Node3D:
	var root := node("Angel")
	var white := mat(Color("#f4f0ff"), 1.5)
	part(root, capsule(0.25, 1.1), white, Vector3(0, 0.6, 0))
	part(root, sphere(0.18), white, Vector3(0, 1.3, 0))
	part(root, cyl(0.2, 0.2, 0.03, 12), mat(Color("#ffe060"), 4), Vector3(0, 1.58, 0))      # halo
	for s in [-1, 1]:
		part(root, box(1.0, 0.05, 0.4), white, Vector3(0.6 * s, 0.95, 0.2), Vector3(0, 0, 0.35 * s), "Wing")
	return root


# --- things ---

static func soul() -> Node3D:
	var root := node("Soul")
	part(root, sphere(0.18), mat(Color("#70b0ff"), 5))
	part(root, sphere(0.3), mat(Color(0.4, 0.6, 1.0, 0.25), 2))
	return root


static func potion() -> Node3D:
	var root := node("Potion")
	var glass := mat(Color(1, 1, 1, 0.35), 0, 0.1)
	part(root, sphere(0.2), glass, Vector3(0, 0.25, 0))
	part(root, cyl(0.06, 0.06, 0.2), glass, Vector3(0, 0.5, 0))
	part(root, sphere(0.16), mat(Color.RED, 3), Vector3(0, 0.25, 0), Vector3.ZERO, "Liquid")
	return root


static func gateway() -> Node3D:
	var root := node("Gateway")
	var ring := TorusMesh.new()
	ring.inner_radius = 0.75
	ring.outer_radius = 0.95
	ring.rings = 24
	ring.ring_segments = 8
	part(root, ring, mat(Color("#ff30ff"), 4), Vector3(0, 1.0, 0), Vector3(PI / 2, 0, 0), "Ring")
	var disc := CylinderMesh.new()
	disc.top_radius = 0.75; disc.bottom_radius = 0.75; disc.height = 0.02; disc.radial_segments = 24
	part(root, disc, mat(Color(0.6, 0.1, 0.8, 0.0), 3), Vector3(0, 1.0, 0), Vector3(PI / 2, 0, 0), "Portal")
	return root


static func door() -> Node3D:
	var root := node("Door")
	var stone := mat(Color("#302830"))
	part(root, box(0.3, 2.6, 0.5), stone, Vector3(-0.85, 1.3, 0))
	part(root, box(0.3, 2.6, 0.5), stone, Vector3(0.85, 1.3, 0))
	part(root, box(2.0, 0.35, 0.5), stone, Vector3(0, 2.6, 0))
	part(root, box(1.4, 2.4, 0.06), mat(Color("#c010c0"), 2.5), Vector3(0, 1.2, 0), Vector3.ZERO, "Glow")
	return root


static func bolt() -> Node3D:
	var root := node("Bolt")
	part(root, cyl(0.02, 0.02, 0.6), mat(Color("#8a6030")), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	part(root, cyl(0.0, 0.045, 0.12, 6), mat(Color("#e0e0e8"), 0, 0.3, 0.8), Vector3(0, 0, -0.33), Vector3(-PI / 2, 0, 0))
	return root


static func orb(color: Color, r: float) -> Node3D:
	var root := node("Orb")
	part(root, sphere(r), mat(color, 6))
	part(root, sphere(r * 1.7), mat(Color(color, 0.25), 2))
	return root


static func lightning() -> Node3D:
	var root := node("Lightning")
	part(root, capsule(0.09, 1.3), mat(Color("#a0f0ff"), 8), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	return root
