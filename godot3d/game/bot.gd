# A simple player for --demo and the self-test: goes for the nearest enemy (or soul, or open
# gateway), finding its way around the walls, turns to face it, and sweeps the blade back and
# forth through it. With nothing to do it walks about the crypt.
class_name Bot
extends RefCounted

const BODY := 0.55                  # the skull's radius, 0.42, and some room

var goal = null                     # Vector3, for tests
var _sweep := 1.0
var _roam = null
var _roam_until := 0.0
var _escape := 0.0                  # seconds left of getting unstuck
var _escape_side := 1.0
var _from := Vector3.ZERO           # progress check: where it was a second ago
var _check := 0.0
var _drove := 0.0

# steps to the goal over the arena's grid, -1 where the body does not fit or cannot get to
var _arena: Arena
var _free := PackedByteArray()
var _steps := PackedInt32Array()
var _steps_to := Vector2i(-99, -99)


func drive(w: World, c: Player.Controls, dt: float) -> void:
	c.move = Vector2.ZERO
	c.jump = false
	c.dash = false
	c.swap_hand = false
	c.next_spell = false
	c.cast = false
	c.swing_left = false
	c.swing_right = false
	c.turn = 0
	var p := w.player
	if not w.player_alive() or w.intro > 0: return
	var me := p.global_position
	goal = null
	var best := INF
	for en in w.enemies:
		if not en.visible: continue
		var d := me.distance_to(en.global_position)
		if d < best:
			best = d; goal = en.global_position
	for pk in w.pickups:
		var d: float = me.distance_to(pk.node.position)
		if pk.kind == "soul" and d < best * 0.7:
			best = d; goal = pk.node.position
	for g in w.gateways:
		if g.open_until > 0:
			goal = g.node.position; best = me.distance_to(goal)
	var roaming := goal == null
	if roaming:
		if _roam == null or w.time > _roam_until or me.distance_to(_roam) < 1.5:
			_roam = w.arena.random_open(w.rng, BODY + 0.2)
			_roam_until = w.time + 6
		goal = _roam
		best = me.distance_to(goal)
	var next := waypoint(w.arena, me, goal)
	var direct: bool = next == goal
	var to := next - me
	to.y = 0
	var off := p.forward().signed_angle_to(to, Vector3.UP) if to.length() > 0.01 else 0.0
	c.turn = clampf(off, -0.12, 0.12)
	var fighting := direct and not roaming and best < 3.0 and w.enemies.size() > 0
	if absf(off) < 0.6: c.move.y = 1.0 if not direct or best > (1.6 if fighting else 0.3) else 0.0
	if fighting:
		# sweep through the target and back
		if p.swing > 1.2: _sweep = -1.0
		elif p.swing < -1.2: _sweep = 1.0
		c.swing_left = _sweep > 0
		c.swing_right = _sweep < 0
	# drove for most of a second and got nowhere: back off sideways for a moment
	_check += dt
	if c.move.y > 0: _drove += dt
	if _check >= 1:
		if _drove > 0.7 and me.distance_to(_from) < 0.6:
			_escape = 0.5
			_escape_side = 1.0 if w.rng.randf() < 0.5 else -1.0
		_check = 0; _drove = 0; _from = me
	if _escape > 0:
		_escape -= dt
		c.move = Vector2(_escape_side, -0.6)
	# dodge bolts coming our way
	for s in w.shots:
		if s.from_player: continue
		var rel: Vector3 = me - s.node.position
		if rel.length() < 4 and s.vel.normalized().dot(rel.normalized()) > 0.9:
			c.dash = true
			c.move = Vector2(1, 0)
			break


# --- getting around the walls ---

# Can the body walk straight from a to b?
static func clear_way(arena: Arena, a: Vector3, b: Vector3) -> bool:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var n := int(d.length() / 0.4) + 1
	for i in range(1, n + 1):
		if arena.blocked(a + d * (float(i) / n), BODY - 0.1): return false
	return true


func _cell(p: Vector3) -> Vector2i:
	var gw: int = _arena.grid.w
	var gh: int = _arena.grid.h
	var c := Vector2i(clampi(int(p.x / _arena.cell), 0, gw - 1), clampi(int(p.z / _arena.cell), 0, gh - 1))
	for r in 6:                     # the nearest cell the body fits in
		for y in range(maxi(0, c.y - r), mini(gh, c.y + r + 1)):
			for x in range(maxi(0, c.x - r), mini(gw, c.x + r + 1)):
				if _free[y * gw + x]: return Vector2i(x, y)
	return c


func _center(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * _arena.cell, 0, (c.y + 0.5) * _arena.cell)


# Where to walk to get to `aim`: straight there if the way is clear, else the farthest point in
# sight along the shortest way around.
func waypoint(arena: Arena, me: Vector3, aim: Vector3) -> Vector3:
	if clear_way(arena, me, aim): return aim
	var gw: int = arena.grid.w
	var gh: int = arena.grid.h
	if _arena != arena:
		_arena = arena
		_steps_to = Vector2i(-99, -99)
		_free.resize(gw * gh)
		for y in gh:
			for x in gw: _free[y * gw + x] = 0 if arena.blocked(_center(Vector2i(x, y)), BODY) else 1
	var target := _cell(aim)
	if maxi(absi(target.x - _steps_to.x), absi(target.y - _steps_to.y)) > 1:
		_steps_to = target
		_flood(target, gw, gh)
	var c := _cell(me)
	if _steps[c.y * gw + c.x] < 0: return aim      # no way there
	var out := _center(c)
	for i in 40:
		var here := c
		for y in range(maxi(0, c.y - 1), mini(gh, c.y + 2)):
			for x in range(maxi(0, c.x - 1), mini(gw, c.x + 2)):
				var v := _steps[y * gw + x]
				if v >= 0 and v < _steps[here.y * gw + here.x]: here = Vector2i(x, y)
		if here == c: break
		c = here
		if i > 0 and not clear_way(arena, me, _center(c)): break
		out = _center(c)
	return out


func _flood(from: Vector2i, gw: int, gh: int) -> void:
	_steps.resize(gw * gh)
	_steps.fill(-1)
	var queue := PackedInt32Array([from.y * gw + from.x])
	_steps[queue[0]] = 0
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % gw
		var y := i / gw
		for o in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nx: int = x + o[0]
			var ny: int = y + o[1]
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh: continue
			var j := ny * gw + nx
			if _steps[j] >= 0 or not _free[j]: continue
			_steps[j] = _steps[i] + 1
			queue.append(j)
