# What every animated body shares: springs, limbs solved to reach a point, flat-shaded cloth, and
# legs that walk. skull_rig.gd builds the player on it and enemy_rig.gd the guards and wizards.
class_name Rig
extends Node3D

const HIP_Y := 0.74
const LEG := 0.36                   # thigh and shin, each
const ARM := 0.36                   # upper arm and forearm, each
const RUN := 6.5                    # the speed the full stride is made for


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


var body: Node3D                     # hips up: leans and twists
var head: Node3D
var feet := [Vector3.ZERO, Vector3.ZERO]        # left, right, in the rig's space
var hands := [Vector3.ZERO, Vector3.ZERO]

var _t := 0.0
var _phase := 0.0                    # 0..1, one step of each leg
var _walk := 0.0                     # 0 standing .. 1 walking
var _air := 0.0                      # 0 on the floor .. 1 in the air
var _run := 0.0                      # speed as a share of RUN
var _reach := 0.14                   # half a step
var _planted := 0.62                 # the share of a step each foot spends on the floor
var _thighs: Array[MeshInstance3D] = []
var _shins: Array[MeshInstance3D] = []
var _boots: Array[MeshInstance3D] = []
var _uppers: Array[MeshInstance3D] = []
var _fores: Array[MeshInstance3D] = []
var _palms: Array[MeshInstance3D] = []


func add_limbs(thigh: Material, shin: Material, boot: Material, sleeve: Material, fore: Material, palm: Material) -> void:
	for s in 2:
		_thighs.append(Models.part(self, Models.capsule(0.065, LEG + 0.08), thigh))
		_shins.append(Models.part(self, Models.capsule(0.05, LEG + 0.06), shin))
		_boots.append(Models.part(self, Models.box(0.12, 0.09, 0.26), boot))
		_uppers.append(Models.part(self, Models.capsule(0.065, ARM + 0.06), sleeve))
		_fores.append(Models.part(self, Models.capsule(0.045, ARM + 0.04), fore))
		_palms.append(Models.part(self, Models.sphere(0.075), palm))


# The stride is as long as the foot's time on the floor at this speed, so feet do not slide.
func step_gait(dt: float, speed: float, walking: bool, on_floor: bool) -> void:
	_t += dt
	_air = move_toward(_air, 0.0 if on_floor else 1.0, dt * 9)
	_walk = move_toward(_walk, 1.0 if walking else 0.0, dt * 7)
	_run = clampf(speed / RUN, 0, 1.15)
	_reach = lerpf(0.14, 0.34, minf(_run, 1))
	_planted = lerpf(0.62, 0.36, minf(_run, 1))
	_phase = fposmod(_phase + minf(speed, 9.0) * dt * _planted / (2 * _reach), 1)


func pose_legs(along: Vector3, hip: Vector3, rise: float, spread := 0.0) -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var p := fposmod(_phase + 0.5 * i, 1)
		var stand := Vector3(0.12 * side, 0.05, 0.05 * side)
		var step := Vector3(0.09 * side, 0.05, 0)
		if p < _planted: step += along * _reach * (1 - 2 * p / _planted)
		else:
			var q := (p - _planted) / (1 - _planted)
			step += along * _reach * (2 * smoothstep(0, 1, q) - 1)
			step.y += sin(q * PI) * lerpf(0.08, 0.24, _reach / 0.34)
		var foot := stand.lerp(step, _walk)
		# in the air: knees up on the way up, reaching for the floor on the way down
		var tuck := clampf(0.5 + rise * 0.1, 0, 1)
		foot = foot.lerp(Vector3(0.11 * side, lerpf(0.1, 0.34, tuck), -0.14 * side * tuck + 0.06), _air)
		foot += Vector3(side, 0, side) * spread
		var top := hip + Vector3(0.1 * side, -0.04, 0).rotated(Vector3.UP, body.rotation.y * 0.3)
		var knee := joint(top, foot, LEG, Vector3(0.15 * side, 0, -1))
		feet[i] = knee[1]
		bone(_thighs[i], top, knee[0])
		bone(_shins[i], knee[0], knee[1])
		_boots[i].position = knee[1] + Vector3(0, 0, -0.05)
		_boots[i].rotation.x = -clampf((feet[i].y - 0.05) * 2.2, 0, 0.7)       # toes hang while lifted


# Arm i (0 left, 1 right) from its shoulder to where its hand should be.
func pose_arm(i: int, shoulder_at: Vector3, to: Vector3) -> void:
	var s := -1.0 if i == 0 else 1.0
	var shoulder: Vector3 = body.transform * (shoulder_at * Vector3(s, 1, 1))
	var elbow := joint(shoulder, to, ARM, Vector3(0.7 * s, -1, 0.5))
	hands[i] = elbow[1]
	bone(_uppers[i], shoulder, elbow[0])
	bone(_fores[i], elbow[0], elbow[1])
	_palms[i].position = elbow[1]


# Two bones of length `l` from `from` towards `to`, bending towards `bend`: [joint, end].
static func joint(from: Vector3, to: Vector3, l: float, bend: Vector3) -> Array:
	var d := to - from
	var far := clampf(d.length(), 0.05, 2 * l - 0.005)
	var dir := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var side := bend - dir * bend.dot(dir)
	side = side.normalized() if side.length() > 0.001 else Vector3.FORWARD
	return [from + dir * far / 2 + side * sqrt(maxf(0, l * l - far * far / 4)), from + dir * far]


# Lay a mesh that stands along Y between two points; `stretch` also scales one of height 1 to fit.
static func bone(m: Node3D, a: Vector3, b: Vector3, stretch := false) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	m.transform = Transform3D(Basis(x, y * (a.distance_to(b) if stretch else 1.0), x.cross(y)), (a + b) / 2)


# Flat-shaded triangles into a mesh, replacing what it had unless `clear` is false.
static func facets(m: ArrayMesh, tris: PackedVector3Array, material: Material, clear := true) -> void:
	var normals := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		var n := (tris[i + 2] - tris[i]).cross(tris[i + 1] - tris[i]).normalized()
		for j in 3: normals.append(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	arrays[Mesh.ARRAY_NORMAL] = normals
	if clear: m.clear_surfaces()
	if tris.is_empty(): return
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material: m.surface_set_material(m.get_surface_count() - 1, material)


static func cloth(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
