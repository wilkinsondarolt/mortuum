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
	await _wizard_blinks()
	await _voices()
	await _hourglass()
	await _run_while_dying()
	await _title_menu()
	await _game_over_screen()
	await _bot_walks_around_walls()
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


func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	main._unhandled_input(e)


func _wizard_blinks() -> void:
	var w := await quiet_level(6)
	var en := w.spawn_enemy("magician", w.arena.random_open(w.rng, 0.7, w.player.global_position, 4))
	var from := en.global_position
	en._start_cast(1)
	var vanished := false
	for i in 240:
		await ticks(1)
		if not en.visible: vanished = true
		if vanished and en.visible: break
	var shape: CollisionShape3D = en.get_node("CollisionShape3D")
	check(vanished and en.visible and en.state != "blink" and not shape.disabled and en.global_position.distance_to(from) > 0.5,
		"a wizard blinks away and comes back somewhere else")


func _voices() -> void:
	var w := await quiet_level(6)
	var kinds := { spearman = false, crossbowman = false, magician = false }
	for i in 4:
		for kind in kinds: w.spawn_enemy(kind, w.arena.random_open(w.rng, 0.7, w.player.global_position, 5))
	w.time = 16
	for i in 60 * 40:
		w.life = 1
		await ticks(1)
		for en in w.enemies:
			if en.shouting > 0: kinds[en.kind] = true
		if not kinds.values().has(false): break
	check(not kinds.values().has(false), "spearmen and crossbowmen shout, wizards chant %s" % str(kinds))


func _hourglass() -> void:
	var w := await quiet_level(3)
	var seen := {}
	for at in [9.0, 10.5, 12.5, 59.0, 70.5, 309.0, 310.5, 318.0]:
		w.time = at - 0.6
		w.hourglass = w.hourglass if at > 312 else 1 if at in [9.0, 10.5, 59.0, 70.5, 309.0, 310.5] else 2
		w.life = 1
		await ticks(40)
		seen[at] = w.hourglass
	check(seen.values() == [1, 2, 1, 1, 4, 1, 12, 12], "the hourglass shows every 10 s and stays once it has run out %s" % str(seen))


func _run_while_dying() -> void:
	var w := await quiet_level(4)
	face_open(w, 5)
	var from := w.player.global_position
	var yaw := w.player.rotation.y
	var c := w.player.controls
	w.life = 6
	await ticks(2)
	c.move = Vector2(0, 1)
	c.swing_left = true
	await ticks(50)
	var ran := w.player.global_position.distance_to(from)
	var swung := w.player.swing > 0.5
	c.turn = 0.05
	await ticks(5)
	c.turn = 0
	check(w.dying > 0 and ran > 2 and swung and absf(w.player.rotation.y - yaw) > 0.1, "you can run, turn and swing while dying (%.1f m)" % ran)
	c.move = Vector2.ZERO
	c.swing_left = false
	# the game ends at the next 13 s mark after the body bursts
	while w.gone < 0: await ticks(1)
	var expect := (floori(w.gone / 13) + 1) * 13.0
	var last := w.time
	for i in 60 * 14:
		if main.scene != "level": break
		last = w.time
		await ticks(1)
	check(main.scene == "over" and absf(last - expect) < 0.1, "the game ends at the next 13 s mark after death (%.1f s)" % last)


func _title_menu() -> void:
	main._show_title()
	var st := main.stage
	st.click(Vector2(500, 570))
	var controls := st.page == 1
	st.click(Vector2(670, 570))
	var help := st.page == 2
	for i in 12: st.click(Vector2(680, 520))
	var last := st.page == 14
	st.click(Vector2(680, 520))
	var wrapped := st.page == 2
	check(controls and help and last and wrapped, "CONTROLS, HELP and More... turn the title's pages")
	st.mouse = Vector2(400, 300)
	for i in 120: st.tick()
	var flashes := st.count("flash")
	st.click(Vector2(400, 300))
	var balls := st.count("fireball")
	var skulls := st.count("skull 2")
	var burst := false
	for i in 60:
		st.tick()
		if st.count("Explode") > 0: burst = true
	check(main.scene == "title" and flashes > 0 and balls == 4 and burst and skulls == 4, "the title's pointer sparks, and a click calls four fireballs that burst")
	var ignored := true
	for k in [KEY_1, KEY_2, KEY_4, KEY_9, KEY_0]:
		key(k)
		if main.scene != "title": ignored = false
	key(KEY_3)
	var three := main.scene == "level" and main.world.level == 3
	main._show_title()
	key(KEY_5)
	check(ignored and three and main.world.level == 5, "only 3 and 5 start at a later level")
	main._show_title()
	st.click(Vector2(140, 570))
	for i in 150: st.tick()
	var waiting := main.scene == "title"
	for i in 60:
		if main.scene == "title": st.tick()
	var started := main.scene == "level" and main.world.level == 1
	main._show_title()
	st.click(Vector2(320, 570))
	check(waiting and started and main.quitting, "START begins the game after its 4 s fanfare, QUIT quits")
	await ticks(1)


func _game_over_screen() -> void:
	var w := await quiet_level(2)
	w.kills = 0
	w.finished.emit(false)
	await ticks(2)
	var st := main.stage
	var stars := st.sprites.filter(func(s): return s.kind.begins_with("star"))
	var before := stars.map(func(s): return Vector2(s.x, s.y))
	for i in 300: st.tick()
	var moved := 0
	var inside := true
	for i in stars.size():
		if before[i] != Vector2(stars[i].x, stars[i].y): moved += 1
		if stars[i].x < 0 or stars[i].x > 800 or stars[i].y < 0 or stars[i].y > 600: inside = false
	key(KEY_SPACE)
	check(stars.size() == 87 and moved > 80 and inside and main.scene == "title", "the game-over stars drift and wrap (%d of %d), Space goes back to the title" % [moved, stars.size()])


# Every level: the demo bot reaches spots all over the crypt, whatever walls are in between.
func _bot_walks_around_walls() -> void:
	var missed := []
	for level in range(1, 11):
		var w := await quiet_level(level)
		w.victory = true              # with its wizards gone, level 10 would open the way out
		var bot := Bot.new()
		for n in 3:
			var aim := w.arena.random_open(w.rng, 0.8, w.player.global_position, 12)
			bot._roam = aim
			bot._roam_until = INF
			var there := false
			for i in 60 * 15:
				w.life = 1
				for en in w.enemies.duplicate(): w.kill(en, "apocalypse")
				for p in w.pickups.duplicate(): w._remove_pickup(p)
				if bot._roam != aim: there = true; break
				bot.drive(w, w.player.controls, 1.0 / 60)
				await ticks(1)
			if not there: missed.append("level %d: %s" % [level, aim])
	check(missed.is_empty(), "the bot finds its way around the walls of every level %s" % str(missed))
