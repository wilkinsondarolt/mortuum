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
	await _summoning()
	await _bumping()
	await _gateway()
	await _wizard_blinks()
	await _voices()
	await _hourglass()
	await _run_while_dying()
	await _title_menu()
	await _game_over_screen()
	await _ui()
	await _bot_walks_around_walls()
	await _skull_moves()
	await _enemies_move()
	await _level_rules()
	await _last_level()
	await _looks()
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


# The skull's arrival, on the original's clock.
func _summoning() -> void:
	main.seed = 1
	main.new_game(1)
	var w := main.world
	w.arena.doors.clear()
	var piled := 0
	var body_at := 0.0
	var head_at := 0.0
	var life_then := 0
	while w.time < 12.5:
		await ticks(1)
		piled = maxi(piled, w._stars.size())
		if w.player.visible and body_at == 0:
			body_at = w.time; life_then = w.life
		if body_at > 0 and w.player.model.head.visible and w.player.weapon_pivot.visible and head_at == 0: head_at = w.time
	check(piled == 13 and w._stars.is_empty(), "eight flashes and five more pile up, then go (%d)" % piled)
	check(absf(body_at - 11.6) < 0.05 and absf(head_at - body_at - 0.2) < 0.04, "the body comes at 11.6 s, its head and weapon 0.2 s later (%.2f, %.2f)" % [body_at, head_at])
	check(life_then == 1, "you recover while you are being summoned (life %d)" % life_then)
	main.new_game(1)
	main.world.skip_intro()
	await ticks(2)
	check(main.world.player.visible, "Enter skips it")


# Running into each kind of enemy, and being hit.
func _bumping() -> void:
	var got := {}
	for kind in ["nobody", "spearman", "crossbowman", "magician", "stab", "bolt", "standing"]:
		var w := await quiet_level(1)
		face_open(w, 6)
		var p := w.player
		p.weapon_pivot.position.y = 50             # only the bodies meet
		var ahead := p.forward()
		var from := p.global_position
		if kind in Enemy.STATS:
			w.spawn_enemy(kind, in_front(w, 2.5)).stun = INF
		if kind != "standing": p.controls.move = Vector2(0, 1)
		var back := false
		for i in 50:
			await ticks(1)
			if i == 20 and kind in ["stab", "bolt", "standing"]:
				w.hurt(1, -ahead)
				if kind == "stab": p.stop()
				if kind == "stab" and p.velocity.length() < 0.1: got.stopped = true
			if (p.global_position - from).dot(ahead) > 0.3 and p.velocity.dot(ahead) < -0.5: back = true
		p.controls.move = Vector2.ZERO
		got[kind] = [snappedf((p.global_position - from).dot(ahead), 0.1), back, p.stunned > 0]
	var free: float = got.nobody[0]
	check(got.spearman[0] < 2 and not got.spearman[1], "a spearman stops you %s" % str(got.spearman))
	check(got.crossbowman[0] > free - 1.0 and not got.crossbowman[1], "you push past a crossbowman %s, alone %s" % [got.crossbowman, got.nobody])
	check(got.magician[1], "a wizard throws you back %s" % str(got.magician))
	check(got.bolt[1] and not got.bolt[2] and not got.stab[1] and got.has("stopped"), "a hit sends you back with your controls, a stab stops you %s" % str([got.bolt, got.stab]))
	var w := await quiet_level(1)
	var at := w.arena.random_open(w.rng, 1.5, w.player.global_position, 4)
	var a := w.spawn_enemy("crossbowman", at + Vector3(-0.3, 0.1, 0))
	var b := w.spawn_enemy("spearman", at + Vector3(0.3, 0.1, 0))
	a.stun = INF; b.stun = INF
	await ticks(30)
	check(a.global_position.distance_to(b.global_position) > 0.6, "enemies don't walk through each other")
	main.new_game(1)
	w = main.world
	w.skip_intro()
	await ticks(3)
	for en in w.enemies.duplicate(): w.kill(en)
	var d: Dictionary = w.arena.doors[0]
	w.arena.doors.assign([d])
	var p := w.player
	p.global_position = d.pos + d.facing * 1.2 + Vector3(0, 0.05, 0)
	p.rotation.y = atan2(d.facing.x, d.facing.z)
	p.controls.move = Vector2(0, 1)
	var bounced := false
	for i in 60:
		await ticks(1)
		bounced = bounced or p.recoiling > 0
	p.controls.move = Vector2.ZERO
	check(bounced, "a door throws you back")
	check(absf(got.standing[0]) < 0.1, "standing still, a hit doesn't move you %s" % str(got.standing))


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
	for at in [9.0, 10.5, 12.5, 59.0, 70.5, 189.0, 190.5, 198.0]:
		w.time = at - 0.6
		w.hourglass = w.hourglass if at > 192 else 1 if at in [9.0, 10.5, 59.0, 70.5, 189.0, 190.5] else 2
		w.life = 1
		await ticks(40)
		seen[at] = w.hourglass
	check(seen.values() == [1, 2, 1, 1, 5, 1, 12, 12], "the hourglass shows every 10 s and stays once it has run out %s" % str(seen))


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


# The skull's animation: planted feet stay put, the weapon hand holds the weapon, and the body
# shows a dash, a spell, a blow and dying.
func _skull_moves() -> void:
	var w := await quiet_level(2)
	var p := w.player
	var rig: SkullRig = p.model
	var c := p.controls
	face_open(w, 9)
	var start := p.global_position
	await ticks(60)
	var still: bool = rig.feet[0].y < 0.08 and rig.feet[1].y < 0.08
	c.move = Vector2(0, 1)
	await ticks(20)
	var slid := 0.0
	var planted := 0
	var lifted := 0.0
	var was := []
	for i in 40:
		await ticks(1)
		var now: Array = rig.feet.map(func(f): return p.to_global(f))
		for f in 2:
			lifted = maxf(lifted, rig.feet[f].y)
			if not was.is_empty() and now[f].y < p.global_position.y + 0.07 and was[f].y < p.global_position.y + 0.07:
				slid += Vector2(now[f].x - was[f].x, now[f].z - was[f].z).length()
				planted += 1
		was = now
	c.move = Vector2.ZERO
	var ran := p.global_position.distance_to(start)
	check(still and ran > 4 and lifted > 0.15 and planted > 10 and slid / planted < 0.03,
		"the skull stands, then runs with planted feet that stay put (%.3f m a tick, body %.3f)" % [slid / maxi(1, planted), Player.SPEED / 60])

	p.global_position = w.arena.center
	var off := 0.0
	var twist := [0.0, 0.0]
	for kind in [1, 2, 3, 4]:
		p.set_weapon(kind)
		for hand in 2:
			c.swap_hand = true
			await ticks(1)
			c.swap_hand = false
			for i in 80:
				c.swing_left = i / 20 % 2 == 0
				c.swing_right = not c.swing_left
				await ticks(1)
				if i < 20: continue
				off = maxf(off, rig.hands[1 if p.hand > 0 else 0].distance_to(p.weapon_pivot.transform * p.weapon_node.position))
				twist = [minf(twist[0], rig.body.rotation.y), maxf(twist[1], rig.body.rotation.y)]
	c.swing_left = false; c.swing_right = false
	check(off < 0.08 and twist[0] < -0.4 and twist[1] > 0.4, "its hand stays on every weapon (%.2f m off at most) and its body turns into the swing" % off)

	p.set_weapon(1)
	await ticks(60)
	var upright := rig.body.rotation.x
	c.move = Vector2(0, 1); c.dash = true
	await ticks(1)
	c.dash = false
	await ticks(8)
	var dashed := rig.body.rotation.x
	c.move = Vector2.ZERO
	await ticks(50)
	w.soul = 50; w.spell = 1; c.cast = true
	await ticks(12)
	var casting: bool = rig.palm_glow.visible and rig.hands[0].y > 1.1 and rig.hands[0].z < -0.4
	c.cast = false
	await ticks(60)
	p.recoil(-p.forward())
	await ticks(6)
	var reeled := rig.body.rotation.x
	await ticks(60)
	w.time = 20; w.life = 6
	await ticks(100)
	var hunched := rig.body.rotation.x
	check(dashed < upright - 0.15 and casting and reeled > upright + 0.1 and hunched < upright - 0.15,
		"it leans into a dash, raises a hand to cast, reels from a blow and doubles up dying")
	var t := Time.get_ticks_usec()
	for i in 200: rig.update(1.0 / 60)
	var cost := (Time.get_ticks_usec() - t) / 200.0
	check(cost < 2000, "posing it takes %.2f ms" % (cost / 1000))


func click(at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	main._unhandled_input(e)


# The menus and the HUD: buttons under the pointer, the pause menu's three choices, and what the
# HUD notices by watching the world.
func _ui() -> void:
	main._show_title()
	var st := main.stage
	st.mouse = Vector2(140, 570)
	var on_start := st.hovered() == "START"
	st.mouse = Vector2(680, 520)
	var on_more := st.hovered() == "More..."
	st.mouse = Vector2(400, 300)
	check(on_start and on_more and st.hovered() == "", "the title's buttons know when the pointer is over them")

	var w := await quiet_level(1)
	var hud := main.hud
	await ticks(3)
	var calm: bool = hud._hurt == 0 and not hud._low(w) and hud._ready_flash[2] == 0
	w.life = 5
	w.soul = 11
	await ticks(3)
	check(calm and hud._hurt > 0 and hud._low(w) and hud._ready_flash[2] > 0 and hud._ready_flash[3] == 0,
		"the HUD notices a wound, low life and a spell coming within reach")

	key(KEY_ESCAPE)
	var paused: bool = w.paused and hud.pause_sel == 0
	var at := w.time
	await ticks(5)
	var frozen := w.time == at
	key(KEY_DOWN)
	key(KEY_ENTER)
	var helped: bool = main.help and hud.pause_sel == 1
	key(KEY_ESCAPE)
	var back: bool = not main.help and w.paused
	var buttons := hud.pause_rects(hud.get_viewport_rect().size)
	click(buttons[0].position - Vector2(20, 20))
	var missed := w.paused
	click(buttons[0].get_center())
	var resumed := not w.paused
	key(KEY_ESCAPE)
	var high := main.high_score
	click(buttons[2].get_center())
	await ticks(2)
	check(paused and frozen and helped and back and missed and resumed and main.scene == "title" and main.world == null and main.high_score == high,
		"the pause menu resumes, shows the help, and quits to the title without scoring")


# The enemies' animation: hands on what they carry, a pose for each thing they do, and a body that
# falls over, lies there and goes away.
func _enemies_move() -> void:
	var bad := []
	var feet_slid := 0.0
	var planted := 0
	var flat := true
	var gone := true
	var upright := true
	for kind in ["spearman", "crossbowman", "magician"]:
		var w := await quiet_level(2)
		w.player.invulnerable = INF
		var en := w.spawn_enemy(kind, w.arena.random_open(w.rng, 1.5, w.player.global_position, 8))
		var rig: EnemyRig = en.model
		en.aggro = -100; en.cooldown = INF; en.charge = -100000
		en._timers["blink_at"] = INF
		var was := []
		for i in 150:
			await ticks(1)
			if i < 40: continue
			if absf(rig.body.rotation.x) > 0.5: upright = false
			var now: Array = rig.feet.map(func(f): return en.to_global(f))
			for f in 2:
				# turning on the spot moves a foot too: count only straight walking
				if not was.is_empty() and rig.feet[f].y < 0.06 and was[2 + f] < 0.06 and absf(angle_difference(en.rotation.y, was[4])) < 0.002:
					feet_slid += Vector2(now[f].x - was[f].x, now[f].z - was[f].z).length()
					planted += 1
			was = now + [rig.feet[0].y, rig.feet[1].y, en.rotation.y]
		var rest: Vector3 = rig.item.position
		var held: bool = rig.hands[1].distance_to(rig.item.position) < 0.2
		en.shout(0.48)
		await ticks(16)
		if not held or rig.item.position.y < rest.y + 0.15: bad.append(kind + " shout")
		await ticks(40)
		match kind:
			"spearman":
				en.state = "charge"; en.state_time = 1.1; en.poked = true
				await ticks(25)
				if absf(rig.item.rotation.x) > 0.25 or rig.hands[0].distance_to(rig.item.transform * Vector3(0, 0, -0.42)) > 0.15: bad.append("charge")
			"crossbowman":
				en.state = "aim"; en.state_time = 0.7; en.target_at = w.player.global_position + Vector3.UP
				await ticks(36)
				if rig.item.position.y < 1.1 or not rig.bolt.visible: bad.append("aim")
				await ticks(10)
				if rig.bolt.visible: bad.append("shot")
			"magician":
				var orb: float = rig.orb.scale.x
				en._start_cast(2)
				await ticks(38)
				if rig.orb.scale.x < orb + 0.3 or rig.item.position.y < rest.y + 0.1: bad.append("cast")
		await ticks(60)
		var lean: float = rig.body.rotation.x
		en.wound(95, en.global_transform.basis.z, 3)
		await ticks(7)
		if rig.body.rotation.x < lean + 0.1: bad.append(kind + " reel")
		w.kill(en)
		await ticks(70)
		if not is_instance_valid(rig) or rig.global_transform.basis.y.normalized().y > 0.2: flat = false
		await ticks(100)
		if is_instance_valid(rig) or not w.fallen.is_empty(): gone = false
	check(upright and planted > 20 and feet_slid / maxi(1, planted) < 0.02, "enemies walk on planted feet (%.3f m a tick)" % (feet_slid / maxi(1, planted)))
	check(bad.is_empty(), "they shout, charge, aim, shoot, cast and reel %s" % str(bad))
	check(flat and gone, "the dead topple, lie there and sink away")


# What changes from level to level: weapons found, tougher foes, and what the wizards' bolts do.
func _level_rules() -> void:
	var theirs := ProjectSettings.globalize_path("res://").path_join("../godot/game/levels.gd")
	if FileAccess.file_exists(theirs):
		check(FileAccess.get_file_as_string(theirs) == FileAccess.get_file_as_string("res://game/levels.gd"), "the 2D and the 3D game have the same levels.gd")
	var got := []
	for level in [1, 3, 5]:
		var w := await quiet_level(level)
		var best := 1
		for n in [2, 3]:
			w.choose_weapon(n)
			best = maxi(best, w.weapon)
		got.append([best, w.found != ""])
	check(got == [[1, false], [2, true], [3, true]], "the mace is found on level 3, the axe on level 5 %s" % str(got))
	var after := []
	for shot in [[1, "spell"], [1, "spell2"], [5, "spell2"], [6, "spell"], [10, "spell"], [10, "spell2"]]:
		var w := await quiet_level(shot[0])
		w.victory = true
		w.soul = 100; w.muscle = 4; w.shield = 1; w.shield_timer = INF; w.life = 1
		w.shoot(shot[1], w.player.global_position + Vector3(0, 0.95, 0), Vector3(0.01, 0, 0), 1, w)
		await ticks(2)
		after.append([w.life, w.muscle, w.soul, w.player.stunned > 2])
	var drained: int = after[3][2]
	after[3][2] = 0
	check(after == [[2, 4, 100, false], [3, 4, 100, false], [1, 3, 100, false], [1, 4, 0, false], [3, 4, 100, false], [4, 4, 100, true]]
		and drained >= 50 and drained <= 90, "wizards' bolts hurt, then weaken (5-9), drain souls (6-9) and fling you about (10) %s" % str(after))
	var w := await quiet_level(2)
	var wall := Vector3.ZERO
	for x in range(2, int(Arena.SIZE.x) - 2):
		for z in range(2, int(Arena.SIZE.y) - 2):
			if wall == Vector3.ZERO and w.arena.is_wall(Vector3(x, 1, z)): wall = Vector3(x, 1, z)
	w.shoot("spell", wall, Vector3(0, 0, 0.001), 1, w)
	w.shoot("bolt", wall, Vector3(0, 0, 0.001), 1, w)
	await ticks(3)
	check(wall != Vector3.ZERO and w.count("spell") == 1 and w.count("bolt") == 0, "a wall stops a crossbow bolt but not a wizard's")
	var open := w.arena.random_open(w.rng, 1.0, w.player.global_position, 8) + Vector3(0, 1, 0)
	for k in ["spell", "spell2"]: w.shoot(k, open, Vector3(0, 0, 0.001), 1, w)
	await ticks(2)
	check(w.count("spell2") == 0, "the wizards' two kinds of bolt cancel out")


# Level 10 ends only when the three wizards are dead: no Gate, and Apocalypse leaves them standing.
func _last_level() -> void:
	main.seed = 3
	main.new_game(10)
	var w := main.world
	w.intro = 0.001
	await ticks(3)
	w.player.invulnerable = INF
	var c := w.player.controls
	w.spawn_enemy("crossbowman", w.arena.random_open(w.rng, 0.8, w.player.global_position, 6))
	w.soul = 120
	w.spell = 4
	c.cast = true
	await ticks(2)
	c.cast = false
	await ticks(2)
	var no_gate := w.gateways.is_empty() and w.soul == 120
	w.spell = 3
	c.cast = true
	await ticks(2)
	c.cast = false
	await ticks(2)
	var stand := w.enemies.size() == 3 and w._count_kind("magician") == 3 and w.score == 0
	var helped := {}
	for i in 60 * 120:
		w.life = 1
		if w._count_kind("crossbowman"): helped.bow = true
		if not w.angels.is_empty(): helped.angel = true
		if helped.size() == 2: break
		await ticks(1)
	check(no_gate and stand and helped.size() == 2, "level 10: no Gate, Apocalypse spares the wizards, and they summon help %s" % str([no_gate, stand, helped]))
	for en in w.enemies.duplicate(): w.kill(en)
	w.time = maxf(w.time, 6)
	await ticks(3)
	check(w.victory and w.gateways.size() == 1, "killing them opens the gateway home")


# V switches the look in the middle of a level: the skull, its weapon and the light are rebuilt in
# the other look, and the game goes on. (The test does not keep the choice.)
func _looks() -> void:
	var w := await quiet_level(2)
	var was := Models.king
	for i in 2:
		var old: SkullRig = w.player.model
		main._restyle(false)
		await ticks(20)
		var rig: SkullRig = w.player.model
		var cloaks := rig.find_children("Cloak", "MeshInstance3D", true, false)
		var hair := rig.find_children("Hair", "MeshInstance3D", true, false)
		var snow := w.arena.find_children("Snow", "", false, false).filter(func(n): return not n.is_queued_for_deletion())
		var rebuilt := rig != old and not is_instance_valid(old) and w.player.weapon_node != null and cloaks.size() == 1
		var dressed := hair.size() == (1 if Models.king else 0) and snow.size() == (1 if Models.king else 0)
		check(rebuilt and dressed,
			"V switches to the %s look in a level" % ("king's" if Models.king else "1995"))
	check(Models.king == was, "and back")
	# the sounds go with it, where tools/sound_king.py has made the king's (22 kHz, the 1995 ones 11)
	if FileAccess.file_exists(main.data.dir.path_join("sounds_king/01_hit1.wav")):
		var rates := []
		for i in 2:
			main._restyle(false)
			rates.append([Models.king, (main.streams["hit1"] as AudioStreamWAV).mix_rate, (w.sounds["hit1"] as AudioStreamWAV).mix_rate])
		var ok := rates.all(func(r): return r[1] == r[2] and r[1] == (22050 if r[0] else 11025))
		check(ok, "and the sounds with it")

