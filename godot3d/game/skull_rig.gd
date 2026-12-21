# The skull's body: a crowned skeleton king in a long coat, a fur mantle and a gold-trimmed cape
# (or, in the 1995 look, a skeleton in a red hooded cloak), posed every tick from what the player is doing (walking, jumping, dashing, swinging, casting,
# reeling, dying). No keyframes: legs and arms are solved to reach where the feet and hands should
# be, and springs carry the rest, the cape and the hair streaming from under the crown included.
#
# It only follows. The blade that hits things is the player's weapon_pivot, which the weapon arm
# reaches for; nothing here changes the rules.
class_name SkullRig
extends Rig

const SHOULDER := Vector3(0.25, 0.54, 0.02)     # from the hips
const COLUMNS := 17                 # of the cloak, round the back from one arm to the other
const CLOAK_ARC := 2.05             # radians to each side of straight behind
const CLOAK_ROWS := [[0.70, 0.13], [0.61, 0.29], [0.30, 0.31], [-0.05, 0.37], [-0.38, 0.46]]   # [height from the hips, radius]
const TRIM := 0.8                   # the gold hem starts this far down the cloak's last row
const HAIR := 5                     # strands streaming back from under the crown


var player                           # Player
var jaw: MeshInstance3D
var palm_glow: MeshInstance3D
var _cloak := ArrayMesh.new()
var _cloak_mat: StandardMaterial3D
var _trim_mat: StandardMaterial3D
var _hair := ArrayMesh.new()
var _hair_mat: StandardMaterial3D
var _hair_tips: Array[Spring] = []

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
var _king := true                    # which look it was built in

func _init() -> void:
	name = "Skull"
	_king = Models.king
	if _king: _build_king()
	else: _build_classic()


func _build_king() -> void:
	var bone := Models.mat(Color("#d6cfba"), 0, 0.7)
	var coat := Models.mat(Color("#2c2c34"), 0, 0.9)
	var dark := Models.mat(Color("#1c1c22"), 0, 0.85)
	var boot := Models.mat(Color("#141418"), 0, 0.8)
	var leather := Models.mat(Color("#2e241e"), 0, 0.8)
	var gold := Models.mat(Color("#d8a838"), 0, 0.35, 0.7)
	body = Models.node("Body")
	add_child(body)
	Models.part(body, Models.cyl(0.17, 0.2, 0.26, 8), coat, Vector3(0, 0.02, 0))             # hips
	Models.part(body, Models.cyl(0.2, 0.15, 0.4, 8), coat, Vector3(0, 0.35, 0))              # chest
	for i in 3: Models.part(body, Models.sphere(0.025), dark, Vector3(0, 0.36 - i * 0.09, -0.19 + i * 0.006))   # buttons
	Models.part(body, Models.cyl(0.205, 0.205, 0.06, 8), leather, Vector3(0, 0.13, 0))       # belt
	Models.part(body, Models.box(0.09, 0.08, 0.03), gold, Vector3(0, 0.13, -0.205))          # buckle
	Models.part(body, Models.cyl(0.05, 0.05, 0.16, 6), bone, Vector3(0, 0.61, 0))            # neck
	for s in [-1, 1]: Models.part(body, Models.sphere(0.1), coat, Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z))
	# a short cape over the shoulders, hemmed in gold, under the fur; a medallion on a chain
	Models.part(body, Models.cyl(0.29, 0.37, 0.17, 12), dark, Vector3(0, 0.44, 0.01), Vector3.ZERO, "Capelet")
	Models.part(body, Models.cyl(0.372, 0.378, 0.035, 12), gold, Vector3(0, 0.36, 0.01))
	Models.part(body, Models.cyl(0.05, 0.05, 0.02, 10), gold, Vector3(0, 0.385, -0.36), Vector3(PI / 2 - 0.35, 0, 0), "Medallion")
	# a high collar behind the neck, edged in gold
	Models.part(body, Models.box(0.32, 0.22, 0.03), dark, Vector3(0, 0.76, 0.14), Vector3(-0.3, 0, 0), "Collar")
	Models.part(body, Models.box(0.33, 0.025, 0.04), gold, Vector3(0, 0.87, 0.175), Vector3(-0.3, 0, 0))
	Models.part(body, _mantle(), cloth(Color("#cfcbc4")), Vector3.ZERO, Vector3.ZERO, "Mantle")

	head = Models.node("Head")
	head.position = Vector3(0, 0.78, -0.04)
	body.add_child(head)
	Models.part(head, Models.sphere(0.22), bone).scale = Vector3(0.95, 1.05, 1.08)     # the cranium, long
	Models.part(head, Models.box(0.25, 0.03, 0.05), bone, Vector3(0, 0.08, -0.18), Vector3(0.25, 0, 0))    # brow
	Models.part(head, Models.box(0.2, 0.07, 0.09), bone, Vector3(0, -0.12, -0.14))                          # upper jaw
	for s in [-1, 1]: Models.part(head, Models.box(0.06, 0.05, 0.12), bone, Vector3(0.12 * s, -0.06, -0.14), Vector3(0, 0.3 * s, 0))   # cheekbones
	jaw = Models.part(head, Models.box(0.24, 0.08, 0.2), bone, Vector3(0, -0.2, -0.05), Vector3.ZERO, "Jaw")
	var socket := StandardMaterial3D.new()       # unlit, or the eye's light greys it
	socket.albedo_color = Color.BLACK
	socket.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for s in [-1, 1]: Models.part(head, Models.sphere(0.068), socket, Vector3(0.085 * s, 0.02, -0.175))
	Models.part(head, Models.box(0.045, 0.045, 0.03), socket, Vector3(0, -0.065, -0.21), Vector3(0, 0, PI / 4))   # nose
	for i in 6:
		var x := (i - 2.5) * 0.029
		Models.part(head, Models.box(0.025, 0.045, 0.02), bone, Vector3(x, -0.165, -0.185))      # upper teeth
		Models.part(jaw, Models.box(0.025, 0.04, 0.02), bone, Vector3(x, 0.05, -0.135))          # lower teeth
	Models.part(head, Models.box(0.17, 0.05, 0.02), socket, Vector3(0, -0.175, -0.175))         # the dark behind them
	Models.part(head, Models.sphere(0.032), Models.mat(Color("#fff6dc"), 3), Vector3(0.085, 0.02, -0.222), Vector3.ZERO, "Eye")   # one eye, the other socket empty
	Models.part(head, _crown(), gold, Vector3(0, 0, 0), Vector3(-0.12, 0, 0.14), "Crown")
	_hair_mat = Rig.cloth(Color("#dcd8d0"))
	_hair_mat.emission_enabled = true
	_hair_mat.emission = Color("#9aa4b8")
	_hair_mat.emission_energy_multiplier = 0.3
	Models.part(head, _hair, null, Vector3.ZERO, Vector3.ZERO, "Hair")
	for i in HAIR: _hair_tips.append(Spring.new(Vector3.ZERO, 40.0 + 9.0 * (i % 3), 6.0))

	_cloak_mat = cloth(Color("#2a2a32"))
	_trim_mat = cloth(Color("#d8a838"))
	_trim_mat.metallic = 0.6
	_trim_mat.roughness = 0.4
	Models.part(body, _cloak, null, Vector3.ZERO, Vector3.ZERO, "Cloak")
	for i in COLUMNS:
		_hem.append(Spring.new(Vector3.ZERO, 55.0 + 14.0 * (i % 3), 8.0))
		_mid.append(Spring.new(Vector3.ZERO, 130.0, 14.0))
	add_limbs(coat, coat, boot, coat, coat, bone)
	for s in 2:
		# the coat's skirt hangs over each thigh to below the knee; gold cuffs at the wrists
		Models.part(_thighs[s], Models.cyl(0.14, 0.1, 0.5, 6), coat, Vector3(0, 0.06, 0))
		Models.part(_fores[s], Models.cyl(0.068, 0.058, 0.1, 8), gold, Vector3(0, 0.13, 0))
	palm_glow = Models.part(self, Models.sphere(0.13), Models.mat(Color(1.0, 0.25, 1.0, 0.55), 4))
	palm_glow.visible = false


# A crown with a jagged rim, sitting low on the skull.
static func _crown() -> ArrayMesh:
	const N := 14
	var tris := PackedVector3Array()
	for i in N:
		var a0 := float(i) / N * TAU
		var a1 := float(i + 1) / N * TAU
		var am := (a0 + a1) / 2
		var lo0 := Vector3(sin(a0) * 0.205, 0.07, cos(a0) * 0.205)
		var lo1 := Vector3(sin(a1) * 0.205, 0.07, cos(a1) * 0.205)
		var hi0 := Vector3(sin(a0) * 0.215, 0.16, cos(a0) * 0.215)
		var hi1 := Vector3(sin(a1) * 0.215, 0.16, cos(a1) * 0.215)
		tris.append_array([lo0, hi1, hi0, lo0, lo1, hi1])          # the band
		var tall := 0.1 if i % 2 == 0 else 0.05                     # points, tall and short
		if absf(angle_difference(am, PI)) < 0.3: tall = 0.13        # the front one tallest
		var tip := Vector3(sin(am) * 0.235, 0.16 + tall, cos(am) * 0.235)
		tris.append_array([hi0, hi1, tip])
	var m := ArrayMesh.new()
	facets(m, tris, null)
	return m


# A ruff of fur round the shoulders: high at the neck, bulging, a ragged lower edge.
static func _mantle() -> ArrayMesh:
	const N := 24
	var rows := [[0.65, 0.13, 0.04], [0.59, 0.27, 0.02], [0.45, 0.36, 0.0]]     # [height, radius, back]
	var tris := PackedVector3Array()
	for i in N:
		for r in rows.size() - 1:
			var ring := []
			for o in [[0, 0], [0, 1], [1, 1], [1, 0]]:
				var row: Array = rows[r + o[0]]
				var j: int = i + o[1]
				var a := float(j) / N * TAU
				var y: float = row[0]
				var rad: float = row[1]
				if r + o[0] == rows.size() - 1:                     # tufts, longest over the shoulders
					var shoulder := absf(sin(a))
					var shag := fposmod(sin(j * 12.9898) * 43758.5453, 1.0)     # fixed, but uneven
					y -= (0.03 + 0.06 * shoulder + 0.05 * shag) if j % 2 == 0 else 0.02 * shag
					rad += (0.02 + 0.05 * shoulder + 0.03 * shag) if j % 2 == 0 else 0.0
				ring.append(Vector3(sin(a) * rad, y, cos(a) * rad + row[2]))
			tris.append_array([ring[0], ring[1], ring[2], ring[0], ring[2], ring[3]])
	var m := ArrayMesh.new()
	facets(m, tris, null)
	return m


# The 1995 look: a skeleton with red eyes in a red hooded cloak, a gold belt.
func _build_classic() -> void:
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
	_cloak_mat = cloth(Color("#7a0a14"))
	Models.part(head, _hood(), _cloak_mat)

	Models.part(body, _cloak, null, Vector3.ZERO, Vector3.ZERO, "Cloak")
	for i in COLUMNS:
		_hem.append(Spring.new(Vector3.ZERO, 55.0 + 14.0 * (i % 3), 8.0))
		_mid.append(Spring.new(Vector3.ZERO, 130.0, 14.0))
	add_limbs(robe, bone, boot, robe, bone, bone)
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
	facets(m, tris, null)
	return m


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
	step_gait(dt, speed, speed > 0.5 and on_floor, on_floor)
	var run := _run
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
	if _king: _pose_hair(dt, vel)
	pose_legs(flat / speed if speed > 0.1 else Vector3.FORWARD, hip, vel.y, 0.05 if dying > 0 else 0.0)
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
	for i in 2: pose_arm(i, SHOULDER, grip if i == main else _off_hand.at)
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
			if r == 4 and i % 2 == 1: p.y += 0.025 if _king else 0.07     # the king's hem rises and falls a little, the old cloak's is ragged
			column.append(p)
		grid.append(column)
	# the king's cloak: the last row splits where the gold hem begins
	var last := CLOAK_ROWS.size() - 1 if _king else CLOAK_ROWS.size() - 2
	for i in (COLUMNS if _king else 0):
		var column: PackedVector3Array = grid[i]
		column.insert(last, column[last - 1].lerp(column[last], TRIM))
		grid[i] = column
	var tris := PackedVector3Array()
	var trim := PackedVector3Array()
	for i in COLUMNS - 1:
		for r in last + 1:
			var a: Vector3 = grid[i][r]
			var b: Vector3 = grid[i + 1][r]
			var c: Vector3 = grid[i + 1][r + 1]
			var d: Vector3 = grid[i][r + 1]
			(trim if _king and r == last else tris).append_array([a, c, b, a, d, c])
	facets(_cloak, tris, _cloak_mat)
	if _king: facets(_cloak, trim, _trim_mat, false)


# The hair: strands from under the back of the crown, blown out to one side, waving in a wind of their
# own and dragged by running and falling. The tips lag on springs, so turns whip them round.
func _pose_hair(dt: float, vel: Vector3) -> void:
	var into := (body.transform.basis * head.transform.basis).orthonormalized().inverse()
	var drag: Vector3 = into * (Vector3(-vel.x, -vel.y * 0.6, -vel.z) * 0.07).limit_length(0.45)
	var tris := PackedVector3Array()
	for i in HAIR:
		var a := (float(i) / (HAIR - 1) * 2 - 1) * 0.8 + 0.35          # mostly from one side
		var root := Vector3(sin(a) * 0.19, 0.05 + 0.03 * ((i * 2) % 3), cos(a) * 0.19)
		var dir := Vector3(0.7 + sin(a) * 0.3, -0.25 - 0.1 * (i % 2), 0.8).normalized()    # blown to the side, as in a wind
		var length := 0.5 + 0.1 * ((i * 5) % 3) + 0.15 * _run
		var tip: Vector3 = _hair_tips[i].step(drag, dt)
		var across := dir.cross(Vector3.UP).normalized()
		var up := across.cross(dir)
		var prev := root
		for k in range(1, 6):
			var f := k / 5.0
			var wave := sin(_t * (3.0 + 5.0 * _run) - k * 1.1 + i * 1.7) * (0.035 + 0.03 * _run) * f
			var p := root + dir * length * f + tip * f * f + (up * wave + across * wave * 0.5)
			p.y += tip.length_squared() * f * 0.6                      # out means up
			var w0 := 0.018 * (1.2 - (k - 1) / 5.0)
			var w1 := 0.018 * (1.2 - f)
			for side in [across, up]:                                   # crossed ribbons: seen from any side
				var q0: Vector3 = prev - side * w0
				var q1: Vector3 = prev + side * w0
				var q2: Vector3 = p + side * w1
				var q3: Vector3 = p - side * w1
				tris.append_array([q0, q1, q2, q0, q2, q3])
			prev = p
	facets(_hair, tris, _hair_mat)
