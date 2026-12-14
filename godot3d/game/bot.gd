# A simple player for --demo and the self-test: goes for the nearest enemy (or soul, or open
# gateway), turns to face it, and sweeps the blade back and forth through it.
class_name Bot
extends RefCounted

var _sweep := 1.0
var _t := 0.0


func drive(w: World, c: Player.Controls, dt: float) -> void:
	_t += dt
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
	if not w.player_alive(): return
	var me := p.global_position
	var goal = null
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
	if goal == null:
		c.move = Vector2(0, 0.3)
		c.turn = 0.02
		return
	var to: Vector3 = goal - me
	to.y = 0
	var off := p.forward().signed_angle_to(to, Vector3.UP)
	c.turn = clampf(off, -0.12, 0.12)
	var fighting := best < 3.0 and w.enemies.size() > 0
	if absf(off) < 0.6: c.move.y = 1.0 if best > (1.6 if fighting else 0.3) else 0.0
	if fighting:
		# sweep through the target and back
		if p.swing > 1.2: _sweep = -1.0
		elif p.swing < -1.2: _sweep = 1.0
		c.swing_left = _sweep > 0
		c.swing_right = _sweep < 0
	# dodge bolts coming our way
	for s in w.shots:
		if s.from_player: continue
		var rel: Vector3 = me - s.node.position
		if rel.length() < 4 and s.vel.normalized().dot(rel.normalized()) > 0.9:
			c.dash = true
			c.move = Vector2(1, 0)
			break
