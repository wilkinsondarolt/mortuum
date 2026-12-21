# The skull. Walks relative to the camera, jumps, dashes, and sweeps its weapon with the mouse
# buttons; the weapon can be held in either hand.
#
# The blade works like the original's: holding a swing button builds momentum, and the faster the
# blade moves when it meets someone, the harder it hits. Turning the body (flicking the mouse) adds
# to it, as turning did in 1995. Damage = thrust + muscle + running speed + blade speed.
class_name Player
extends CharacterBody3D

const SPEED := 6.5
const ACCEL := 40.0
const GRAVITY := 22.0
const JUMP := 7.6
const DASH_SPEED := 19.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 0.75
const SWING_LIMIT := 1.9          # radians either side of straight ahead
const HAND_X := 0.42
const BRAKE := 30.0               # how fast a recoil dies down
const BLADE_Y := 1.0

# what the player (or a test) asks for this tick
class Controls:
	var move := Vector2.ZERO      # x: right, y: forward
	var jump := false
	var dash := false
	var swing_left := false       # held
	var swing_right := false      # held
	var swap_hand := false
	var weapon := 0               # 1..3 to pick one
	var next_weapon := 0          # -1 / +1
	var next_spell := false
	var cast := false             # held
	var turn := 0.0               # radians the view turned this tick

var world                         # World
var controls := Controls.new()
var hand := 1                     # 1: right hand, -1: left
var swing := 0.0                  # blade angle from straight ahead, + is to the left
var swing_vel := 0.0              # radians a second
var turn_vel := 0.0               # the body's own turning, radians a second
var reach := 1.5
var weapon_kind := 0
var dash_left := 0.0
var dash_cool := 0.0
var dash_dir := Vector3.ZERO
var recoiling := 0.0              # seconds left of going back the way you came
var stunned := 0.0                # no control: dazed, or flung across the room
var invulnerable := 0.0
var blade_hit_wall := false

var model: SkullRig               # the animated body; it follows, the rules are here
var weapon_pivot: Node3D
var weapon_node: Node3D
var eyes_light: OmniLight3D


func _init() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.8
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = 0.9
	add_child(cs)
	model = SkullRig.new()
	model.player = self
	add_child(model)
	weapon_pivot = Node3D.new()
	weapon_pivot.position = Vector3(HAND_X, BLADE_Y, -0.1)
	add_child(weapon_pivot)
	eyes_light = OmniLight3D.new()
	eyes_light.omni_range = 4.5
	add_child(eyes_light)
	_light_eyes()
	floor_snap_length = 0.3
	collision_mask = 1 | 2          # walls and enemies


# The red eyes' glow, or the king's one pale eye.
func _light_eyes() -> void:
	eyes_light.light_color = Color("#d8e0ff") if Models.king else Color("#ff3020")
	eyes_light.light_energy = 0.4 if Models.king else 1.2
	eyes_light.position = Vector3(0, 1.9, -0.8) if Models.king else Vector3(0, 1.5, -0.4)


# Rebuild the body, the weapon and the eyes' light in the look now chosen.
func restyle() -> void:
	var shown := model.head.visible
	model.queue_free()
	model = SkullRig.new()
	model.player = self
	add_child(model)
	model.head.visible = shown
	var kind := weapon_kind
	weapon_kind = -1
	set_weapon(kind)
	_light_eyes()


func set_weapon(kind: int) -> void:
	if kind == weapon_kind: return
	weapon_kind = kind
	if weapon_node: weapon_node.queue_free()
	var w := Models.weapon(kind)
	weapon_node = w[0]
	reach = w[1]
	weapon_pivot.add_child(weapon_node)
	model.draw_weapon()


func forward() -> Vector3:
	return -global_transform.basis.z


# Where the blade is: [hilt, tip] in world space.
func blade() -> Array:
	var hilt := weapon_pivot.global_position
	var dir := forward().rotated(Vector3.UP, swing)
	return [hilt, hilt + dir * reach]


func _physics_process(dt: float) -> void:
	if world == null or not world.playing(): return
	var c := controls
	stunned = maxf(0, stunned - dt)
	recoiling = maxf(0, recoiling - dt)
	invulnerable = maxf(0, invulnerable - dt)
	dash_cool = maxf(0, dash_cool - dt)

	# --- facing: the body turns with the view; the turn adds to the swing ---
	rotation.y += c.turn              # even while dying, you can still run about and swing
	turn_vel = lerpf(turn_vel, c.turn / dt if dt > 0 else 0.0, 0.5)

	# --- walking, jumping, dashing ---
	var basis := global_transform.basis
	var want := Vector3.ZERO
	if stunned <= 0 and recoiling <= 0:
		want = (-basis.z * c.move.y + basis.x * c.move.x)
		want.y = 0
		if want.length() > 1: want = want.normalized()
	var speed: float = SPEED * (1.0 + 0.04 * (world.muscle - 1))
	var horiz := Vector3(velocity.x, 0, velocity.z)
	horiz = horiz.move_toward(want * speed, (BRAKE if recoiling > 0 else ACCEL) * dt)
	if c.dash and dash_cool <= 0 and stunned <= 0:
		recoiling = 0
		dash_dir = want.normalized() if want.length() > 0.1 else -basis.z
		dash_left = DASH_TIME
		dash_cool = DASH_COOLDOWN
		invulnerable = DASH_TIME + 0.05
		world.sound("whoosh")
		world.trail(global_position)
	if dash_left > 0:
		dash_left -= dt
		horiz = dash_dir * DASH_SPEED
	velocity.x = horiz.x
	velocity.z = horiz.z
	if is_on_floor():
		if c.jump and stunned <= 0:
			velocity.y = JUMP
			world.sound("exert1")
	else:
		velocity.y -= GRAVITY * dt
	var going := Vector3(velocity.x, 0, velocity.z)
	move_and_slide()
	_bump(going)

	# --- the weapon ---
	if c.swap_hand:
		hand = -hand
		swing = -swing
		swing_vel = -swing_vel
		model.swap_hands(hand)
		world.sound("sharpen")
	weapon_pivot.position.x = HAND_X * hand
	var w: Dictionary = world.weapon_stats()
	# Holding a button pushes the blade; heavier weapons start slower but hit harder.
	var push: float = (14.0 + 2.0 * world.muscle - 2.0 * w.inertia) * 1.6
	var dir := (1.0 if c.swing_left else 0.0) - (1.0 if c.swing_right else 0.0)
	if dir != 0:
		swing_vel += dir * push * dt * 4
		swing_vel = clampf(swing_vel, -16, 16)
	else:
		# at rest the blade drifts back to the outside of its hand, ready to sweep across
		var rest := -0.6 * hand
		swing_vel = lerpf(swing_vel, (rest - swing) * 4.0, 0.15)
	swing += swing_vel * dt
	if absf(swing) > SWING_LIMIT:
		swing = clampf(swing, -SWING_LIMIT, SWING_LIMIT)
		swing_vel = 0
	weapon_pivot.rotation.y = swing
	weapon_pivot.rotation.x = -0.12

	# the blade stops against stone
	var b := blade()
	blade_hit_wall = world.arena.is_wall(b[1]) and b[1].y < Arena.WALL_H
	if blade_hit_wall:
		if absf(swing_vel) > 3: world.spark(b[1])
		swing -= swing_vel * dt
		swing_vel = 0

	# swing whoosh
	if absf(blade_speed()) > 9 and not _whooshed:
		world.sound("whoosh04" if world.weapon >= 3 else "swipe1")
		_whooshed = true
	if absf(blade_speed()) < 5: _whooshed = false

	model.update(dt)

var _whooshed := false


# How fast the blade sweeps, the body's turn included, in radians a second.
func blade_speed() -> float:
	return swing_vel + turn_vel


# You ran into something at speed `going`. Walls and spearmen simply stop you; wizards and doors
# throw you back; crossbowmen are brushed aside (enemy.gd). As in the original.
func _bump(going: Vector3) -> void:
	if recoiling > 0 or going.length() < 1: return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().dot(going.normalized()) > -0.3: continue
		var en := hit.get_collider() as Enemy
		if (en and en.kind == "magician") or (en == null and world.arena.at_door(hit.get_position())):
			velocity = Vector3(going.x, velocity.y, going.z)
			recoil()
			return


# A hit sends you back the way you came, as fast as you were going, until you have braked to a
# stop. Standing still, you stay where you are. `from`: which way the blow pushes the pose.
func recoil(from := Vector3.ZERO) -> void:
	var v := Vector3(velocity.x, 0, velocity.z)
	dash_left = 0
	if recoiling <= 0 and v.length() > 0.5:
		v = -v.limit_length(SPEED * 1.5)
		velocity.x = v.x; velocity.z = v.z
		recoiling = v.length() / BRAKE
	model.flinch(from if from != Vector3.ZERO else v)


# Stopped dead, by a spearman.
func stop() -> void:
	velocity.x = 0; velocity.z = 0
	recoiling = 0
	dash_left = 0


# Thrown along `dir`, with no control for a while.
func fling(dir: Vector3, speed: float, secs: float) -> void:
	var v := Vector3(dir.x, 0, dir.z).normalized() * speed
	velocity.x = v.x; velocity.z = v.z
	recoiling = speed / BRAKE
	dash_left = 0
	stunned = secs
	model.flinch(dir)
