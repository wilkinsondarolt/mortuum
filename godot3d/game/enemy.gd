# Spearmen, crossbowmen and magicians, with the habits they had in 1995:
#   spearmen wander, grow bolder as you come near, then charge and poke;
#   crossbowmen walk in straight lines, raise the crossbow when they have a clear shot, and fire;
#   magicians gather power, cast two kinds of bolt, and blink away when you get close.
# Wounds work as before: a blow must beat the enemy's toughness, the excess adds up, and past
# 'lethal' the body dies once it stops sliding.
class_name Enemy
extends CharacterBody3D

const STATS := {
	spearman = { tough = 60, lethal = 150, stun_per = 10, stun = 0.08, push = 5, score = 100, carnage = 50, speed = 2.6, radius = 0.4 },
	crossbowman = { tough = 49, lethal = 120, stun_per = 9, stun = 0.10, push = 5, score = 150, carnage = 75, speed = 2.2, radius = 0.4 },
	magician = { tough = 90, lethal = 120, stun_per = 30, stun = 0.25, push = 6, score = 500, carnage = 200, speed = 1.8, radius = 0.45 },
}
const GRAVITY := 22.0

var world                       # World
var kind: String
var s: Dictionary
var wounds := 0
var stun := 0.0                 # seconds left reeling from a blow
var hit_cool := 0.0
var aggro := 0
var cooldown := 0.0             # crossbowman: until it may shoot again
var charge := 0                 # magician: power gathered for a spell
var state := "walk"             # walk, charge, aim, cast, blink
var state_time := 0.0
var cast_kind := 0
var heading := Vector3.FORWARD
var knock := Vector3.ZERO
var poked := false
var target_at := Vector3.ZERO
var model: Node3D
var flash := 0.0
var shouting := 0.0             # seconds left of a shout (or a wizard's chant)
var _timers := {}


func setup(w, k: String) -> void:
	world = w
	kind = k
	s = STATS[k]
	var shape := CapsuleShape3D.new()
	shape.radius = s.radius
	shape.height = 1.8
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"         # _magician switches it off while it blinks
	cs.shape = shape
	cs.position.y = 0.9
	add_child(cs)
	match k:
		"spearman": model = Models.spearman()
		"crossbowman": model = Models.crossbowman()
		_: model = Models.magician()
	add_child(model)
	collision_layer = 2
	collision_mask = 1 | 2
	heading = _four_ways() if k != "spearman" else _eight_ways()


# Stop and yell; wizards go on walking and their staff glows.
func shout(secs: float) -> void:
	shouting = secs
	if kind != "magician": heading = _four_ways()


func _rand(n: int) -> int: return world.rand(n)

func _four_ways() -> Vector3: return [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][_rand(4)]

func _eight_ways() -> Vector3:
	var a := _rand(8) * PI / 4
	return Vector3(cos(a), 0, sin(a))


# True once every `secs` seconds, per enemy and per name (like the original's timer events).
func every(name: String, secs: float, dt: float) -> bool:
	var t: float = (_timers[name] if _timers.has(name) else world.rng.randf() * secs) + dt
	if t >= secs:
		_timers[name] = t - secs
		return true
	_timers[name] = t
	return false


func to_player() -> Vector3:
	var p: Vector3 = world.player.global_position
	return Vector3(p.x - global_position.x, 0, p.z - global_position.z)


func face(dir: Vector3, dt := 1.0, rate := 10.0) -> void:
	if dir.length() < 0.01: return
	var yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(rate * dt, 0, 1))


func _physics_process(dt: float) -> void:
	if world == null or not world.playing(): return
	hit_cool = maxf(0, hit_cool - dt)
	flash = maxf(0, flash - dt)
	shouting = maxf(0, shouting - dt)
	model.scale.y = 1.0 + 0.12 * absf(sin(shouting * 14)) if kind != "magician" else 1.0
	var walk := Vector3.ZERO
	if stun > 0:
		stun -= dt
		if stun <= 0 and state != "blink": state = "walk"
		model.rotation.x = -0.35 * minf(1.0, stun * 2)   # reeling
	elif shouting > 0 and kind != "magician": model.rotation.x = 0.12
	else:
		model.rotation.x = 0
		walk = call("_" + kind, dt)
	# a crushing blow kills once the body comes to rest
	if wounds > s.lethal and knock.length() < 4:
		world.kill(self)
		world.sound("axehit")
		return
	var v := walk + knock
	knock = knock.move_toward(Vector3.ZERO, 14 * dt)
	velocity.x = v.x
	velocity.z = v.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * dt
	var before := global_position
	move_and_slide()
	# ran into a wall: pick a new way, as Bounce did
	if get_slide_collision_count() > 0 and walk.length() > 0.1 and Vector2(global_position.x - before.x, global_position.z - before.z).length() < walk.length() * dt * 0.3:
		heading = _four_ways() if kind != "spearman" else (-heading).rotated(Vector3.UP, world.rng.randf_range(-0.8, 0.8))
		if knock.length() > 3: knock = -knock * 0.4
	if walk.length() > 0.1 and state == "walk": face(walk, dt, 6)
	model.position.y = 0.06 * absf(sin(Time.get_ticks_msec() * 0.012)) if walk.length() > 0.1 else 0.0


# --- spearmen: wander, grow bold, charge ---
func _spearman(dt: float) -> Vector3:
	var p: Player = world.player
	var to := to_player()
	var dist := to.length()
	var spear := model.get_node("Spear")
	if state == "charge":
		state_time -= dt
		face(to, dt, 3)
		# the poke: the spear jabs forward and back
		spear.position.z = -0.35 * absf(sin(state_time * 9))
		if not poked and dist < 1.45 and absf(p.global_position.y - global_position.y) < 1.2 \
				and to.normalized().dot(-global_transform.basis.z) > 0.5:
			poked = true
			world.sound("hit1")
			world.hurt(1, to)
			state = "walk"
			stun = 1.6
			aggro = 3
			heading = -to.normalized()
		if state_time <= 0: state = "walk"
		spear.position.z = 0 if state != "charge" else spear.position.z
		return -global_transform.basis.z * s.speed * 2.3 if state == "charge" else Vector3.ZERO
	if every("wander", 1.0, dt) and _rand(3) == 0 and aggro < _rand(10): heading = _eight_ways()
	if world.dying or not world.player_alive(): return heading * s.speed
	if every("bold", 0.2, dt) and dist < 8 and aggro < 10: aggro += 1
	if every("look", 0.3, dt) and _rand(10) < aggro and _rand(4) == 0: heading = to.normalized()
	if every("charge", 0.2, dt) and dist < 5 and _rand(10) < aggro and world.arena.clear_line(global_position, p.global_position):
		state = "charge"
		state_time = 1.1
		poked = false
		aggro += 1
		face(to)
		world.sound("warcry" if _rand(2) else "warcry2")
	return heading * s.speed


# --- crossbowmen: walk straight, aim when there is a clear shot, fire ---
func _crossbowman(dt: float) -> Vector3:
	var p: Player = world.player
	var to := to_player()
	var bow := model.get_node("Bow")
	cooldown = maxf(0, cooldown - dt)
	if state == "aim":
		state_time -= dt
		face(to, dt, 4)
		bow.rotation.x = 0.15                     # raised
		if state_time <= 0:
			state = "walk"
			bow.rotation.x = 0
			var from := global_position + Vector3(0, 1.05, 0) - global_transform.basis.z * 0.5
			world.shoot("bolt", from, (target_at - from).normalized(), 14.0, self)
			world.sound("arrow1")
			heading = _four_ways()
		return Vector3.ZERO
	if every("turn", 3.0, dt) and _rand(3) == 0: heading = _four_ways()
	if world.dying or not world.player_alive(): return heading * s.speed
	if every("look", 0.8, dt) and cooldown <= 0 and to.length() < 20 and world.count("bolt") < 2 \
			and world.arena.clear_line(global_position, p.global_position):
		state = "aim"
		state_time = 0.7                          # time to dodge: watch for the raised crossbow
		cooldown = 3.0
		target_at = p.global_position + Vector3(0, 0.9, 0)
		world.sound("warcry" if _rand(2) else "warcry2")
	return heading * s.speed


# --- magicians: gather power, cast, blink away ---
func _magician(dt: float) -> Vector3:
	var to := to_player()
	var orb := model.get_node("Orb")
	if state == "blink":
		state_time -= dt
		if state_time <= 0:
			var p: Vector3 = world.arena.random_open(world.rng, 0.7, world.player.global_position, 8)
			global_position = Vector3(p.x, 0.1, p.z)
			visible = true
			$CollisionShape3D.disabled = false
			state = "walk"
			world.puff(global_position + Vector3(0, 1, 0), Color("#a040ff"))
			world.sound("whoosh04")
		return Vector3.ZERO
	if state == "cast":
		state_time -= dt
		face(to, dt, 6)
		orb.scale = Vector3.ONE * (1.0 + (0.7 - state_time) * 2)
		if state_time <= 0:
			orb.scale = Vector3.ONE
			state = "walk"
			heading = _four_ways()
			if cast_kind == 1:
				world.puff(global_position + Vector3(0, 1, 0), Color("#a040ff"))
				state = "blink"
				state_time = 1.2
				visible = false
				$CollisionShape3D.disabled = true
				return Vector3.ZERO
			var from := global_position + Vector3(0.45, 1.85, -0.1).rotated(Vector3.UP, rotation.y)
			var aim: Vector3 = world.player.global_position + Vector3(0, 0.9, 0)
			if cast_kind == 2: world.shoot("spell", from, (aim - from).normalized(), 10.0, self)
			else: world.shoot("spell2", from, (aim - from).normalized(), 8.0, self)
		return Vector3.ZERO
	orb.scale = Vector3.ONE * (1.0 + absf(sin(shouting * 10)))
	if every("power", 1.0, dt): charge += _rand(10)
	if every("turn", 3.0, dt) and _rand(3) == 0: heading = _four_ways()
	if world.dying or not world.player_alive(): return heading * s.speed
	if every("blink", 0.5, dt) and to.length() < 7.5 and world.time > _timers.get("blink_at", 0.0):
		_timers["blink_at"] = world.time + 1.0
		_start_cast(1)
	elif charge > 20 and every("cast", 1.0, dt) and world.arena.clear_line(global_position, world.player.global_position):
		charge = 0
		_start_cast(2 + _rand(2))
	return heading * s.speed


func _start_cast(k: int) -> void:
	cast_kind = k
	state = "cast"
	state_time = 0.7
	world.sound("whoosh")


# A blow or a spell lands. Returns true if it got through the enemy's toughness.
func wound(damage: int, push_dir: Vector3, crush: int) -> bool:
	if damage <= s.tough:
		stun = maxf(stun, 3 * s.stun)
		knock = push_dir.normalized() * 3
		return false
	wounds += damage - s.tough
	stun = damage / s.stun_per * s.stun
	# the original's knock-back speed, in pixels per update, turned into world units a second
	var spd := minf(100, damage / s.push / crush) * 50.0 / 8.0 * GameData.PX
	knock = Vector3(push_dir.x, 0, push_dir.z).normalized() * spd
	aggro = 3
	flash = 0.15
	if kind == "magician" and state != "blink":
		state = "walk"
		model.get_node("Orb").scale = Vector3.ONE
	elif kind == "spearman": state = "walk"
	return true
