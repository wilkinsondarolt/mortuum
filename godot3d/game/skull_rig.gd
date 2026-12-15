# The skull's body: a jointed skeleton in a cloth cloak, posed every tick from what the player is
# doing (walking, jumping, dashing, swinging, casting, reeling, dying). No keyframes: legs and arms
# are solved to reach where the feet and hands should be, and springs carry the rest.
#
# It only follows. The blade that hits things is the player's weapon_pivot, which the weapon arm
# reaches for; nothing here changes the rules.
class_name SkullRig
extends Node3D

const HIP_Y := 0.74
const LEG := 0.36                   # thigh and shin, each
const ARM := 0.36                   # upper arm and forearm, each
const SHOULDER := Vector3(0.25, 0.54, 0.02)     # from the hips
const RUN := 6.5                    # the speed the full stride is made for
const COLUMNS := 17                 # of the cloak, round the back from one arm to the other
const CLOAK_ARC := 2.05             # radians to each side of straight behind
const CLOAK_ROWS := [[0.70, 0.13], [0.61, 0.29], [0.30, 0.31], [-0.05, 0.37], [-0.38, 0.46]]   # [height from the hips, radius]


# A value (or vector) on a spring.
class Spring:
	var at = 0.0
	var vel = 0.0
	var k: float
	var c: float
	func _init(start, stiff: float, damp: float) -> void:
		at = start; vel = start * 0.0; k = stiff; c = damp
	func step(target, dt: float):
		vel += ((target - at) * k - vel * c) * dt
		at += vel * dt
		return at


var player                           # Player
var body: Node3D                     # hips up: leans and twists
var head: Node3D
var jaw: MeshInstance3D
var palm_glow: MeshInstance3D
var feet := [Vector3.ZERO, Vector3.ZERO]        # left, right, in the player's space
var hands := [Vector3.ZERO, Vector3.ZERO]

var _thighs: Array[MeshInstance3D] = []
var _shins: Array[MeshInstance3D] = []
var _boots: Array[MeshInstance3D] = []
var _uppers: Array[MeshInstance3D] = []
var _fores: Array[MeshInstance3D] = []
var _palms: Array[MeshInstance3D] = []
var _cloak := ArrayMesh.new()
var _cloak_mat: StandardMaterial3D

var _t := 0.0
var _phase := 0.0                    # 0..1, one step of each leg
var _walk := 0.0                     # 0 standing .. 1 walking
var _air := 0.0                      # 0 on the floor .. 1 in the air
var _was_floor := true
var _fall := 0.0                     # speed of the fall so far
var _lean := Spring.new(Vector3.ZERO, 130.0, 17.0)      # x pitch, z roll
var _twist := Spring.new(0.0, 220.0, 22.0)
var _squat := Spring.new(0.0, 190.0, 17.0)              # hips below standing height
var _flinch := Spring.new(Vector3.ZERO, 120.0, 13.0)
var _look := Spring.new(Vector2.ZERO, 60.0, 14.0)
var _off_hand := Spring.new(Vector3(-0.4, 0.85, -0.1), 170.0, 20.0)
var _hem: Array[Spring] = []
var _mid: Array[Spring] = []
var _cast := 0.0                     # seconds left of a casting gesture
var _cast_big := false               # both arms thrown up: Apocalypse, Gate
var _draw := 0.0                     # seconds left of drawing a weapon
var _swap := 0.0                     # sideways offset left of a weapon changing hands
var _roll := 0.0                     # the weapon turned so its edge leads
var _rise := 0.0                     # seconds left of being summoned
var _gape := 0.0                     # jaw


func _init() -> void:
	name = "Skull"
	var bone := Models.mat(Color("#e8e0c8"), 0, 0.6)
	var robe := Models.mat(Color("#2a0a12"), 0, 0.95)
	var boot := Models.mat(Color("#1c1418"), 0, 0.8)
	var gold := Models.mat(Color("#c8a040"), 0, 0.4, 0.6)
	body = Models.node("Body")
	add_child(body)
	Models.part(body, Models.cyl(0.17, 0.2, 0.26, 8), robe, Vector3(0, 0.02, 0))             # hips
	Models.part(body, Models.cyl(0.2, 0.15, 0.4, 8), robe, Vector3(0, 0.35, 0))              # chest
	for i in 3: Models.part(body, Models.box(0.27 - i * 0.03, 0.03, 0.05), bone, Vector3(0, 0.47 - i * 0.09, -0.17 + i * 0.012))   # ribs
	Models.part(body, Models.cyl(0.205, 0.205, 0.06, 8), gold, Vector3(0, 0.13, 0))          # belt
	Models.part(body, Models.cyl(0.05, 0.05, 0.16, 6), bone, Vector3(0, 0.61, 0))            # neck
	for s in [-1, 1]: Models.part(body, Models.sphere(0.1), bone, Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z))

	head = Models.node("Head")
	head.position = Vector3(0, 0.78, -0.04)
	body.add_child(head)
	Models.part(head, Models.sphere(0.22), bone)
	jaw = Models.part(head, Models.box(0.24, 0.08, 0.2), bone, Vector3(0, -0.2, -0.05), Vector3.ZERO, "Jaw")
	var socket := StandardMaterial3D.new()       # unlit, or the eyes turn it red
	socket.albedo_color = Color.BLACK
	socket.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for s in [-1, 1]:
		Models.part(head, Models.sphere(0.068), socket, Vector3(0.085 * s, 0.02, -0.175))
		Models.part(head, Models.sphere(0.026), Models.mat(Color("#ff2010"), 4), Vector3(0.085 * s, 0.02, -0.225), Vector3.ZERO, "Eye")
	_cloak_mat = StandardMaterial3D.new()
	_cloak_mat.albedo_color = Color("#7a0a14")
	_cloak_mat.roughness = 0.9
	_cloak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	Models.part(head, _hood(), _cloak_mat)

	var cloth := MeshInstance3D.new()
	cloth.mesh = _cloak
	cloth.name = "Cloak"
	body.add_child(cloth)
	for i in COLUMNS:
		_hem.append(Spring.new(Vector3.ZERO, 55.0 + 14.0 * (i % 3), 8.0))
		_mid.append(Spring.new(Vector3.ZERO, 130.0, 14.0))
	for s in 2:
		_thighs.append(Models.part(self, Models.capsule(0.065, LEG + 0.08), robe))
		_shins.append(Models.part(self, Models.capsule(0.05, LEG + 0.06), bone))
		_boots.append(Models.part(self, Models.box(0.12, 0.09, 0.26), boot))
		_uppers.append(Models.part(self, Models.capsule(0.065, ARM + 0.06), robe))
		_fores.append(Models.part(self, Models.capsule(0.045, ARM + 0.04), bone))
		_palms.append(Models.part(self, Models.sphere(0.075), bone))
	palm_glow = Models.part(self, Models.sphere(0.13), Models.mat(Color(1.0, 0.25, 1.0, 0.55), 4))
	palm_glow.visible = false


# A hood open at the front, drawn back to a drooping point.
static func _hood() -> ArrayMesh:
	var rows := [[-0.24, 0.27, 0.02], [0.0, 0.29, 0.02], [0.17, 0.23, 0.04], [0.29, 0.12, 0.1], [0.3, 0.0, 0.27]]   # [height, radius, how far back]
	var tris := PackedVector3Array()
	for r in rows.size() - 1:
		for i in 10:
			var quad := []
			for o in [[0, 0], [0, 1], [1, 1], [1, 0]]:
				var row: Array = rows[r + o[0]]
				var a := (float(i + o[1]) / 10 * 2 - 1) * 2.35
				quad.append(Vector3(sin(a) * row[1], row[0], cos(a) * row[1] + row[2]))
			tris.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])
	var m := ArrayMesh.new()
	_facets(m, tris, null)
	return m


# Flat-shaded triangles into a mesh.
static func _facets(m: ArrayMesh, tris: PackedVector3Array, material: Material) -> void:
	var normals := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		var n := (tris[i + 2] - tris[i]).cross(tris[i + 1] - tris[i]).normalized()
		for j in 3: normals.append(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	arrays[Mesh.ARRAY_NORMAL] = normals
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material: m.surface_set_material(0, material)


# --- things that happen ---

func summoned() -> void:
	_rise = 0.7
	_gape = 0.6

# Thrown back along `dir` (world space).
func flinch(dir: Vector3) -> void:
	var d: Vector3 = player.global_transform.basis.inverse() * Vector3(dir.x, 0, dir.z).normalized()
	_flinch.vel += Vector3(d.z, 0, -d.x) * 5.5
	_gape = maxf(_gape, 0.35)

func cast(big: bool) -> void:
	_cast = 0.55 if big else 0.28
	_cast_big = big
	_gape = maxf(_gape, 0.25)

func draw_weapon() -> void:
	_draw = 0.22

func swap_hands(new_hand: int) -> void:
	_swap = -2.0 * player.HAND_X * new_hand
	_off_hand.at.x = -_off_hand.at.x

func gulp() -> void:                 # a soul goes down
	head.scale = Vector3.ONE * 1.25
	_gape = maxf(_gape, 0.3)


# --- the pose ---

func update(dt: float) -> void:
	_t += dt
	var inv: Basis = player.global_transform.basis.inverse()
	var vel: Vector3 = inv * player.velocity
	var flat := Vector3(vel.x, 0, vel.z)
	var speed := flat.length()
	var dashing: bool = player.dash_left > 0
	var dying: float = clampf(1.0 - player.world.dying / 2.5, 0, 1) if player.world.dying > 0 else 0.0
	var on_floor: bool = player.is_on_floor()

	# landing bends the knees, the more the harder the fall; taking off stretches them
	if on_floor and not _was_floor: _squat.vel += clampf(_fall * 0.42, 0.6, 4.0)
	if not on_floor and _was_floor and vel.y > 2: _squat.vel -= 1.4
	_fall = maxf(_fall, -vel.y) if not on_floor else 0.0
	_was_floor = on_floor
	_air = move_toward(_air, 0.0 if on_floor else 1.0, dt * 9)
	_walk = move_toward(_walk, 1.0 if speed > 0.5 and on_floor else 0.0, dt * 7)

	# the stride is as long as the foot's time on the floor at this speed, so feet do not slide
	var run := clampf(speed / RUN, 0, 1.15)
	var reach := lerpf(0.14, 0.34, minf(run, 1))
	var planted := lerpf(0.62, 0.36, minf(run, 1))
	_phase = fposmod(_phase + minf(speed, 9.0) * dt * planted / (2 * reach), 1)
	var bounce := absf(sin(_phase * TAU)) * 0.05 * run * _walk

	# hips and torso
	var lean := Vector3(vel.z, 0, -vel.x) / RUN * (0.2 if not dashing else 0.27)
	lean.x -= 0.07 * absf(player.swing_vel) / 16 + 0.04 + 0.45 * dying
	lean.x += 0.1 * _air * signf(vel.y)
	lean.z += clampf(player.turn_vel * 0.02, -0.12, 0.12)
	_lean.step(lean, dt)
	_flinch.step(Vector3.ZERO, dt)
	_squat.step(0.12 * dying + (0.1 if dashing else 0.0), dt)
	var both: bool = player.weapon_kind >= 3       # the far shoulder comes round to hold the haft
	_twist.step(clampf(player.swing * 0.38 + player.swing_vel * 0.02, -0.95, 0.95) - (0.3 * player.hand if both else 0.0), dt)
	var shake := Vector3(sin(_t * 47), sin(_t * 39 + 1), sin(_t * 53 + 2)) * 0.05 * dying
	var breath := sin(_t * 2.1) * (1.0 - 0.6 * _walk)
	var hip := Vector3(sin(_phase * TAU) * 0.025 * _walk, HIP_Y - 0.02 - 0.06 * run * _walk + bounce - clampf(_squat.at, -0.06, 0.34) + breath * 0.008, 0)
	body.position = hip + shake * 0.4
	body.rotation = Vector3(_lean.at.x + _flinch.at.x, _twist.at + sin(_phase * TAU) * 0.1 * _walk * run, _lean.at.z + _flinch.at.z) + shake

	_pose_head(dt, dying, breath)
	_pose_legs(flat / speed if speed > 0.1 else Vector3.FORWARD, hip, reach, planted, vel.y, dying)
	_pose_weapon(dt)
	_pose_arms(dt, run, dying)
	_pose_cloak(dt, vel, run)

	# summoned: rises out of the floor, overshooting a little
	if _rise > 0:
		_rise = maxf(0, _rise - dt)
		var k := 1.0 - _rise / 0.7
		var grown := 1.0 - pow(1.0 - k, 3) * cos(k * 7)
		scale = Vector3(lerpf(0.4, 1, k), maxf(0.05, grown), lerpf(0.4, 1, k))
	else: scale = Vector3.ONE


# The head looks where the camera looks, and turns to the nearest enemy ahead.
func _pose_head(dt: float, dying: float, breath: float) -> void:
	var want := Vector2(player.world.cam_pitch.rotation.x * 0.45 + 0.12, 0) if player.world.cam_pitch else Vector2.ZERO
	var nearest := 9.0
	for en in player.world.enemies:
		if not is_instance_valid(en) or not en.visible: continue
		var to: Vector3 = player.to_local(en.global_position)
		var yaw := atan2(-to.x, -to.z)
		if to.length() < nearest and absf(yaw) < 1.5:
			nearest = to.length()
			want.y = clampf(yaw, -0.75, 0.75)
	_look.step(want, dt)
	_gape = maxf(0, _gape - dt)
	head.rotation = Vector3(_look.at.x - _lean.at.x * 0.7 - 0.5 * dying, _look.at.y - _twist.at * 0.8, sin(_t * 1.3) * 0.03 + sin(_t * 31) * 0.12 * dying)
	head.scale = head.scale.lerp(Vector3.ONE, minf(1, dt * 6))
	var open := clampf(_gape * 4, 0, 1)
	if dying > 0: open = 0.6 + 0.4 * sin(_t * 23)
	jaw.position.y = -0.2 - 0.07 * open - 0.004 * breath
	jaw.rotation.x = -0.3 * open


func _pose_legs(along: Vector3, hip: Vector3, reach: float, planted: float, rise: float, dying: float) -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var p := fposmod(_phase + 0.5 * i, 1)
		var stand := Vector3(0.12 * side, 0.05, 0.05 * side)
		var step := Vector3(0.09 * side, 0.05, 0)
		if p < planted: step += along * reach * (1 - 2 * p / planted)
		else:
			var q := (p - planted) / (1 - planted)
			step += along * reach * (2 * smoothstep(0, 1, q) - 1)
			step.y += sin(q * PI) * lerpf(0.08, 0.24, reach / 0.34)
		var foot := stand.lerp(step, _walk)
		# in the air: knees up on the way up, reaching for the floor on the way down
		var tuck := clampf(0.5 + rise * 0.1, 0, 1)
		var air := Vector3(0.11 * side, lerpf(0.1, 0.34, tuck), -0.14 * side * tuck + 0.06)
		foot = foot.lerp(air, _air)
		if dying > 0: foot.x += 0.05 * side
		var top := hip + Vector3(0.1 * side, -0.04, 0).rotated(Vector3.UP, body.rotation.y * 0.3)
		var knee := _joint(top, foot, LEG, Vector3(0.15 * side, 0, -1))
		feet[i] = knee[1]
		_bone(_thighs[i], top, knee[0])
		_bone(_shins[i], knee[0], knee[1])
		_boots[i].position = knee[1] + Vector3(0, 0.0, -0.05)
		_boots[i].rotation.x = -clampf((feet[i].y - 0.05) * 2.2, 0, 0.7)       # toes hang while lifted


# The weapon as it looks, hung from the pivot that does the hitting: it arcs round the shoulder,
# turns its edge into the swing, comes up when drawn and crosses over when it changes hands.
func _pose_weapon(dt: float) -> void:
	var w: Node3D = player.weapon_node
	if w == null: return
	_draw = maxf(0, _draw - dt)
	_swap = lerpf(_swap, 0, minf(1, dt * 16))
	if player.swing_vel > 2: _roll = lerp_angle(_roll, 0, minf(1, dt * 14))
	elif player.swing_vel < -2: _roll = lerp_angle(_roll, PI, minf(1, dt * 14))
	var dir := Vector3.FORWARD.rotated(Vector3.UP, player.swing)
	var arc := (dir - Vector3.FORWARD) * 0.13 + Vector3(_swap - (0.12 * player.hand if player.weapon_kind >= 3 else 0.0), -0.25 * _draw / 0.22, 0)
	if absf(_swap) > 0.02: arc.z -= 0.2 * sin(PI * absf(_swap) / (2 * player.HAND_X))
	w.position = arc.rotated(Vector3.UP, -player.swing)
	w.rotation = Vector3(-1.1 * _draw / 0.22, 0, _roll)


func _pose_arms(dt: float, run: float, dying: float) -> void:
	_cast = maxf(0, _cast - dt)
	var main: int = 1 if player.hand > 0 else 0
	var side := 1.0 if main == 1 else -1.0
	var pivot: Transform3D = player.weapon_pivot.transform
	var grip: Vector3 = pivot * (player.weapon_node.position if player.weapon_node else Vector3.ZERO)
	# the free hand swings with the stride, out for balance in a blow or a jump, up to cast
	var free := Vector3(-0.36 * side, 0.84, -0.08 + sin(_phase * TAU + (PI if side > 0 else 0.0)) * 0.22 * run * _walk)
	var out := clampf(absf(player.swing_vel) / 16 * 0.8 + _air * 0.8, 0, 1)
	free = free.lerp(Vector3(-0.62 * side, 1.12, 0.12), out)
	if dying > 0: free = Vector3(-0.2 * side + sin(_t * 17) * 0.12, 1.15 + sin(_t * 21) * 0.15, -0.35)
	var casting := _cast > 0
	if casting: free = Vector3(-0.34 * side, 1.75, -0.2) if _cast_big else Vector3(-0.16 * side, 1.28, -0.6)
	elif player.weapon_kind >= 3 and out < 0.9 and dying <= 0:
		# the axe and the hammer are held in both hands while the second one can reach
		var haft: Vector3 = pivot * (player.weapon_node.transform * Vector3(0, 0, -0.16))
		var far := haft.distance_to(body.transform * Vector3(-SHOULDER.x * side, SHOULDER.y, SHOULDER.z))
		free = free.lerp(haft, 1.0 - smoothstep(ARM * 1.7, ARM * 2.1, far))
	_off_hand.k = 420.0 if casting else 170.0
	_off_hand.c = 34.0 if casting else 20.0
	_off_hand.step(free, dt)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var shoulder: Vector3 = body.transform * Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
		var elbow := _joint(shoulder, grip if i == main else _off_hand.at, ARM, Vector3(0.7 * s, -1, 0.5))
		hands[i] = elbow[1]
		_bone(_uppers[i], shoulder, elbow[0])
		_bone(_fores[i], elbow[0], elbow[1])
		_palms[i].position = elbow[1]
	palm_glow.visible = casting
	if casting:
		palm_glow.position = hands[1 - main] + Vector3(0, 0.05, -0.08)
		palm_glow.scale = Vector3.ONE * (0.8 + 0.3 * sin(_t * 40))


# The cloak: columns of cloth hanging from the shoulders, dragged by the air, spread by turning
# and falling. The middle follows quickly and the hem late, which makes the waves.
func _pose_cloak(dt: float, vel: Vector3, run: float) -> void:
	var drag := Vector3(-vel.x, 0, -vel.z) * 0.055
	drag = drag.limit_length(0.7)
	var flare := clampf(-vel.y * 0.05, -0.05, 0.4) + 0.12 * absf(player.swing_vel) / 16
	var spin := clampf(player.turn_vel, -9, 9)
	var grid := []
	for i in COLUMNS:
		var a := (float(i) / (COLUMNS - 1) * 2 - 1) * CLOAK_ARC
		var u := Vector3(sin(a), 0, cos(a))
		var across := Vector3(u.z, 0, -u.x)
		var ripple := sin(_t * (2.0 + 9 * run) + i * 1.1) * (0.018 + 0.05 * run)
		var want := drag + u * (flare + ripple) - across * spin * 0.035
		var mid: Vector3 = _mid[i].step(want * 0.5, dt)
		var hem: Vector3 = _hem[i].step(want, dt)
		# never inwards past the legs
		mid += u * maxf(0, -0.05 - mid.dot(u))
		hem += u * maxf(0, -0.08 - hem.dot(u))
		var column := PackedVector3Array()
		for r in CLOAK_ROWS.size():
			var row: Array = CLOAK_ROWS[r]
			var p: Vector3 = u * row[1] * Vector3(1.15, 1, 0.85) + Vector3(0, row[0], 0.03)
			var d: Vector3 = [Vector3.ZERO, Vector3.ZERO, mid * 0.4, (mid + hem) * 0.5, hem][r]
			p += d
			p.y += d.length_squared() * 0.55                      # cloth does not stretch: out means up
			if r == 4 and i % 2 == 1: p.y += 0.07                 # a ragged hem
			column.append(p)
		grid.append(column)
	var tris := PackedVector3Array()
	for i in COLUMNS - 1:
		for r in CLOAK_ROWS.size() - 1:
			var a: Vector3 = grid[i][r]
			var b: Vector3 = grid[i + 1][r]
			var c: Vector3 = grid[i + 1][r + 1]
			var d: Vector3 = grid[i][r + 1]
			tris.append_array([a, c, b, a, d, c])
	_facets(_cloak, tris, _cloak_mat)


# Two bones of length `l` from `from` towards `to`, bending towards `bend`: [joint, end].
static func _joint(from: Vector3, to: Vector3, l: float, bend: Vector3) -> Array:
	var d := to - from
	var far := clampf(d.length(), 0.05, 2 * l - 0.005)
	var dir := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var side := bend - dir * bend.dot(dir)
	side = side.normalized() if side.length() > 0.001 else Vector3.FORWARD
	return [from + dir * far / 2 + side * sqrt(maxf(0, l * l - far * far / 4)), from + dir * far]


static func _bone(m: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	m.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) / 2)
