# One level's crypt in 3D: the 1995 level picture on the floor, its obstacles raised into stone
# blocks textured with the same picture, the doors enemies come out of, and the light.
class_name Arena
extends Node3D

const WALL_H := 2.6
const SIZE := Vector2(GameData.ARENA_W * GameData.PX, GameData.ARENA_H * GameData.PX)   # 43.4 x 37.5

var grid: Dictionary
var cell := GameData.CELL * GameData.PX
# Is this point on one of the doors?
func at_door(p: Vector3) -> bool:
	return doors.any(func(d): return Vector2(d.node.global_position.x - p.x, d.node.global_position.z - p.z).length() < 1.1)


var doors: Array = []          # [{ pos: Vector3 (in front of it, on open floor), facing: Vector3 }]
var _data: GameData
var _level := 0
var _floor_mat: StandardMaterial3D
var _wall_mat: StandardMaterial3D
var _wall_rects: Array[Rect2i] = []
var _caps: Array[Node] = []                       # the snow lying on the walls, in the king's look
var _door_lights: Array[OmniLight3D] = []
var center := Vector3(SIZE.x / 2, 0, SIZE.y / 2)


func build(data: GameData, level: int) -> void:
	grid = data.grid(level)
	_data = data
	_level = level
	var tex := _picture()

	# the floor, with the level's picture
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = tex
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	floor_mat.roughness = 0.95
	var plane := PlaneMesh.new()
	plane.size = SIZE
	_floor_mat = floor_mat
	var fl := Models.part(self, plane, floor_mat, Vector3(SIZE.x / 2, 0, SIZE.y / 2))
	fl.name = "Floor"

	var body := StaticBody3D.new()
	body.name = "Walls"
	add_child(body)
	_box_collider(body, Vector3(SIZE.x / 2, -0.5, SIZE.y / 2), Vector3(SIZE.x + 4, 1, SIZE.y + 4))   # floor
	# the arena's rim, in case the picture leaves a gap
	for r in [[Vector3(SIZE.x / 2, 2, -0.5), Vector3(SIZE.x + 2, 4, 1)], [Vector3(SIZE.x / 2, 2, SIZE.y + 0.5), Vector3(SIZE.x + 2, 4, 1)],
			[Vector3(-0.5, 2, SIZE.y / 2), Vector3(1, 4, SIZE.y + 2)], [Vector3(SIZE.x + 0.5, 2, SIZE.y / 2), Vector3(1, 4, SIZE.y + 2)]]:
		_box_collider(body, r[0], r[1])

	# walls: the obstacle grid merged into as few blocks as it takes, wearing the level's picture
	var wall_mat := StandardMaterial3D.new()
	wall_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	wall_mat.uv1_triplanar = true
	wall_mat.uv1_world_triplanar = true
	wall_mat.roughness = 0.9
	_wall_mat = wall_mat
	_wall_rects = _rects()
	for r in _wall_rects:
		var size := Vector3(r.size.x * cell, WALL_H, r.size.y * cell)
		var pos := Vector3((r.position.x + r.size.x / 2.0) * cell, WALL_H / 2, (r.position.y + r.size.y / 2.0) * cell)
		Models.part(self, Models.box(size.x, size.y, size.z), wall_mat, pos)
		_box_collider(body, pos, size)
	_dress(tex)

	# doors stand where the level placed them; enemies step out onto the nearest open floor
	for a in data.actives(level):
		if a[0] != "door": continue
		var at: Vector3 = a[1]
		var facing := (center - at)
		facing = Vector3(signf(facing.x), 0, 0) if absf(facing.x) / SIZE.x > absf(facing.z) / SIZE.y else Vector3(0, 0, signf(facing.z))
		var d := Models.door()
		add_child(d)
		d.position = Vector3(clampf(at.x, 1, SIZE.x - 1), 0, clampf(at.z, 0.3, SIZE.y - 0.3))
		d.look_at(d.position + facing, Vector3.UP)
		var light := OmniLight3D.new()
		light.light_color = Models.tint(Color("#ff40ff"))
		_door_lights.append(light)
		light.light_energy = 1.6
		light.omni_range = 5
		light.position = d.position + facing * 0.8 + Vector3(0, 1.6, 0)
		add_child(light)
		var spot := d.position
		for i in 40:
			spot += facing * 0.25
			if not blocked(spot, 0.6): break
		doors.append({ pos = spot + facing * 0.8, facing = facing, node = d })

	_lights()


func _box_collider(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)


# Greedy rectangles over the solid cells: runs along rows, grown downwards while they match.
func _rects() -> Array[Rect2i]:
	var gw: int = grid.w
	var gh: int = grid.h
	var used := PackedByteArray()
	used.resize(gw * gh)
	var out: Array[Rect2i] = []
	for y in gh:
		var x := 0
		while x < gw:
			if not grid.solid[y * gw + x] or used[y * gw + x]:
				x += 1; continue
			var w := 0
			while x + w < gw and grid.solid[y * gw + x + w] and not used[y * gw + x + w]: w += 1
			var h := 1
			while y + h < gh:
				var ok := true
				for i in w:
					if not grid.solid[(y + h) * gw + x + i] or used[(y + h) * gw + x + i]:
						ok = false; break
				if not ok: break
				h += 1
			for j in h:
				for i in w: used[(y + j) * gw + x + i] = 1
			out.append(Rect2i(x, y, w, h))
			x += w
	return out


# The light, in the look chosen; restyle() swaps it on a level already built.
var _look: Array[Node] = []

func _lights() -> void:
	var before := get_child_count()
	if Models.king: _snow_night()
	else: _crypt()
	_look.assign(get_children().slice(before))


# The level's picture: in the king's look, the winter night tools/arena2d.py made of it for the 2D
# remake (the same walls in the same places), if it is there.
func _picture() -> ImageTexture:
	var img := _data.background(_level)
	if Models.king:
		var path := ProjectSettings.globalize_path("res://").path_join("../godot/art/bg_king_%02d.png" % (_level + 1))
		var king := Image.load_from_file(path) if FileAccess.file_exists(path) else null
		if king: img = king.get_region(Rect2i(0, 0, img.get_width(), img.get_height()))
	return ImageTexture.create_from_image(img)


# Floor and walls in the look chosen. The 1995 look wears the level's picture on both; the king's
# keeps his winter picture on the floor but builds the walls of dark slate with snow lying on them,
# as the picture's few wall pixels, stretched up a wall's side, would only be white noise.
func _dress(tex: ImageTexture) -> void:
	_floor_mat.albedo_texture = tex
	for c in _caps: c.queue_free()
	_caps.clear()
	if Models.king:
		_floor_mat.albedo_color = Color(0.62, 0.64, 0.7)
		_wall_mat.albedo_texture = _slate()
		_wall_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
		_wall_mat.albedo_color = Color.WHITE
		var snow := StandardMaterial3D.new()
		snow.albedo_color = Color("#d8e0ec")
		snow.roughness = 1.0
		for r in _wall_rects:
			var size := Vector3(r.size.x * cell + 0.08, 0.14, r.size.y * cell + 0.08)
			var pos := Vector3((r.position.x + r.size.x / 2.0) * cell, WALL_H + 0.05, (r.position.y + r.size.y / 2.0) * cell)
			_caps.append(Models.part(self, Models.box(size.x, size.y, size.z), snow, pos))
	else:
		_floor_mat.albedo_color = Color.WHITE
		_wall_mat.albedo_texture = tex
		_wall_mat.uv1_scale = Vector3(1.0 / SIZE.x, 1.0 / SIZE.y, 1.0 / SIZE.y)
		_wall_mat.albedo_color = Color(0.85, 0.85, 0.85)


# Dark slate blocks in courses, a texture for 2 x 2 m of wall: 64 px, 32 x 16 to a block, each its
# own shade, grained, with dark mortar between and a little frost on the blocks' upper edges.
static var _slate_tex: ImageTexture

static func _slate() -> ImageTexture:
	if _slate_tex: return _slate_tex
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1995
	var mortar := Color("#14171d")
	for row in 4:
		var shift := 16 * (row % 2)
		for col in 3:                                     # the third wraps round to close the row
			var shade := rng.randf_range(0.0, 1.0)
			var base := Color("#2c323c").lerp(Color("#4a525e"), shade)
			for y in range(row * 16, row * 16 + 16):
				for xx in range(col * 32 - shift, col * 32 - shift + 32):
					var x := posmod(xx, 64)
					var c := base.lightened(rng.randf_range(-0.06, 0.08))
					if y % 16 == 0 or xx == col * 32 - shift: c = mortar
					elif y % 16 == 1: c = c.lerp(Color("#aeb8c8"), 0.45)          # frost on the top edge
					img.set_pixel(x, y, c)
	_slate_tex = ImageTexture.create_from_image(img)
	return _slate_tex


func restyle() -> void:
	for n in _look: n.queue_free()
	_snow = null
	_lights()
	if _data == null: return
	_dress(_picture())
	for l in _door_lights: l.light_color = Models.tint(Color("#ff40ff"))
	for d in doors:                                       # the doors, rebuilt where they stand
		var old: Node3D = d.node
		var n := Models.door()
		add_child(n)
		n.transform = old.transform
		d.node = n
		old.queue_free()


# The 1995 look: a dark crypt in purple light.
func _crypt() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#050308")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#4a3a50")
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color("#1a0c18")
	env.fog_density = 0.012
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("#c8b8e0")
	moon.light_energy = 0.9
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-60, 30, 0)
	add_child(moon)


# Snow at night, as in the concept art: cold grey light with little colour left but the gold,
# a white fog lying low on the floor, and snow drifting down round whoever is looking.
func _snow_night() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0a0b0e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#5a6270")
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color("#5c6472")
	env.fog_light_energy = 0.7
	env.fog_density = 0.008
	env.fog_sky_affect = 0.0
	env.fog_height = 1.0                 # thick below this, thinning above
	env.fog_height_density = 0.55
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("#dfe6f2")
	moon.light_energy = 1.1
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-60, 30, 0)
	add_child(moon)
	_snow = _snowfall()
	add_child(_snow)


var _snow: GPUParticles3D


# Flakes fall from a box over what the camera sees and blow sideways; the box follows the camera,
# the flakes once fallen do not.
static func _snowfall() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Snow"
	p.amount = 3500
	p.lifetime = 4.0
	p.preprocess = 4.0
	p.visibility_aabb = AABB(Vector3(-20, -16, -20), Vector3(40, 26, 40))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(10, 0.5, 9)
	m.direction = Vector3(0.45, -1, 0.15)
	m.spread = 12
	m.initial_velocity_min = 1.6
	m.initial_velocity_max = 2.6
	m.gravity = Vector3(0.4, -0.5, 0.1)    # the wind, and a slow fall (turbulence would hold them up)
	m.scale_min = 0.5
	m.scale_max = 1.4
	p.process_material = m
	var flake := QuadMesh.new()
	flake.size = Vector2(0.06, 0.13)          # a little streaked by the fall
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.92, 0.94, 1.0, 0.85)
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA     # a flake at the lens would be a white blot
	look.distance_fade_min_distance = 0.6
	look.distance_fade_max_distance = 2.2
	var soft := GradientTexture2D.new()      # round, soft-edged
	soft.width = 16; soft.height = 16
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5); soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color.WHITE); soft.gradient.set_color(1, Color(1, 1, 1, 0))
	look.albedo_texture = soft
	flake.material = look
	p.draw_pass_1 = flake
	return p


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not _snow or not cam: return
	var ahead := -cam.global_basis.z
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	_snow.global_position = cam.global_position + ahead * 7 + Vector3(-1.5, 5, 0)    # ahead, and upwind


# --- questions about the floor plan ---

func is_wall(p: Vector3) -> bool:
	var cx := floori(p.x / cell)
	var cy := floori(p.z / cell)
	if cx < 0 or cy < 0 or cx >= grid.w or cy >= grid.h: return true
	return grid.solid[cy * grid.w + cx] == 1


# Is a circle of radius r around p on a wall, or out of the arena?
func blocked(p: Vector3, r: float) -> bool:
	for o in [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r),
			Vector3(r, 0, r) * 0.7, Vector3(-r, 0, r) * 0.7, Vector3(r, 0, -r) * 0.7, Vector3(-r, 0, -r) * 0.7]:
		if is_wall(p + o): return true
	return false


# Can something at a see something at b, over the floor plan?
func clear_line(a: Vector3, b: Vector3) -> bool:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var steps := int(d.length() / (cell * 0.5)) + 1
	for i in steps + 1:
		if is_wall(a + d * (float(i) / steps)): return false
	return true


func random_open(rng: RandomNumberGenerator, r := 0.6, away_from := Vector3(-100, 0, -100), min_dist := 0.0) -> Vector3:
	for i in 200:
		var p := Vector3(rng.randf_range(2, SIZE.x - 2), 0, rng.randf_range(2, SIZE.y - 2))
		if not blocked(p, r) and Vector2(p.x - away_from.x, p.z - away_from.z).length() >= min_dist: return p
	return center
