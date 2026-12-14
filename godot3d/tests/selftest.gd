# Checks that play real situations with real physics, without a window:
#   godot --headless --path godot3d --fixed-fps 60 -- --selftest
# Prints ok / FAIL per check and exits with 1 if any failed.
extends Node

var main: Main
var failed := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok: failed += 1


func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame


# A level with the summoning skipped, no one spawning, and the player standing still.
func quiet_level(level: int, seed := 1) -> World:
	main.seed = seed
	main.new_game(level)
	var w := main.world
	w.intro = 0.001
	await ticks(3)
	w.arena.doors.clear()
	for en in w.enemies.duplicate(): w.kill(en)
	for p in w.pickups.duplicate(): w._remove_pickup(p)
	w.life = 1
	return w


func in_front(w: World, dist: float) -> Vector3:
	return w.player.global_position + w.player.forward() * dist + Vector3(0, 0.1, 0)


# Turn the skull until open floor stretches `dist` ahead of it, so what the test puts there can move.
func face_open(w: World, dist: float) -> void:
	for i in 32:
		var p := in_front(w, dist)
		if not w.arena.blocked(p, 0.8) and w.arena.clear_line(w.player.global_position, p): return
		w.player.rotation.y += TAU / 32


func run(m: Main) -> void:
	main = m
	main.scripted = true
	await _levels()
	await _blade_kills()
	await _spearman_pokes()
	await _bolts()
	await _gateway()
	print("all passed" if failed == 0 else "%d failed" % failed)
	get_tree().quit(1 if failed else 0)


func _levels() -> void:
	var bad := []
	for level in range(1, 11):
		main.seed = level
		main.new_game(level)
		var w := main.world
		await ticks(2)
		var walls := w.arena.get_child_count()
		var doors_ok := w.arena.doors.size() == (0 if level == 10 else w.arena.doors.size()) and (level == 10 or w.arena.doors.size() >= 2)
		var spawn_ok := not w.arena.blocked(w.player.global_position, 0.4)
		var doors_open := true
		for d in w.arena.doors:
			if w.arena.blocked(d.pos, 0.4): doors_open = false
		if walls < 5 or not doors_ok or not spawn_ok or not doors_open:
			bad.append("%d (walls %d, doors %d, spawn %s, door floor %s)" % [level, walls, w.arena.doors.size(), spawn_ok, doors_open])
		if level == 10 and w.enemies.size() != 3: bad.append("10 has %d magicians" % w.enemies.size())
	check(bad.is_empty(), "every level builds, with open floor at the start and at each door %s" % str(bad))


func _blade_kills() -> void:
	for kind in ["crossbowman", "spearman"]:
		var w := await quiet_level(2)
		face_open(w, 1.7)
		var en := w.spawn_enemy(kind, in_front(w, 1.7))
		en.cooldown = 1000                         # no shooting back
		en.aggro = -100                            # no charging
		var c := w.player.controls
		var sweep := 1
		var blows := 0
		for i in 600:
			if not is_instance_valid(en) or not w.enemies.has(en): break
			var before := en.wounds
			if w.player.swing > 1.3: sweep = -1
			elif w.player.swing < -1.3: sweep = 1
			c.swing_left = sweep > 0
			c.swing_right = sweep < 0
			# keep it in reach
			en.global_position = Vector3(in_front(w, 1.7).x, en.global_position.y, in_front(w, 1.7).z)
			await ticks(1)
			if is_instance_valid(en) and en.wounds > before: blows += 1
		c.swing_left = false; c.swing_right = false
		check(not is_instance_valid(en) or not w.enemies.has(en), "sweeping the sword kills a %s (%d wounding blows)" % [kind, blows])


func _spearman_pokes() -> void:
	var w := await quiet_level(3)
	face_open(w, 3.5)
	var en := w.spawn_enemy("spearman", in_front(w, 3.5))
	en.aggro = 10
	var hurt := false
	for i in 600:
		await ticks(1)
		if w.shield < 4 or w.life > 1:
			hurt = true; break
	check(hurt, "a bold spearman charges and pokes the skull")


func _bolts() -> void:
	# standing still, a bolt hurts
	var w := await quiet_level(4)
	face_open(w, 7)
	var from := in_front(w, 7) + Vector3(0, 0.95, 0)
	w.shoot("bolt", from, (w.player.global_position + Vector3(0, 0.95, 0) - from).normalized(), 14, w)
	await ticks(60)
	check(w.shield == 3, "a crossbow bolt hits a skull that stands still")
	# jumping over it
	w = await quiet_level(4)
	face_open(w, 7)
	from = in_front(w, 7) + Vector3(0, 0.95, 0)
	w.shoot("bolt", from, (w.player.global_position + Vector3(0, 0.95, 0) - from).normalized(), 14, w)
	var c := w.player.controls
	await ticks(16)
	c.jump = true
	await ticks(1)
	c.jump = false
	await ticks(60)
	check(w.shield == 4, "jumping clears a crossbow bolt")
	# dashing through it
	w = await quiet_level(4)
	face_open(w, 7)
	from = in_front(w, 7) + Vector3(0, 0.95, 0)
	w.shoot("bolt", from, (w.player.global_position + Vector3(0, 0.95, 0) - from).normalized(), 14, w)
	c = w.player.controls
	await ticks(24)
	c.dash = true
	c.move = Vector2(0, 1)
	await ticks(1)
	c.dash = false
	await ticks(12)
	c.move = Vector2.ZERO
	await ticks(40)
	check(w.shield == 4, "dashing through a crossbow bolt")


func _gateway() -> void:
	var w := await quiet_level(5)
	face_open(w, 6)
	w.soul = 100
	w.spell = 4
	var c := w.player.controls
	c.cast = true
	await ticks(1)
	c.cast = false
	await ticks(150)
	var opened: bool = not w.gateways.is_empty() and w.gateways[0].open_until > 0
	if opened:
		var g: Node3D = w.gateways[0].node
		w.player.global_position = Vector3(g.position.x, w.player.global_position.y, g.position.z)
	await ticks(200)
	check(opened and main.world != w and main.world.level == 6, "the Gate spell opens a gateway that leads to the next level")
