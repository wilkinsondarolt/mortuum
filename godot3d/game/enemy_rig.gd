# The bodies of the spearmen, crossbowmen and magicians, posed every tick from what the enemy is
# doing. Like the skull's, it only follows: enemy.gd holds the rules and never looks here.
#
# Each kind carries one thing (spear, crossbow, staff) whose place is the heart of every pose; the
# hands reach for it. When the enemy dies the body is cut loose: it topples, lies there, and sinks.
class_name EnemyRig
extends Rig

const SHOULDER := Vector3(0.24, 0.5, 0.0)        # from the hips
const ROBE := 14                    # columns of the wizard's robe
const LIE := 1.6                    # seconds a body lies on the floor
const SINK := 0.8

var en                              # Enemy, null once dead
var kind: String
var item: Node3D                    # spear, crossbow or staff
var orb: Node3D
var hat_tip: Node3D
var bolt: Node3D                    # lies on the crossbow while it is loaded

var _pos: Spring                    # the item's place and turn, in the rig's space
var _rot: Spring
var _free := Spring.new(Vector3(-0.36, 0.84, -0.08), 170.0, 20.0)      # the left hand
var _lean := Spring.new(Vector3.ZERO, 120.0, 15.0)
var _flinch := Spring.new(Vector3.ZERO, 95.0, 9.0)
var _twist := Spring.new(0.0, 140.0, 17.0)
var _squat := Spring.new(0.0, 170.0, 16.0)
var _look := Spring.new(0.0, 60.0, 13.0)
var _hat := Spring.new(Vector3.ZERO, 70.0, 6.0)
var _hem: Array[Spring] = []
var _robe: ArrayMesh
var _robe_mat: StandardMaterial3D
var _strings: Array[MeshInstance3D] = []
var _meshes: Array[MeshInstance3D] = []
var _limp := 0.0                    # this one's own gait, so a crowd does not march in step
var _last_stun := 0.0
var _last_state := ""
var _last_kind := 0
var _struck := 0.0                  # seconds since the spear went home, while it recovers
var _release := 0.0                 # seconds left of a shot or a spell leaving
var _reload := 0.0
var _rise := 0.45                   # seconds left of appearing
var _glowing := false
# dead
var _fall := -1.0                   # seconds since it died
var _tilt := 0.0
var _tilt_vel := 0.0
var _axis := Vector3.RIGHT
var _slide := Vector3.ZERO
var _stand := Transform3D()
var _drop := Vector3.ZERO           # the item's own way down
var _drop_vel := Vector3.ZERO

static var _hit_mat: StandardMaterial3D

const CLOTH := { spearman = [Color("#c86818"), Color("#7a3408")], crossbowman = [Color("#2f6a30"), Color("#1d4a20")],
		magician = [Color("#5a1878"), Color("#38104c")] }
const KING_CLOTH := { spearman = [Color("#8a5430"), Color("#56341e")], crossbowman = [Color("#8c2632"), Color("#56141e")],
		magician = [Color("#cdd2da"), Color("#8d94a2")] }


func _init(enemy, k: String) -> void:
	en = enemy
	kind = k
	name = "Body"
	_limp = randf()
	_phase = _limp
	var king := Models.king             # the king's winter army, as in the 2D remake, or the 1995 colours
	var skin := Models.mat(Color("#d6ad98") if king else Color("#e0a070"))
	var dark := Models.mat(Color("#141418") if king else Color("#241c20"), 0, 0.9)
	var steel := Models.mat(Color("#6c7380") if king else Color("#8a8a90"), 0, 0.4, 0.6)
	var wood := Models.mat(Color("#5c3e24") if king else Color("#6a4020"))
	var main := Models.mat((KING_CLOTH if king else CLOTH)[k][0])
	var trim := Models.mat((KING_CLOTH if king else CLOTH)[k][1])
	body = Models.node("Torso")
	add_child(body)
	Models.part(body, Models.cyl(0.19, 0.25, 0.3, 8), main, Vector3(0, -0.04, 0))             # skirt of the tunic
	Models.part(body, Models.cyl(0.24, 0.18, 0.46, 8), main, Vector3(0, 0.33, 0))
	Models.part(body, Models.cyl(0.2, 0.2, 0.07, 8), dark, Vector3(0, 0.11, 0))               # belt
	Models.part(body, Models.cyl(0.06, 0.07, 0.14, 6), skin, Vector3(0, 0.6, 0))
	head = Models.node("Head")
	head.position = Vector3(0, 0.75, -0.02)
	body.add_child(head)
	Models.part(head, Models.sphere(0.18), skin)
	Models.part(head, Models.box(0.05, 0.07, 0.06), skin, Vector3(0, -0.02, -0.18))           # nose
	for s in [-1, 1]: Models.part(head, Models.sphere(0.028), Models.mat(Color.BLACK), Vector3(0.07 * s, 0.03, -0.16))
	add_limbs(trim, dark if k != "magician" else trim, dark, main, skin, skin)
	item = Models.node("Item")
	add_child(item)
	match k:
		"spearman":
			Models.part(head, Models.cyl(0.05, 0.22, 0.2, 8), steel, Vector3(0, 0.14, 0))      # helmet
			Models.part(head, Models.cyl(0.25, 0.25, 0.03, 8), steel, Vector3(0, 0.06, 0))
			for s in [-1, 1]: Models.part(body, Models.sphere(0.12), steel, Vector3(SHOULDER.x * s, SHOULDER.y + 0.02, 0))
			Models.part(body, Models.cyl(0.245, 0.2, 0.26, 8), steel, Vector3(0, 0.4, 0))      # breastplate
			Models.part(item, Models.cyl(0.025, 0.025, 1.9), wood, Vector3(0, 0, -0.55), Vector3(PI / 2, 0, 0))
			Models.part(item, Models.cyl(0.0, 0.07, 0.3, 6), Models.mat(Color("#d0d0d8"), 0, 0.3, 0.8), Vector3(0, 0, -1.6), Vector3(-PI / 2, 0, 0))
		"crossbowman":
			Models.part(head, Models.cyl(0.0, 0.25, 0.4, 8), trim, Vector3(0, 0.16, 0.03), Vector3(0.2, 0, 0))   # hood
			Models.part(body, Models.cyl(0.2, 0.29, 0.14, 8), trim, Vector3(0, 0.52, 0))
			var quiver := Models.node("Quiver")
			quiver.position = Vector3(0.12, 0.34, 0.24)
			quiver.rotation = Vector3(0.1, 0, -0.45)
			body.add_child(quiver)
			Models.part(quiver, Models.cyl(0.07, 0.06, 0.4, 8), wood)
			for i in 3: Models.part(quiver, Models.cyl(0.012, 0.012, 0.16, 5), steel, Vector3(0.03 * (i - 1), 0.25, 0.02 * (i % 2)))
			Models.part(item, Models.box(0.07, 0.08, 0.72), wood, Vector3(0, 0, -0.1))
			for s in [-1, 1]: Models.part(item, Models.box(0.38, 0.045, 0.05), steel, Vector3(0.17 * s, 0.02, -0.39), Vector3(0, -0.35 * s, 0))
			for s in 2: _strings.append(Models.part(item, Models.cyl(0.008, 0.008, 1.0, 4), Models.mat(Color("#e8e0d0"))))
			bolt = Models.bolt()
			bolt.position = Vector3(0, 0.06, -0.2)
			bolt.scale = Vector3.ONE * 0.8
			item.add_child(bolt)
		"magician":
			Models.part(head, Models.cyl(0.3, 0.3, 0.03, 10), main, Vector3(0, 0.1, 0))        # hat
			Models.part(head, Models.cyl(0.12, 0.2, 0.3, 8), main, Vector3(0, 0.25, 0))
			hat_tip = Models.node("HatTip")
			hat_tip.position = Vector3(0, 0.39, 0)
			head.add_child(hat_tip)
			Models.part(hat_tip, Models.cyl(0.0, 0.12, 0.36, 8), main, Vector3(0, 0.17, 0))
			Models.part(head, Models.cyl(0.11, 0.0, 0.34, 6), Models.mat(Color("#d8d4e0")), Vector3(0, -0.24, -0.1), Vector3(-0.2, 0, 0))   # beard
			Models.part(item, Models.cyl(0.025, 0.03, 1.8), Models.mat(Color("#4a3020")), Vector3(0, -0.15, 0))
			orb = Models.part(item, Models.sphere(0.12), Models.mat(Models.SOUL if king else Color("#60ff90"), 4), Vector3(0, 0.82, 0), Vector3.ZERO, "Orb")
			if king: Models.part(head, Models.cyl(0.31, 0.31, 0.035, 12), Models.mat(Color("#4a6a9c")), Vector3(0, 0.12, 0))     # a soul-blue band
			_robe = ArrayMesh.new()
			_robe_mat = cloth(_robe_color())
			Models.part(body, _robe, null, Vector3.ZERO, Vector3.ZERO, "Robe")
			for m in _thighs + _shins: m.visible = false                    # the robe hides them
			for i in ROBE: _hem.append(Spring.new(Vector3.ZERO, 60.0 + 12.0 * (i % 3), 8.5))
	if king: _winter(body)
	var rest := _rest()
	_pos = Spring.new(rest[0], 150.0, 19.0)
	_rot = Spring.new(rest[1], 130.0, 17.0)
	for m in find_children("*", "MeshInstance3D", true, false): _meshes.append(m)


# The king's look: a ring of white fur at the neck and snow lying on the shoulders.
func _winter(torso: Node3D) -> void:
	var fur := Models.mat(Color("#ecEAE4"), 0, 1.0)
	var collar := TorusMesh.new()
	collar.inner_radius = 0.1; collar.outer_radius = 0.2; collar.rings = 14; collar.ring_segments = 6
	Models.part(torso, collar, fur, Vector3(0, 0.58, 0))
	var snow := Models.mat(Color("#f4f8ff"), 0, 1.0)
	for s in [-1, 1]:
		var m := Models.part(torso, Models.sphere(0.1), snow, Vector3(SHOULDER.x * s * 0.95, SHOULDER.y + 0.1, 0.03))
		m.scale = Vector3(1.0, 0.35, 1.1)


func _robe_color() -> Color:
	return KING_CLOTH.magician[0] if Models.king else CLOTH.magician[0]


# Where the item is carried: [place, turn].
func _rest() -> Array:
	match kind:
		"spearman": return [Vector3(0.3, 0.98, -0.02), Vector3(1.15, 0, 0.1)]
		"crossbowman": return [Vector3(0.1, 0.95, -0.27), Vector3(-0.5, 0.55, 0)]
	return [Vector3(0.42, 1.06, -0.16), Vector3.ZERO]


# The spear went home.
func strike() -> void:
	_struck = 0.001
	_last_stun = INF                # the pause that follows is not a wound


func update(dt: float) -> void:
	if en == null: return           # killed this very tick
	if not en.visible:              # between two places
		_rise = 0.45
		_last_state = en.state
		return
	var inv: Basis = en.global_transform.basis.inverse()
	var vel: Vector3 = inv * en.velocity
	var flat := Vector3(vel.x, 0, vel.z)
	var speed := flat.length()
	var reeling: bool = en.stun > 0 and _struck <= 0
	if en.stun > _last_stun + 0.01 and _struck <= 0: _hit(inv * en.knock)
	if _struck > 0:
		_struck += dt
		if en.stun <= 0 or en.stun > _last_stun + 0.01: _struck = 0      # recovered, or hit meanwhile
	_last_stun = en.stun
	if _last_state == "aim" and en.state != "aim" and not reeling:
		_release = 0.3; _reload = 1.5
		_flinch.vel += Vector3(1.8, 0, 0)
	if _last_state == "cast" and en.state == "walk" and not reeling: _release = 0.35
	_last_state = en.state
	_release = maxf(0, _release - dt)
	_reload = maxf(0, _reload - dt)
	step_gait(dt, speed, speed > 0.3 and en.stun <= 0, true)
	var k: float = clampf(1.0 - en.state_time / 0.7, 0, 1)            # how far an aim or a spell has come
	var shout: float = en.shouting

	# the trunk
	var lean := Vector3(vel.z, 0, -vel.x) / RUN * (0.22 if en.stun <= 0 else 0.0)
	var twist := sin(_phase * TAU) * 0.12 * _walk
	var squat := 0.0
	if reeling:
		lean += Vector3(0.12 + 0.1 * sin(_t * 5), 0, 0.12 * sin(_t * 3.7))      # seeing stars
		squat = 0.07
	elif en.state == "charge": lean.x -= 0.16; twist -= 0.35; squat = 0.05
	elif en.state == "aim": lean.x -= 0.07; twist += 0.3; squat = 0.05
	elif en.state == "cast": lean.x += 0.2 * k; squat = 0.06 * k
	if _struck > 0 and _struck < 0.25: lean.x -= 0.3
	if _release > 0 and kind == "magician": lean.x -= 0.3
	if shout > 0: lean.x += 0.14
	_lean.step(lean, dt)
	_flinch.step(Vector3.ZERO, dt)
	_twist.step(twist, dt)
	_squat.step(squat, dt)
	var bounce := absf(sin(_phase * TAU)) * (0.03 + 0.03 * _run) * _walk + (0.05 * absf(sin(shout * 14)) if shout > 0 else 0.0)
	var hip := Vector3(sin(_phase * TAU) * 0.03 * _walk, HIP_Y - 0.03 - 0.06 * _run * _walk + bounce - clampf(_squat.at, -0.05, 0.3) + sin(_t * 2 + _limp * 9) * 0.007, 0)
	body.position = hip
	body.rotation = Vector3(_lean.at.x + _flinch.at.x, _twist.at, _lean.at.z + _flinch.at.z)
	_pose_head(dt, reeling, shout)
	pose_legs(flat / speed if speed > 0.1 else Vector3.FORWARD, hip, 0, 0.05 if reeling or en.state in ["aim", "cast"] else 0.0)
	call("_hold_" + kind, dt, k, shout, reeling)
	if _robe: _pose_robe(dt, vel)

	# appearing stretches it out of nothing; blinking away winds it back up
	_rise = maxf(0, _rise - dt)
	var out := smoothstep(0.0, 1.0, 1.0 - _rise / 0.45)
	var spin := (1.0 - out) * 3.0 if kind == "magician" else 0.0
	if en.state == "cast" and en.cast_kind == 1:
		spin += k * k * 9
		out *= 1.0 - smoothstep(0.55, 1.0, k) * 0.9
	scale = Vector3(lerpf(0.12, 1, out), lerpf(1.3, 1, out) if kind == "magician" else lerpf(0.3, 1, out), lerpf(0.12, 1, out))
	rotation.y = spin
	_glow(en.flash > 0)


func _hit(push: Vector3) -> void:
	var d := Vector3(push.x, 0, push.z)
	d = d.normalized() if d.length() > 0.1 else Vector3.BACK
	_flinch.vel += Vector3(d.z, 0, -d.x) * 6.0
	_squat.vel += 0.8
	_twist.vel += 5.0 if d.x > 0 else -5.0


# Struck bodies light up for a moment.
func _glow(on: bool) -> void:
	if on == _glowing: return
	_glowing = on
	if _hit_mat == null:
		_hit_mat = StandardMaterial3D.new()
		_hit_mat.albedo_color = Color(1, 0.35, 0.25, 0.55)      # blood-lit, in either look
		_hit_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hit_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for m in _meshes: m.material_overlay = _hit_mat if on else null
	if _robe: _robe_mat.albedo_color = (Color("#9cc8f0") if Models.king else Color("#c83850")) if on else _robe_color()


func _pose_head(dt: float, reeling: bool, shout: float) -> void:
	var want := 0.0
	if not reeling and en.world.player_alive():
		var to: Vector3 = en.to_local(en.world.player.global_position)
		var yaw := atan2(-to.x, -to.z)
		if to.length() < 11 and absf(yaw) < 1.6: want = clampf(yaw, -0.9, 0.9)
	_look.step(want, dt)
	head.rotation = Vector3(-_lean.at.x * 0.7 + _flinch.at.x * 0.6, _look.at - _twist.at * 0.8, 0)
	if reeling: head.rotation += Vector3(0.1, 0, 0.3 * sin(_t * 6))
	if shout > 0: head.rotation.x += 0.35
	if en.state == "aim": head.rotation += Vector3(-0.14, 0, -0.16)     # cheek to the stock
	if hat_tip:
		_hat.step(Vector3(_lean.at.x + _flinch.at.x * 1.5, 0, _lean.at.z) * -1.6 + Vector3(0.2, 0, 0), dt)
		hat_tip.rotation = _hat.at


# Move the item towards a place and turn.
func _carry(pos: Vector3, rot: Vector3, dt: float, stiff := 150.0) -> void:
	_pos.k = stiff; _pos.c = 1.55 * sqrt(stiff)
	_rot.k = stiff; _rot.c = 1.55 * sqrt(stiff)
	item.position = _pos.step(pos, dt)
	item.rotation = _rot.step(rot, dt)


func _swinging_hand() -> Vector3:
	return Vector3(-0.35, 0.83, -0.06 + sin(_phase * TAU + PI) * (0.12 + 0.12 * _run) * _walk)


func _hold_spearman(dt: float, _k: float, shout: float, reeling: bool) -> void:
	var rest := _rest()
	var pos: Vector3 = rest[0] + Vector3(0, 0.02 * sin(_phase * TAU * 2) * _walk, 0)
	var rot: Vector3 = rest[1]
	var both := false
	var stiff := 150.0
	var free := _swinging_hand()
	if _struck > 0:
		both = true
		if _struck < 0.22: pos = Vector3(0.14, 1.04, -0.62); rot = Vector3(0.02, 0.06, 0); stiff = 900.0
		else: pos = Vector3(0.22, 0.92, 0.12); rot = Vector3(0.35, 0.2, 0)        # pulls it out and steps back
	elif reeling:
		pos = Vector3(0.42, 0.86, 0.1); rot = Vector3(0.75, -0.6, 0.3)
		free = Vector3(-0.55, 1.15 + 0.1 * sin(_t * 9), -0.05)
	elif en.state == "charge":
		both = true
		pos = Vector3(0.18, 1.0, -0.05 - 0.35 * absf(sin(en.state_time * 9))); rot = Vector3(0.0, 0.08, 0)
		stiff = 600.0
	elif shout > 0:
		pos = Vector3(0.4, 1.5 + 0.12 * sin(shout * 28), -0.08); rot = Vector3(1.4, 0, 0)
		free = Vector3(-0.42, 1.55 + 0.1 * sin(shout * 28), -0.15)
	elif en.aggro > 4:
		both = true                                                     # bold: the spear comes down
		pos = Vector3(0.2, 0.96, -0.02); rot = Vector3(0.22, 0.14, 0)
	_carry(pos, rot, dt, stiff)
	pose_arm(1, SHOULDER, item.transform * Vector3(0, 0, 0.06))
	_free.step(item.transform * Vector3(0, 0, -0.42) if both else free, dt)
	pose_arm(0, SHOULDER, _free.at)


func _hold_crossbowman(dt: float, _k: float, shout: float, reeling: bool) -> void:
	var rest := _rest()
	var pos: Vector3 = rest[0] + Vector3(0, 0.015 * sin(_phase * TAU * 2) * _walk, 0)
	var rot: Vector3 = rest[1]
	var left := Vector3(0, -0.05, -0.24)                             # on the stock
	var held := true
	var free := Vector3.ZERO
	var drawn := 1.0
	if reeling:
		pos = Vector3(0.36, 0.8, -0.1); rot = Vector3(-0.9, -0.5, 0.4)
		held = false
		free = Vector3(-0.55, 1.2 + 0.1 * sin(_t * 9), -0.05)
	elif en.state == "aim":
		pos = Vector3(0.1, 1.2 + 0.008 * sin(_t * 3), -0.36); rot = Vector3(0.02, 0.012 * sin(_t * 2.3), 0)
	elif _release > 0:
		pos = Vector3(0.1, 1.24, -0.24); rot = Vector3(0.28, 0, 0)     # kicks up
		drawn = 0.0
	elif shout > 0:
		pos = Vector3(0.4, 1.5 + 0.1 * sin(shout * 28), -0.12); rot = Vector3(1.0, 0, 0)
		held = false
		free = Vector3(-0.4, 1.5, -0.15)
	elif _reload > 0:
		pos = Vector3(0.06, 0.86, -0.3); rot = Vector3(-1.1, 0.1, 0)    # nose down, heave the string back
		drawn = clampf(1.0 - _reload / 1.2, 0, 1)
		left = Vector3(0, 0.07, lerpf(-0.34, 0.02, drawn))
	_carry(pos, rot, dt, 260.0)
	pose_arm(1, SHOULDER, item.transform * Vector3(0, -0.04, 0.14))
	_free.step(item.transform * left if held else free, dt)
	pose_arm(0, SHOULDER, _free.at)
	var nock := Vector3(0, 0.05, lerpf(-0.32, 0.02, drawn))
	for s in 2: bone(_strings[s], Vector3(0.34 * (s * 2 - 1), 0.02, -0.33), nock, true)
	bolt.visible = drawn >= 1.0 and not reeling


func _hold_magician(dt: float, k: float, shout: float, reeling: bool) -> void:
	# the staff walks along: planted with one foot, carried forward with the other
	var stride := sin(_phase * TAU) * _walk
	var pos: Vector3 = _rest()[0] + Vector3(0, 0.05 * maxf(0, stride), -0.12 * stride)
	var rot := Vector3(0.12 * stride, 0, 0)
	var free := _swinging_hand()
	var swell: float = 0.8 + clampf(en.charge / 20.0, 0, 1) * 0.5       # power gathers in the orb
	var stiff := 150.0
	if reeling:
		pos = Vector3(0.5, 1.0, -0.05); rot = Vector3(0.3, 0, -0.5 + 0.15 * sin(_t * 7))
		free = Vector3(-0.55, 1.2, 0.0)
		swell = 0.6
	elif en.state == "cast":
		swell = 1.0 + 0.8 * k
		if en.cast_kind == 1:                                         # blinking: wraps itself up
			pos = Vector3(0.12, 1.2, -0.3); free = Vector3(0.1, 1.25, -0.28)
		else:
			pos = Vector3(0.36, 1.1 + 0.28 * k, -0.12 + 0.14 * k); rot = Vector3(0.45 * k, 0, 0)
			free = Vector3(-0.3, 1.1 + 0.45 * k, -0.4)
	elif _release > 0:
		pos = Vector3(0.28, 1.2, -0.5); rot = Vector3(-0.85, 0, 0)     # and hurls it
		free = Vector3(-0.4, 1.0, 0.1)
		stiff = 700.0
	elif shout > 0:
		pos = Vector3(0.38, 1.35 + 0.05 * sin(shout * 20), -0.15); rot = Vector3(0, 0, 0.2 * sin(shout * 10))
		free = Vector3(-0.42, 1.6, -0.15)
		swell = 1.3 + 0.5 * absf(sin(shout * 10))
	_carry(pos, rot, dt, stiff)
	orb.scale = Vector3.ONE * lerpf(orb.scale.x, swell, minf(1, dt * 14))
	pose_arm(1, SHOULDER, item.position)
	_free.step(free, dt)
	pose_arm(0, SHOULDER, _free.at)


func _pose_robe(dt: float, vel: Vector3) -> void:
	var drag := (Vector3(-vel.x, 0, -vel.z) * 0.06).limit_length(0.4)
	var grid := []
	for i in ROBE:
		var a := float(i) / ROBE * TAU
		var u := Vector3(sin(a), 0, cos(a))
		var hem: Vector3 = _hem[i].step(drag + u * 0.03 * sin(_t * 4 + i * 1.3), dt)
		hem += u * maxf(0, -0.07 - hem.dot(u))                       # never inwards past the legs
		# a knee or foot pushes the cloth out
		var push := 0.0
		var bulge := 0.0
		for f in 2:
			push = maxf(push, Vector3(feet[f].x, 0, feet[f].z).dot(u) - 0.22)
			bulge = maxf(bulge, _knee(f).dot(u) - 0.2)
		hem += u * push
		grid.append([u * 0.2 + Vector3(0, 0.12, 0), u * (0.3 + bulge) + hem * 0.35 + Vector3(0, -0.3, 0),
			u * (0.4 + (0.03 if i % 2 else 0.0)) + hem + Vector3(0, -0.68 + hem.length_squared() * 0.5, 0)])
	var tris := PackedVector3Array()
	for i in ROBE:
		var p: Array = grid[i]
		var q: Array = grid[(i + 1) % ROBE]
		for r in 2: tris.append_array([p[r], q[r + 1], q[r], p[r], p[r + 1], q[r + 1]])
	facets(_robe, tris, _robe_mat)


# Where knee i is, flat, in the torso's space.
func _knee(i: int) -> Vector3:
	var k: Vector3 = body.transform.affine_inverse() * (_thighs[i].transform * Vector3(0, LEG / 2, 0))
	return Vector3(k.x, 0, k.z)


# --- death ---

# Cut loose from the enemy: topple the way the last blow pushed (world space).
func die(push: Vector3) -> void:
	en = null
	_fall = 0.0
	_glow(false)
	scale = Vector3.ONE
	var d := Vector3(push.x, 0, push.z)
	_slide = d.limit_length(5)
	if d.length() < 0.3: d = global_transform.basis.z                # or just backwards
	_axis = Vector3.UP.cross(d.normalized())
	_tilt_vel = 1.2 + 0.25 * _slide.length()
	_stand = global_transform
	_drop_vel = Vector3(randf_range(-1, 1), 2.2, randf_range(-1, 1))
	if bolt: bolt.visible = false


# One tick of being dead. False when it is gone.
func lie(dt: float, arena: Arena) -> bool:
	_fall += dt
	_t += dt
	# falls like a plank that gives at the knees, bounces once, slides to rest
	if _tilt < 1.5 or _tilt_vel < 0:
		_tilt_vel += 11.0 * sin(_tilt + 0.12) * dt
		_tilt += _tilt_vel * dt
		if _tilt >= 1.5:
			_tilt = 1.5
			_tilt_vel = -_tilt_vel * 0.22 if _tilt_vel > 1.0 else 0.0
	var next := _stand.origin + _slide * dt
	if arena.blocked(next, 0.35): _slide = Vector3.ZERO
	else: _stand.origin = next
	_slide = _slide.move_toward(Vector3.ZERO, 9 * dt)
	var down := sin(minf(_tilt, PI / 2))
	var sunk := clampf((_fall - LIE) / SINK, 0, 1)
	global_transform = Transform3D(Basis(_axis, _tilt) * _stand.basis, Vector3(_stand.origin.x, 0.17 * down - 0.6 * sunk * sunk, _stand.origin.z))
	# the limbs go slack: knees fold, arms trail up past the head
	var slack := smoothstep(0, 1, minf(1, _fall * 3))
	var hip := Vector3(0, lerpf(HIP_Y - 0.03, 0.62, slack), 0)
	body.position = hip
	body.rotation = body.rotation.lerp(Vector3(0.05, 0.15, 0.08), minf(1, dt * 8))
	head.rotation = head.rotation.lerp(Vector3(0.25, 0.5, 0.2), minf(1, dt * 8))
	_walk = move_toward(_walk, 0, dt * 6)
	pose_legs(Vector3.FORWARD, hip, 0, 0.09 * slack)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		pose_arm(i, SHOULDER, hands[i].lerp(Vector3(0.62 * s, 1.35 + 0.2 * s, 0.05), minf(1, dt * 9)))
	if _robe: _pose_robe(dt, Vector3.ZERO)
	# what it held falls beside it
	var at: Vector3 = item.global_position
	if at.y > 0.07 or _drop_vel.y > 0:
		_drop_vel.y -= 14 * dt
		_drop += _drop_vel * dt
		var flat := Basis(Vector3.UP, _limp * TAU)
		if kind == "magician": flat = flat * Basis(Vector3.RIGHT, PI / 2)
		var turn := item.global_transform.basis.orthonormalized().slerp(flat, minf(1, dt * 7))
		item.global_transform = Transform3D(turn, Vector3(at.x + _drop_vel.x * dt, maxf(0.06, at.y + _drop_vel.y * dt), at.z + _drop_vel.z * dt))
		_item_rest = item.global_transform
	else: item.global_transform = _item_rest.translated(Vector3(0, -0.6 * sunk * sunk, 0))
	if orb: orb.scale = orb.scale.lerp(Vector3.ONE * 0.4, minf(1, dt * 4))
	return _fall < LIE + SINK

var _item_rest := Transform3D()
