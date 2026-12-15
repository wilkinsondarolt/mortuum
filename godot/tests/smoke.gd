# Quick checks of the rules, without a window:
#   godot --headless --path godot --script res://tests/smoke.gd
# Exits with 1 if any check fails.
extends SceneTree

var data: GameData
var failed := 0


func _init() -> void:
	data = GameData.new(GameData.find_dir())
	_corners()
	_timers_reset()
	_crossbowmen_bleed()
	_replays()
	_title_menu()
	_nothing_stays_in_walls()
	_title_animates()
	_hourglass()
	_gateway_exit()
	_game_over_stars()
	_run_while_dying()
	_voices()
	_chants_are_heard()
	_summoning()
	_bumping_into_enemies()
	_death_to_game_over()
	_level_keys()
	_weapons_found()
	_wizard_spells()
	_last_level()
	_level_progress()
	print("all passed" if failed == 0 else "%d failed" % failed)
	quit(1 if failed else 0)


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok: failed += 1


func level(n: int, seed := 1) -> Mortuum:
	var g := Mortuum.new(data)
	g.persist = false
	g.muted = true
	g.rng.seed = seed
	g.new_game(n)
	while g.body == null: step(g, ["Enter"], 1)
	return g


func step(g: Mortuum, keys: Array, n: int) -> void:
	for i in n:
		var k := {}
		for key in keys: k[key] = true
		Brain.apply_keys(g, k)
		g.update()


func clear_enemies(g: Mortuum) -> void:
	g.rules.troops_every = 1 << 40
	g.rules.wizards_every = 1 << 40
	for e in g.enemies(): e.dead = true


# Keep enemies away and the body healthy, so only the walls matter. (Spawning goes on.)
func calm(g: Mortuum) -> void:
	for e in g.enemies(): e.dead = true
	for n in g.all("nascent"): n.dead = true
	for p in g.all("enemy spell") + g.all("enemy spell 2") + g.all("crossbow bolt"): p.dead = true
	g.life = 1


# Drive into each corner, grind against it while turning, then it must still be able to get away.
func _corners() -> void:
	var stuck := 0
	for trial in 40:
		var g := level(1 + trial % 10, trial)
		clear_enemies(g)
		var b := g.body
		b.dir = [4, 12, 20, 28][trial % 4]
		for i in 6:
			calm(g); step(g, ["ArrowUp"], 100)
		calm(g)
		step(g, ["ArrowUp", "ArrowLeft" if trial % 8 < 4 else "ArrowRight"], 30 + (trial * 7) % 60)
		var sx := b.x
		var sy := b.y
		var away := 0.0
		for t in 32:
			calm(g)
			step(g, ["ArrowLeft"], 12); step(g, ["ArrowUp"], 50)
			step(g, [], 3); step(g, ["ArrowDown"], 50); step(g, [], 3)
			away = max(away, Vector2(b.x - sx, b.y - sy).length())
			if away > 15 or g.leaving: break
		if away <= 15 and not g.leaving: stuck += 1
	check(stuck == 0, "the body never gets stuck in a corner (%d of 40 did)" % stuck)


# Times kept on the level clock must not survive into the next level, whose clock starts at 0.
func _timers_reset() -> void:
	var g := level(1)
	g.t = 150000
	g.recoil(true)
	g.glow()
	g.start_level(2)
	check(g.controls_back == 0 and g.glow_until == 0, "a new level clears the knock-back and glow timers")


# A blade swung through a crossbowman wounds it and, soon enough, kills it.
func _crossbowmen_bleed() -> void:
	var g := level(2)
	clear_enemies(g)
	var en := g.add("crossbowman", g.body.x + 28, g.body.y)
	g.init_enemy(en)
	var hurt := 0
	for i in 1500:
		if en.dead: break
		en.x = g.body.x + 28; en.y = g.body.y; en.speed = 0
		var before := en.wounds
		step(g, ["KeyQ" if i % 30 < 15 else "KeyE", "ArrowLeft"], 1)
		if en.wounds > before: hurt += 1
	check(hurt > 0 and en.dead, "the sword wounds and kills a crossbowman (%d wounding blows)" % hurt)


# The same seed plays the same game, which training and --seed replays depend on.
func _replays() -> void:
	var w = JSON.parse_string(FileAccess.get_file_as_string("res://ai/best.json")).weights if FileAccess.file_exists("res://ai/best.json") else []
	var a := Brain.play_game(Mortuum.new(data), w, 7, 1)
	var b := Brain.play_game(Mortuum.new(data), w, 7, 1)
	check(a == b and a.seconds > 0, "a seeded AI game replays exactly (%d kills, total %d)" % [a.kills, a.total])


# The title screen's buttons and keys do what the original's do.
func _title_menu() -> void:
	var fresh := func() -> Mortuum:
		var g := Mortuum.new(data)
		g.persist = false
		g.muted = true
		return g
	var g: Mortuum = fresh.call()
	g.title_click(140, 570)
	step(g, [], 1)
	var waiting: bool = g.scene == "title" and g.title_colors.get("START") == Mortuum.TITLE_HIGHLIGHT
	step(g, [], Mortuum.TITLE_START_DELAY / Mortuum.TICK)
	check(waiting and g.scene == "level" and g.level == 1, "START lights up, then starts level 1")
	g = fresh.call()
	g.pressed["KeyS"] = true
	g.update()
	step(g, [], Mortuum.TITLE_START_DELAY / Mortuum.TICK)
	check(g.scene == "level", "S starts the game like START")
	g = fresh.call()
	g.title_click(320, 570)
	var by_click: bool = g.quit
	g = fresh.call()
	g.pressed["KeyQ"] = true
	g.update()
	check(by_click and g.quit, "QUIT and Q quit")
	g = fresh.call()
	g.title_click(680, 520)
	var more_ignored: bool = g.title_page == 1
	g.title_click(670, 570)
	var story: bool = g.title_page == 2 and g.title_colors.get("HELP") == Mortuum.TITLE_HIGHLIGHT
	var pages := [g.title_page]
	for i in 13:
		g.title_click(680, 520)
		pages.append(g.title_page)
	g.title_click(500, 570)
	check(more_ignored and story and pages.slice(0, 13) == range(2, 15) and pages[13] == 2 and g.title_page == 1,
		"HELP shows the story, More... pages through 3-14 and wraps, CONTROLS goes back")


# Let the AI play a minute of each level: no one may stay in a wall for a whole second.
func _nothing_stays_in_walls() -> void:
	var w = JSON.parse_string(FileAccess.get_file_as_string("res://ai/best.json")).weights if FileAccess.file_exists("res://ai/best.json") else []
	var brain := Brain.new(w)
	var stuck := []
	for lvl in range(1, 11):
		var g := level(lvl, lvl)
		var keys := {}
		var inside := {}
		for tick in 50 * 60:
			if g.scene != "level" or g.level != lvl: break
			if g.body: brain.drive(g, keys)
			Brain.apply_keys(g, keys)
			g.update()
			for e in g.ents:
				if e.dead or not (e.kind in ["spearman", "crossbowman", "magician", "body"]): continue
				if g.wall_overlap(e) == 0:
					inside.erase(e); continue
				inside[e] = inside.get(e, 0) + 1
				if inside[e] == 50: stuck.append("%s on level %d" % [e.kind, lvl])
	check(stuck.is_empty(), "nothing stays in a wall for a second (%s)" % (", ".join(stuck) if stuck else "none did"))


# The title moves: the logo cycles colours, the sparkle runs its path, the ball follows the
# pointer and trails sparks, a click's fireballs burst on it, the corner skulls watch it.
func _title_animates() -> void:
	var g := Mortuum.new(data)
	g.persist = false
	g.muted = true
	var spark: Ent = g.all("Active object 4")[0]
	var sx := spark.x
	var colours := {}
	g.mouse = Vector2(400, 330)
	for i in 100:
		step(g, [], 1)
		colours[g.logo_color] = true
	var trail := g.count("flash")
	var skull: Ent = g.all("skull 2")[0]
	g.title_click(400, 330)
	var balls := g.count("fireball")
	var burst := 0
	for i in 50:
		step(g, [], 1)
		burst = max(burst, g.count("Explode"))
	check(colours.has(0x0000ff) and colours.has(0x808080) and spark.x != sx and g.cursor.x == 400 and trail > 0
		and balls == 4 and g.count("fireball") == 0 and burst > 0
		and skull.dir == Mortuum.dir_to(skull.x, skull.y, 400, 330),
		"the title animates: logo colours, sparkle, pointer trail, fireballs, skulls")


# The hourglass shows up every 10 s, fuller each time, and goes at the next 3 s mark; at 30 s
# both timers fire together and it does not show at all, as in the original.
func _hourglass() -> void:
	var g := level(1)
	clear_enemies(g)
	var seen := []
	while g.t < 55000 and g.scene == "level":
		step(g, [], 1)
		if g.t % 1000 == 0: seen.append(g.hourglass)
	check(seen.size() >= 52 and seen.slice(8, 12) == [1, 2, 2, 1] and seen[19] == 2 and seen[20] == 1
		and seen[29] == 1 and seen.slice(39, 42) == [3, 3, 1],
		"the hourglass fills and shows briefly every 10 s")


# Stepping into an open gate hides the body, and the level changes when the gate has opened.
func _gateway_exit() -> void:
	var g := level(1)
	clear_enemies(g)
	var gw := g.add("gateway", g.body.x, g.body.y)
	gw.speed = 0
	var n := 0
	while g.level == 1 and n < 1000:
		step(g, [], 1); n += 1
	check(g.level == 2 and n < 300, "entering an opening gate leads to the next level when it has opened (%d ticks)" % n)


# The game-over screen's stars (87 of them) drift and wrap round the screen; the flourish plays once.
func _game_over_stars() -> void:
	var g := Mortuum.new(data)
	g.persist = false
	g.muted = true
	g.game_over(false)
	var stars := g.ents.filter(func(e): return e.kind.begins_with("star"))
	var start := stars.map(func(e): return Vector2(e.x, e.y))
	var flourish := g.count("Active object 3")
	step(g, [], 50 * 20)
	var moved := 0
	var inside := true
	for i in stars.size():
		if Vector2(stars[i].x, stars[i].y) != start[i]: moved += 1
		if stars[i].x < 0 or stars[i].x > 800 or stars[i].y < 0 or stars[i].y > 600: inside = false
	check(stars.size() == 87 and moved == stars.size() and inside and flourish == 1 and g.count("Active object 3") == 0,
		"the game-over stars drift and wrap, the flourish plays once")


# A full life meter starts the death throes, but you keep control until the body bursts.
func _run_while_dying() -> void:
	var g := level(1)
	clear_enemies(g)
	step(g, [], 50 * 18)      # past the summoning weakness
	g.life = 6
	step(g, [], 1)
	var dying := g.dying > 0
	var b := g.body
	var at := Vector2(b.x, b.y)
	step(g, ["ArrowUp", "ArrowLeft"], 100)
	var moved := Vector2(b.x, b.y).distance_to(at)
	step(g, [], 50 * 6)
	check(dying and moved > 20 and g.body == null, "you can run around while dying (%.0f px), then the body bursts" % moved)


# Enemies shout now and then, wizards mutter, and a slain wizard says its last word.
func _voices() -> void:
	var heard := {}
	for lvl in [3, 6]:
		var g := level(lvl, lvl)
		g.muted = false
		for x in [150, 650]: g.add("magician", x, 150)
		for i in 50 * 90:
			if g.scene != "level": break
			g.life = 1
			g.update()
			for snd in g.sounds: heard[snd] = true
			g.sounds.clear()
		var m := g.add("magician", 300, 300)
		g.kill(m)
		for snd in g.sounds: heard["last word: " + snd] = true
	var spear := ["diehell", "gethim", "dontlet", "watchout", "surround"].any(func(n): return heard.has(n))
	var bow := ["die", "hesmine", "hold"].any(func(n): return heard.has(n))
	var wiz := heard.has("omn") or heard.has("sanctos")
	check(spear and bow and wiz and heard.has("last word: diehell"),
		"spearmen, crossbowmen and wizards shout; a wizard dies saying diehell (%s)" % [[spear, bow, wiz]])


# The body's arrival, as the original's events 194-209 and 645 play it.
func _summoning() -> void:
	var g := Mortuum.new(data)
	g.persist = false
	g.rng.seed = 1
	g.new_game(1)
	var rings := 0
	var sparks_ok := true
	var piled := 0
	var body_at := 0
	var sword_at := 0
	while g.t < 13000:
		g.sounds.clear()
		g.update()
		if g.sounds.has("phantom3"):
			rings += 1
			sparks_ok = sparks_ok and g.all("flash").filter(func(f): return f.born == g.t).size() == 10
		if g.t == 8000: piled = g.count("pentaflash")
		if g.body and not body_at: body_at = g.t
		if g.sword and not g.sword.hidden and not sword_at: sword_at = g.t
	check(piled == 8 and rings == 20 and sparks_ok, "eight flashes pile up, then 20 rings of ten sparks (%d, %d)" % [piled, rings])
	check(sword_at - body_at == 200, "the body comes first, its sword and skull 0.2 s later (%d, %d)" % [body_at, sword_at])
	var kinds := g.ents.slice(0, 3).map(func(e): return e.kind)
	check(kinds == ["sword", "body", "skull"], "the player is drawn under everything else %s" % str(kinds))


# What running into each kind of enemy, and being hit, does to you.
func _bumping_into_enemies() -> void:
	var got := {}
	for kind in ["spearman", "crossbowman", "magician", "stab", "bolt", "standing"]:
		var g := level(1)
		for k in Mortuum.FOES + ["nascent"]:
			for e in g.all(k): e.dead = true
		var b := g.body
		b.x = 350; b.y = 300; b.dir = 0; b.reverse = false
		b.speed = 0.0 if kind == "standing" else 20.0
		var speed0 := b.speed
		if kind in ["bolt", "standing"]: g.hurt(1)
		else:
			var e := g.add("spearman" if kind == "stab" else kind, 360, 300)
			g.init_enemy(e)
			e.dir = 16; e.speed = 0
			if kind == "stab": e.force(12); g._spearman(e, b)
			else: g._bump(e, b, e.x, e.y)
		got[kind] = "stop" if b.speed == 0 and speed0 > 0 else ("back" if b.bouncing else "nothing")
		if kind == "bolt":
			g.controls_back = 0
			for i in 25: step(g, ["ArrowUp"] if i > 18 else [], 1)
			check(b.x < 345 and g.controls_back == 0, "a bolt sends you back and leaves you the controls (to x = %.0f)" % b.x)
	check(got == { spearman = "stop", crossbowman = "nothing", magician = "back", stab = "stop", bolt = "back", standing = "nothing" },
		"spearmen stop you, wizards and bolts throw you back, crossbowmen don't slow you %s" % str(got))


# Six wizards chant every 3 s without fail, busy or not, and no shout talks over them.
func _chants_are_heard() -> void:
	var g := level(1)
	g.muted = false
	for k in ["spearman", "magician"]:
		for e in g.all(k): e.dead = true
	for i in 6:
		g.add("magician", 100 + i * 80, 150).cast = 2
	for i in 16: g.add("spearman", 100 + i * 30, 450)
	var chants := 0
	var over := 0
	var shouts := 0
	for i in 60:
		g.t = 3000 * (i + 1) if i % 2 else 3000 * (i + 1) + 1000
		for e in g.all("spearman"): e.stun = 0; e.force(1)
		g.sounds.clear()
		g._voices()
		var chant := g.sounds.has("omn") or g.sounds.has("sanctos")
		var shout := g.sounds.any(func(n): return n in ["diehell", "gethim", "dontlet", "watchout", "surround"])
		chants += int(chant); shouts += int(shout); over += int(chant and shout)
	check(chants == 30 and shouts == 30 and over == 0,
		"busy wizards chant on time and nobody shouts over them (%d chants, %d shouts, %d at once)" % [chants, shouts, over])


# After the body bursts, the game ends at the next 13 s mark of the level.
func _death_to_game_over() -> void:
	var g := level(1)
	calm(g)
	step(g, [], 50 * 18)
	g.life = 6
	while g.body != null: step(g, [], 1)
	var gone := g.t
	var ended := -1
	while g.scene == "level" and g.t < gone + 20000:
		var before := g.t
		step(g, [], 1)
		if g.scene == "over": ended = before + Mortuum.TICK
	var mark := (gone / 13000 + 1) * 13000
	check(ended == mark, "the game ends at the next 13 s mark after death (died at %.1f s, ended at %.1f s)" % [gone / 1000.0, ended / 1000.0])


# On the title, 3 and 5 start at those levels; other digits do nothing.
func _level_keys() -> void:
	var ok := true
	for n in range(0, 10):
		var g := Mortuum.new(data)
		g.persist = false
		g.muted = true
		g.pressed["Digit%d" % n] = true
		g.update()
		var want := n in [3, 5]
		if want != (g.scene == "level") or (want and g.level != n): ok = false
	check(ok, "only 3 and 5 start at a later level from the title")


# The mace is found on level 3 and the axe on level 5; before that their keys do nothing.
func _weapons_found() -> void:
	var got := []
	for lvl in [1, 2, 3, 4, 5, 10]:
		var g := level(lvl)
		var best := 1
		for n in [2, 3]:
			step(g, ["Digit%d" % n], 1); step(g, [], 1)
			best = maxi(best, g.weapon)
		got.append(best)
	check(got == [1, 1, 2, 2, 3, 3], "the mace is found on level 3, the axe on level 5 %s" % [got])


# Put a wizard's bolt on the body and see what it does.
func _hit_by(lvl: int, kind: String) -> Mortuum:
	var g := level(lvl)
	calm(g)
	g.intro = 0; g.soul = 100; g.muscle = 4; g.shield = 1; g.shield_timer = 1 << 40; g.life = 1
	for e in g.enemies(): e.dead = true
	var s := g.add(kind, g.body.x, g.body.y)
	s.speed = 0
	step(g, [], 1)
	return g


func _wizard_spells() -> void:
	var a := _hit_by(1, "enemy spell")
	var b := _hit_by(1, "enemy spell 2")
	var c := _hit_by(5, "enemy spell 2")
	var d := _hit_by(6, "enemy spell")
	var e := _hit_by(10, "enemy spell")
	var f := _hit_by(10, "enemy spell 2")
	check([a.life, b.life, c.life, d.life, e.life, f.life] == [2, 3, 1, 1, 3, 4] and c.muscle == 3 and d.soul <= 90 and d.soul > 50
		and a.soul == 100 and f.controls_back > f.t + 2000,
		"wizards' bolts hurt, then weaken (5-9), drain souls (6-9) and fling you about (10)")
	# walls do not stop them
	var g := level(1)
	clear_enemies(g)
	var s: Ent = null
	for y in range(60, 540, 10):
		for x in range(60, 600, 10):
			if s == null and g.is_obstacle(x, y) and absf(x - g.body.x) > 80:
				s = g.add("enemy spell", x, y); s.speed = 0
	step(g, [], 5)
	check(s != null and not s.dead, "walls do not stop a wizard's bolt")
	s = g.add("enemy spell", 100, 300)
	var q := g.add("enemy spell 2", 100, 300)
	s.speed = 0; q.speed = 0
	step(g, [], 1)
	var bolt := g.add("crossbow bolt", 500, 450)
	bolt.speed = 0
	g.explode(500, 450)
	step(g, [], 2)
	check(s.dead and q.dead and bolt.dead, "the two kinds cancel out, and explosions stop bolts")


# Level 10 ends only when the three wizards are dead: no Gate, and Apocalypse leaves them standing.
func _last_level() -> void:
	var g := level(10)
	g.soul = 120; g.spell = 4
	step(g, ["KeyW"], 1); step(g, [], 1)
	var no_gate := g.count("gateway") == 0 and g.soul == 120
	g.spell = 3
	var cb := g.add("crossbowman", 200, 200)
	g.init_enemy(cb)
	step(g, ["KeyW"], 1); step(g, [], 1)
	var stand := g.count("magician") + g.count("teleporter") == 3 and cb.dead
	var helped := {}
	for i in 50 * 120:
		g.life = 1; g.shield = 4
		step(g, [], 1)
		for k in ["crossbowman", "angel"]:
			if g.count(k): helped[k] = true
		if helped.size() == 2: break
	check(no_gate and stand and helped.size() == 2, "level 10: no Gate, Apocalypse spares the wizards, and they summon help")
	for e in g.enemies() + g.all("teleporter"): e.dead = true
	var n := 0
	while not g.victory and n < 500:
		g.life = 1; step(g, [], 1); n += 1
	check(g.victory and g.count("gateway") == 1, "killing them opens the gateway home")


# The levels get harder: more arrivals, tougher foes, shorter potions.
func _level_progress() -> void:
	var arrivals := []
	for lvl in [1, 2]:
		var g := level(lvl, 5)
		var n := 0
		var last := 0
		for i in 50 * 60:
			for e in g.enemies(): e.dead = true
			g.life = 1
			step(g, [], 1)
			var now := g.count("nascent")
			if now > last: n += 1
			last = now
		arrivals.append(n)
	var tough := range(1, 11).map(func(l): return Levels.rules_for(l).spearman.lethal)
	var g := level(1)
	g.muscle = 5
	g.start_level(2)
	check(arrivals[1] > arrivals[0] and tough == [150, 150, 150, 200, 200, 200, 200, 240, 240, 240] and g.muscle == 2,
		"levels get harder (arrivals in a minute %s), and level 2 saps your strength" % [arrivals])
