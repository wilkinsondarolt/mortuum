# One level being played: the arena, the skull, the enemies and everything flying around, with
# the rules of the 1995 game (spawning, wounds, souls, spells, potions, the gateway) moved to
# seconds and world units. main.gd owns the title and game-over screens around it.
class_name World
extends Node3D

signal finished(won: bool)          # the game is over
signal next_level(level: int)       # stepped through a gateway

const WEAPONS := {
	1: { name = "Sword", thrust = 40, swing = 10, crush = 3, inertia = 0 },
	2: { name = "Mace", thrust = 15, swing = 15, crush = 1, inertia = 2 },
	3: { name = "Axe", thrust = 25, swing = 23, crush = 2, inertia = 5 },
	4: { name = "Hammer", thrust = 70, swing = 35, crush = 1, inertia = -1 },
}
const SPELLS := [null, { name = "Dragon", cost = 1 }, { name = "Lightning", cost = 11 },
	{ name = "Apocalypse", cost = 40 }, { name = "Gate", cost = 90 }]
const PROJECTILES := {
	bolt = { radius = 0.25, color = Color("#c0a070") },
	spell = { radius = 0.3, color = Color("#60ff90") },
	spell2 = { radius = 0.4, color = Color("#ff5030") },
	fire = { radius = 0.35, color = Color("#ff8020") },
	lightning = { radius = 0.4, color = Color("#a0f0ff") },
}

var data: GameData
var rng := RandomNumberGenerator.new()
var arena: Arena
var player: Player
var camera: Camera3D
var cam_pitch: Node3D
var level := 1
var rules: Dictionary                # this level's rules, from levels.gd
var found := ""                      # the weapon found on this level, as the original announces it
var time := 0.0                      # seconds into the level
var paused := false
var sounds := {}                     # name -> AudioStream
var _players := {}
var muted := false

# carried between levels
var score := 0
var kills := 0
var muscle := 1
var soul := 0

var life := 5                        # 1 healthy .. 6 dead, like the original
var shield := 4                      # 1 none .. 4 full, 5 potion: untouchable
var shield_timer := 0.0
var weapon := 1
var powerup := {}                    # { kind, until, saved, grow }
var spell := 1
const SUMMONING := 11.6
var intro := SUMMONING               # seconds until the skull is summoned
var _stars: Array[Node3D] = []       # the summoning's flashes, which pile up until it is done
var _arming := 0.0                   # seconds until the head and the weapon follow the body
var dying := 0.0
var gone := -1.0
var leaving := -1.0
var victory := false
var messages: Array = []             # [{ text, until }]
var hourglass := 1                   # 1 shows nothing, 2-12 how far the sand has run

var enemies: Array[Enemy] = []
var shots: Array = []                # [{ node, kind, vel, from_player, life }]
var pickups: Array = []              # [{ node, kind, vel, born, color_i }]
var gateways: Array = []             # [{ node, vel, open_until }]
var angels: Array = []               # [{ node, slain, struck }]
var fallen: Array[EnemyRig] = []     # the dead, until they sink into the floor
var fx: Array = []                   # [{ node, life, total, grow }]
var _timers := {}
var _fire_wait := 0.0


func start(game_data: GameData, lvl: int, carried: Dictionary, streams: Dictionary, seed := -1) -> void:
	data = game_data
	level = lvl
	sounds = streams
	if seed >= 0: rng.seed = seed
	else: rng.randomize()
	for k in carried: set(k, carried[k])
	rules = Levels.rules_for(level)
	muscle = mini(muscle, rules.muscle_start)
	found = data.level_text(level, "You've")
	arena = Arena.new()
	add_child(arena)
	arena.build(data, level)
	player = Player.new()
	player.world = self
	player.visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(player)
	player.global_position = arena.center + Vector3(0, 0.05, 0)
	player.rotation.y = PI       # facing up the screen, like the original start
	player.set_weapon(weapon)
	cam_pitch = Node3D.new()
	cam_pitch.position = Vector3(0, 1.7, 0)
	cam_pitch.rotation.x = -0.35
	player.add_child(cam_pitch)
	var arm := SpringArm3D.new()
	arm.spring_length = 4.6
	arm.margin = 0.3
	arm.position.x = 0.55
	var probe := SphereShape3D.new()
	probe.radius = 0.25
	arm.shape = probe
	arm.add_excluded_object(player.get_rid())
	cam_pitch.add_child(arm)
	camera = Camera3D.new()
	camera.fov = 70
	arm.add_child(camera)
	camera.current = true
	# level 10 has no doors: its three wizards wait in the crypt
	for a in data.actives(level):
		if a[0] == "magician": spawn_enemy("magician", Vector3(a[1].x, 0.1, a[1].z))
	message(data.level_title(level), 8)


func playing() -> bool:
	return not paused and is_inside_tree()

func player_alive() -> bool:
	return player.visible and dying <= 0 and leaving < 0

func rand(n: int) -> int:
	return floori(rng.randf() * n) if n > 0 else 0

func count(kind: String) -> int:
	var n := 0
	for s in shots:
		if s.kind == kind: n += 1
	return n

func message(text: String, secs: float) -> void:
	messages = [{ text = text, until = time + secs }]

func weapon_stats() -> Dictionary:
	var w: Dictionary = WEAPONS[weapon].duplicate()
	w.swing += muscle
	if weapon == 4: w.thrust += muscle
	return w


# True once every `secs` seconds of level time (like Timer.Every in the original).
func every(name: String, secs: float, dt: float) -> bool:
	var t: float = _timers.get(name, 0.0) + dt
	if t >= secs:
		_timers[name] = t - secs
		return true
	_timers[name] = t
	return false


# Did the level's clock just pass a whole multiple of `secs`?
func mark(secs: float, dt: float) -> bool:
	return floori(time / secs) != floori((time - dt) / secs)


# The wizards' chants and last word were recorded some 13 dB quieter than the explosions, which
# buried them: they play louder, and everything else a little softer.
static func loudness(name: String) -> float:
	return 3.0 if name in ["omn", "sanctos", "diehell"] else -5.0


func sound(name: String) -> void:
	if muted or not sounds.has(name): return
	if not _players.has(name):
		var p := AudioStreamPlayer.new()
		p.stream = sounds[name]
		p.volume_db = loudness(name)
		add_child(p)
		_players[name] = p
	_players[name].stream = sounds[name]      # the look may have changed since
	_players[name].play()      # a sample restarts, it never stacks


# --- the update ---

func _physics_process(dt: float) -> void:
	if not playing(): return
	time += dt
	messages = messages.filter(func(m): return m.until > time)
	# every 10 s the hourglass shows briefly, until it runs out (at 300 s on level 1, 170-180 s
	# later on) and stays
	if mark(10, dt): hourglass = mini(12, 2 + int(time * 1000 / rules.glass_step))
	if hourglass > 1 and mark(3, dt) and time * 1000 < rules.glass_until: hourglass = 1
	if mark(181, dt) and time < 182: sound("gethim")      # the angels are near
	_update_intro(dt)
	# the summoning leaves you weak; you recover during the first seconds, even before you appear
	if time > 3 and time < 17 and mark(1.5, dt) and life > 1 and dying <= 0: life -= 1
	if player.visible:
		_update_blade()
		_update_spells(dt)
		_update_health(dt)
	_update_spawning(dt)
	_update_voices(dt)
	_update_shots(dt)
	_update_pickups(dt)
	_update_angels(dt)
	_update_gateways(dt)
	_update_fx(dt)
	_update_ending(dt)


# The skull is summoned in the middle of the crypt, on the original's clock (events 194-209 and
# 645): eight heartbeats whose flashes pile up, rings of sparks from 8 s, five more flashes at
# 10.8 s, then a blast and the body; its head and weapon follow with the last sparks.
func _update_intro(dt: float) -> void:
	if _arming > 0:
		_arming -= dt
		if _arming <= 0:
			_spark_ring()
			player.model.head.visible = true
			player.weapon_pivot.visible = true
	if intro <= 0: return
	var was := SUMMONING - intro
	intro -= dt
	var now := SUMMONING - intro
	var crossed := func(step: float) -> int:        # which multiple of `step` was just passed, or 0
		var n := floori(now / step + 0.001)
		return n if n != floori(was / step + 0.001) else 0
	player.rotation.y += player.controls.turn       # you can look about meanwhile
	for i in _stars.size(): _stars[i].rotation.y += dt * (0.8 if i % 2 else -0.8)
	var beat: int = crossed.call(1.0)
	if beat >= 1 and beat <= 8:
		_star(Vector3(0, 0.05 + 0.2 * (beat - 1), 0), 1.2 - 0.09 * beat)
		sound("breathe")
	var ring: int = crossed.call(0.2)
	if ring >= 40: _spark_ring()
	if ring == 54:
		for p in [[0, -37], [38, -10], [23, 26], [-22, 29], [-33, -8]]: _star(Vector3(p[0], 5, p[1]) * GameData.PX, 0.5)
	if intro <= 0:
		for s in _stars: s.queue_free()
		_stars.clear()
		player.model.head.visible = false
		player.weapon_pivot.visible = false
		_arming = 0.2
		player.visible = true
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.model.summoned()
		for i in 6: puff(player.global_position + Vector3(rng.randf_range(-1.2, 1.2), 1, rng.randf_range(-1.2, 1.2)), Color("#ffa020"), 0.8)
		sound("cannon2")


func skip_intro() -> void:
	if intro > 0.001: intro = 0.001


func _star(at: Vector3, r: float) -> void:
	var s := Models.pentagram(r)
	add_child(s)
	s.position = arena.center + at
	_stars.append(s)


func _spark_ring() -> void:
	var n := 0
	for p in [[0, -21], [20, -5], [18, 17], [-18, 17], [-20, -5], [-6, -5], [6, -5], [9, 2], [0, 7], [-9, 3]]:
		spark(arena.center + Vector3(p[0] * GameData.PX, 0.3 + 0.35 * (n * 3 % 5), p[1] * GameData.PX))
		n += 1
	sound("phantom3")


# --- the blade ---

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> Array:   # [distance, t along a..b]
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0, 1)
	return [p.distance_to(a + ab * t), t]


func _update_blade() -> void:
	if leaving >= 0: return           # dying, you can still run about and swing
	var b := player.blade()
	var hilt: Vector3 = b[0]
	var tip: Vector3 = b[1]
	var a2 := Vector2(hilt.x, hilt.z)
	var b2 := Vector2(tip.x, tip.z)
	var w := weapon_stats()
	var spin := player.blade_speed()
	for en in enemies:
		if en.hit_cool > 0 or not en.visible: continue
		var y := hilt.y - en.global_position.y
		if y < 0.1 or y > 1.95: continue
		var d := _seg_dist(Vector2(en.global_position.x, en.global_position.z), a2, b2)
		if d[0] > en.s.radius + 0.12: continue
		_strike(en, w, spin, d[1])
		break
	for s in shots:
		if s.kind == "bolt" and absf(spin) > 8 and _seg_dist(Vector2(s.node.position.x, s.node.position.z), a2, b2)[0] < 0.35 \
				and absf(s.node.position.y - hilt.y) < 0.6:
			s.life = 0
			sound("click3")
			spark(s.node.position)
	for a in angels:
		if not a.slain and absf(spin) > 5 and _seg_dist(Vector2(a.node.position.x, a.node.position.z), a2, b2)[0] < 0.6:
			a.slain = time
			sound("axehit")


# Damage = the weapon's thrust, plus muscle, plus how fast you run into them, plus how fast the
# blade (and the body turning behind it) sweeps through them, more towards the tip.
func _strike(en: Enemy, w: Dictionary, spin: float, along: float) -> void:
	var run := Vector3(player.velocity.x, 0, player.velocity.z)
	var run_px := run.length() / (50.0 / 8.0 * GameData.PX)          # in the original's units
	var swing_units := absf(spin) / 1.6 * (0.5 + along * 0.6)
	var damage := int(w.thrust + muscle * 6 + run_px * 0.5 + swing_units * w.swing)
	var blade_dir := player.forward().rotated(Vector3.UP, player.swing)
	var push := blade_dir.rotated(Vector3.UP, PI / 2 * signf(spin)) if absf(spin) > 1.5 else blade_dir
	if run.length() > 4: push = (push + run.normalized()).normalized()
	en.hit_cool = 0.2
	player.swing_vel *= 0.25            # the blow spends the swing
	player.turn_vel = 0
	spark(en.global_position + Vector3(0, 1.1, 0))
	sound("axehit" if weapon >= 3 else "hit4")
	if en.wound(damage, push, w.crush):
		blood(en.global_position + Vector3(0, 1.0, 0), damage)
		if en.kind == "spearman": score += 10
	else:
		# glances off: both recoil (but crossbowmen don't push you back until level 3)
		if en.kind != "crossbowman" or level > 2:
			player.recoil(-player.forward())
			if en.kind == "magician" or level < 3: player.stunned = maxf(player.stunned, 0.4 - fmod(time, 0.4))


func kill(en: Enemy, how := "blade") -> void:
	if not enemies.has(en): return
	enemies.erase(en)
	score += en.s.score
	kills += 1
	sound("diehell" if en.kind == "magician" else ["aiiee", "damn", "glack", "uff", "koff", "screech"][rand(6)])
	blood(en.global_position + Vector3(0, 1, 0), 200)
	puff(en.global_position + Vector3(0, 0.9, 0), Color("#802010"), 0.9)
	if how != "apocalypse": drop("soul", en.global_position + Vector3(0, 1.2, 0))
	if en.kind == "magician":
		puff(en.global_position + Vector3(0, 1, 0), Color("#a040ff"), 1.2)
		drop("potion", en.global_position + Vector3(0, 0.1, 0))
	if en.visible:                  # its body stays behind for a moment
		var b := en.model
		var at := en.global_transform
		en.remove_child(b)
		add_child(b)
		b.global_transform = at
		b.die(en.knock)
		fallen.append(b)
	en.queue_free()


# --- health: damage counts up to 6; the shield soaks blows and grows back ---

func hurt(amount: int, from: Vector3) -> void:
	if not player_alive() or intro > 0 or player.invulnerable > 0: return
	player.recoil(from)
	if shield == 5:
		sound("aahh"); puff(player.global_position + Vector3(0, 1, 0), Color("#40a0ff"), 0.6); return
	if shield > 1:
		shield = max(1, shield - amount)
		sound("exert1")
		puff(player.global_position + Vector3(0, 1, 0), Color("#4080ff"), 0.7)
	else:
		life = min(6, life + amount)
		sound("hurt1")
		blood(player.global_position + Vector3(0, 1.2, 0), 60)
	shield_timer = time + 10


func _update_health(dt: float) -> void:
	if dying > 0:
		_update_death(dt); return
	# souls heal you, ten at a time
	if time > 31 and every("heal", 8, dt) and life > 1 and soul > 9:
		soul -= 10; life -= 1; sound("breathe")
	if shield < 4 and time >= shield_timer:
		shield += 1; shield_timer = time + 10
	# a full pentagram makes you stronger
	if soul >= 120 and every("might", 12, dt) and muscle < rules.muscle_max:
		muscle += 1; soul = 0
		if powerup.get("kind") == "might": powerup.saved += 1
		sound("whoosh04")
		puff(player.global_position + Vector3(0, 1.5, 0), Color("#ff2020"), 1.2)
		message("STRONGER", 2)
	soul = min(120, soul)
	_update_powerup()
	if life >= 6:
		dying = 2.5
		sound("hit1")


func _update_death(dt: float) -> void:
	dying -= dt
	if every("dying", 0.25, dt):
		sound("hurt1")
		puff(player.global_position + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.3, 1.8), rng.randf_range(-0.6, 0.6)), Color("#ff6010"), 0.7)
	if dying <= 0 and player.visible:
		dying = 0.01
		sound("cannon2")
		for i in 5: puff(player.global_position + Vector3(rng.randf_range(-1, 1), rng.randf_range(0.3, 1.8), rng.randf_range(-1, 1)), Color("#ffa020"), 1.1)
		blood(player.global_position + Vector3(0, 1, 0), 300)
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
		gone = time


# Potions show might (red), shield (blue) or hammer (gold) in turn; you get what it shows when grabbed.
func _update_powerup() -> void:
	for p in pickups.duplicate():
		if p.kind != "potion" or _near_player(p.node.position, 1.0) == false: continue
		_remove_pickup(p)
		puff(p.node.position + Vector3(0, 0.4, 0), Color.WHITE, 0.6)
		sound("phantom3")
		if not powerup.is_empty():
			score += 1000; powerup.until += 5; continue
		match p.color_i:
			0:
				powerup = { kind = "might", until = time + rules.might_ms / 1000.0, saved = muscle, grow = time + 10 }
				message("MIGHT", rules.might_ms / 1000.0)
			1:
				powerup = { kind = "shield", until = time + rules.shield_ms / 1000.0, saved = shield }
				shield = 5
				message("SHIELD", rules.shield_ms / 1000.0)
			_:
				powerup = { kind = "hammer", until = time + rules.hammer_ms / 1000.0, saved = weapon }
				weapon = 4
				player.set_weapon(4)
				message("HAMMER", rules.hammer_ms / 1000.0)
	if powerup.is_empty(): return
	if powerup.kind == "might" and time < powerup.grow and every("grow", 1, get_physics_process_delta_time()) and muscle < rules.muscle_max:
		muscle += 1; sound("aahh")
	if time >= powerup.until:
		if powerup.kind == "might": muscle = powerup.saved
		if powerup.kind == "shield": shield = 4
		if powerup.kind == "hammer":
			weapon = powerup.saved; player.set_weapon(weapon)
		powerup = {}
		sound("phantom3")


# The mace is found on level 3 and the axe on level 5; until then their keys do nothing.
func choose_weapon(n: int) -> void:
	if n > rules.weapons or n < 1: return
	if not powerup.is_empty() and powerup.kind == "hammer": return
	if n == weapon: return
	weapon = n
	player.set_weapon(n)
	sound("sharpen")


# --- spells: 1 Dragon (hold), 2 Lightning, 3 Apocalypse, 4 Gate ---

func next_spell() -> void:
	spell = spell % 4 + 1
	sound("click3")


func _update_spells(dt: float) -> void:
	if dying > 0 or leaving >= 0: return
	var c := player.controls
	if c.next_spell: next_spell()
	var cast_pressed := c.cast and not _was_casting
	_was_casting = c.cast
	var cost: int = SPELLS[spell].cost
	if cast_pressed and soul > 0:
		puff(player.global_position + Vector3(0, 1.5, 0), Color("#ff30ff"), 0.4)
		sound(["spell1", "spell2", "spell3"][rand(3)])
	if soul < cost: return
	var from := player.global_position + Vector3(0, 1.3, 0) + player.forward() * 0.6
	var aim := -camera.global_transform.basis.z
	aim = Vector3(aim.x, clampf(aim.y + 0.12, -0.3, 0.3), aim.z).normalized()
	_fire_wait -= dt
	if spell == 1 and c.cast and _fire_wait <= 0 and count("fire") < 12:
		_fire_wait = 0.07
		player.model.cast(false)
		soul = max(0, soul - rand(2))
		shoot("fire", from, aim.rotated(Vector3.UP, rng.randf_range(-0.08, 0.08)), 16.8, null)
		sound("fireball")
	if not cast_pressed: return
	if spell > 1: player.model.cast(spell >= 3)
	if spell == 2:
		soul -= 3
		shoot("lightning", from, aim, 33.0, null)
		sound("whoosh04")
	elif spell == 3:
		soul -= 40
		sound("cannon2")
		for en in enemies.duplicate():
			puff(en.global_position + Vector3(0, 1, 0), Color("#ffa020"), 1.3)
			if level == 10:            # the last wizards shrug it off, and their servants score nothing
				if en.kind == "magician": continue
				score -= en.s.score
				kills -= 1
				kill(en, "apocalypse")
				continue
			score += en.s.carnage - en.s.score
			kill(en, "apocalypse")
	elif spell == 4 and rules.gate:
		soul -= 90
		sound("cannon2")
		var g := Models.gateway()
		add_child(g)
		g.position = player.global_position + player.forward() * 1.2
		g.rotation.y = player.rotation.y
		gateways.append({ node = g, vel = player.forward() * 14.0, open_until = -1.0 })

var _was_casting := false


# --- enemies ---

func spawn_enemy(kind: String, at: Vector3) -> Enemy:
	var en := Enemy.new()
	en.setup(self, kind)
	add_child(en)
	en.global_position = at
	en.face(arena.center - at)
	enemies.append(en)
	return en


# Every few seconds a door may open and let out a spearman or crossbowman; later, magicians.
func _update_spawning(dt: float) -> void:
	var army := enemies.size()
	var ms := time * 1000
	if not arena.doors.is_empty() and not victory:
		if every("troops", rules.troops_every / 1000.0, dt) and rand(11) + army < 8 + ms / rules.troops_div:
			_from_door("spearman" if rand(rules.troops_range) < 14 else "crossbowman")
		if every("wizards", rules.wizards_every / 1000.0, dt) and ms > rules.wizards_from and _count_kind("magician") < 3 \
				and 10 + army < rand(rules.wizards_rand) + ms / rules.wizards_div:
			_from_door("magician")
	# angels come for those who linger
	if ms > rules.angels_from and every("angels", 4, dt) and angels.is_empty() and rand(100) + ms / 6000 > rules.angels_over and player_alive():
		spawn_angel(Vector3(rng.randf_range(0, Arena.SIZE.x), 3.5, -2.0 if rand(2) else Arena.SIZE.y + 2))


func spawn_angel(at: Vector3) -> void:
	var a := Models.angel()
	add_child(a)
	a.position = at
	angels.append({ node = a, slain = -1.0, struck = false, speed = minf(14, 3 + time / 60) })
	sound("wingflap")


# Now and then one of them shouts, the likelier the more of them there are; wizards chant.
# One voice at a time: when a wizard chants, whoever would have shouted that tick keeps quiet.
func _update_voices(dt: float) -> void:
	var wizards := enemies.filter(func(e): return e.kind == "magician" and e.visible)
	var chant := every("chant", 3.0, dt) and wizards.size() > rand(6)
	if chant:
		# a wizard in the middle of something chants too, he just doesn't start the gesture again
		var idle := wizards.filter(func(e): return e.stun <= 0 and e.state == "walk")
		if not idle.is_empty(): idle[rand(idle.size())].shout(0.6)
		sound("omn" if rand(2) else "sanctos")
	if not player_alive(): return
	if every("spear voice", 1.0, dt):
		var en := _speaker("spearman", 16)
		if en:
			en.shout(0.48)
			if not chant: sound(["diehell", "gethim", "dontlet", "watchout", "surround"][rand(5)])
	if every("bow voice", 1.33, dt) and time > 15:
		var en := _speaker("crossbowman", 16)
		if en:
			en.shout(0.24)
			if not chant: sound(["die", "hesmine", "hold"][rand(3)])


func _speaker(kind: String, chance_of: int) -> Enemy:
	var free := enemies.filter(func(e): return e.kind == kind and e.visible and e.stun <= 0 and e.state == "walk" and e.shouting <= 0)
	if free.is_empty() or _count_kind(kind) <= rand(chance_of): return null
	return free[rand(free.size())]


func _count_kind(k: String) -> int:
	var n := 0
	for en in enemies:
		if en.kind == k: n += 1
	return n


func _from_door(kind: String) -> void:
	var d: Dictionary = arena.doors[rand(arena.doors.size())]
	var en := spawn_enemy(kind, d.pos + Vector3(0, 0.1, 0))
	en.heading = d.facing
	puff(d.pos + Vector3(0, 1.2, 0), Color("#ff30ff"), 0.9)
	sound("whizz2")


# --- things that fly ---

func shoot(kind: String, from: Vector3, dir: Vector3, speed: float, by) -> void:
	var node: Node3D
	match kind:
		"bolt": node = Models.bolt()
		"lightning": node = Models.lightning()
		_: node = Models.orb(PROJECTILES[kind].color, 0.14 if kind == "fire" else 0.18)
	add_child(node)
	node.position = from
	if dir.length() > 0.01: node.look_at(from + dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	shots.append({ node = node, kind = kind, vel = dir * speed, from_player = by == null, life = 0.7 if kind == "fire" else 4.0 })


func _update_shots(dt: float) -> void:
	for s in shots:
		var n: Node3D = s.node
		s.life -= dt
		n.position += s.vel * dt
		var p: Vector3 = n.position
		# walls do not stop a wizard's bolts, they only flare
		var wall: bool = arena.is_wall(p) and p.y < Arena.WALL_H
		if wall and s.kind in ["spell", "spell2"]:
			wall = false
			if every("flare", 0.1, dt): puff(p, PROJECTILES[s.kind].color, 0.5)
		if s.life <= 0 or p.y < 0.05 or wall:
			if s.kind != "bolt" or s.life > 0: puff(p, PROJECTILES[s.kind].color, 0.5)
			s.life = -1
			continue
		var r: float = PROJECTILES[s.kind].radius
		if s.from_player:
			for en in enemies:
				if not en.visible or not _hits_body(p, en.global_position, en.s.radius + r): continue
				s.life = -1
				var big: bool = s.kind == "lightning"
				puff(p, PROJECTILES[s.kind].color, 1.0 if big else 0.5)
				if big: sound("hit1")
				en.wounds += 20 + rand(200) if big else rand(30)
				en.stun = (rand(60) if big else rand(20)) * en.s.stun
				en.knock = Vector3(s.vel.x, 0, s.vel.z).normalized() * 4
				if en.wounds > en.s.lethal: kill(en)
				break
			for q in shots:
				if not q.from_player and q.life > 0 and q.node.position.distance_to(p) < r + 0.3:
					q.life = -1; s.life = -1; puff(p, Color.WHITE, 0.5)
		else:
			if player_alive() and _hits_body(p, player.global_position, 0.42 + r):
				if player.invulnerable > 0: continue      # dashed through it
				s.life = -1
				puff(p, PROJECTILES[s.kind].color, 0.6)
				_shot_hits(s.kind, s.vel)
				continue
			# explosions stop a bolt, and so does another bolt; the wizards' two kinds cancel out
			if s.kind == "bolt" and fx.any(func(f): return f.grow >= 0.8 and f.node.position.distance_to(p) < f.grow * 0.5):
				s.life = -1; continue
			for q in shots:
				if q != s and not q.from_player and q.life > 0 and ((s.kind == "bolt") == (q.kind == "bolt")) \
						and (s.kind == "bolt" or s.kind != q.kind) and q.node.position.distance_to(p) < 0.35:
					q.life = -1; s.life = -1; puff(p, Color.WHITE, 0.5)
			if s.life < 0: continue
			if s.kind == "spell2":
				for en in enemies:
					if en.kind != "magician" and _hits_body(p, en.global_position, en.s.radius + r):
						s.life = -1; puff(p, Color("#ff5030"), 0.8); break
	for s in shots.filter(func(s): return s.life < 0): s.node.queue_free()
	shots = shots.filter(func(s): return s.life >= 0)


# What an enemy's shot does: it hurts, or, deeper down, a wizard's drains souls or strength past
# any shield.
func _shot_hits(kind: String, vel: Vector3) -> void:
	if intro > 0: return
	if kind == "spell" and rules.spell_drain:
		sound("hit1")
		player.recoil(vel)
		soul = maxi(0, soul - 10 - rand(40))
		puff(player.global_position + Vector3(0, 1.4, 0), Color("#70b0ff"), 0.8)
	elif kind == "spell2" and rules.spell2_weakens:
		sound("hurt1")
		player.recoil(vel)
		muscle = maxi(1, muscle - 1)
	elif kind == "spell2":
		sound("cannon2")
		hurt(rules.spell2_hurt, vel)
		if rules.spell2_flings:         # thrown across the room, and out of control for a while
			var speed := (20 + rand(40)) * 50.0 / 8.0 * GameData.PX
			player.fling(Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU), speed, 3.0 + rng.randf())
	else:
		sound("hit1")
		hurt(rules.spell_hurt if kind == "spell" else 1, vel)


# Does a point touch a standing body (a 1.8-tall capsule at `feet` with radius r)?
static func _hits_body(p: Vector3, feet: Vector3, r: float) -> bool:
	return p.y > feet.y and p.y < feet.y + 1.85 and Vector2(p.x - feet.x, p.z - feet.z).length() < r


# --- souls and potions ---

func drop(kind: String, at: Vector3) -> void:
	var n := Models.soul() if kind == "soul" else Models.potion()
	add_child(n)
	n.position = at
	var a := rng.randf() * TAU
	pickups.append({ node = n, kind = kind, vel = Vector3(cos(a), 0, sin(a)) * (0.8 if kind == "soul" else 2.5), born = time, color_i = 0 })


func _near_player(p: Vector3, r: float) -> bool:
	if not player_alive(): return false
	var q := player.global_position
	return Vector2(p.x - q.x, p.z - q.z).length() < r and p.y > q.y - 0.5 and p.y < q.y + 2.2


func _remove_pickup(p: Dictionary) -> void:
	pickups.erase(p)
	p.node.queue_free()


const POTION_COLORS := [Color("#ff2020"), Color("#3080ff"), Color("#ffc020")]
const KING_POTION_COLORS := [Color("#d02830"), Models.SOUL, Models.GOLD]     # might, shield, hammer

func _update_pickups(dt: float) -> void:
	for p in pickups.duplicate():
		var n: Node3D = p.node
		var next: Vector3 = n.position + p.vel * dt
		if arena.blocked(next, 0.2): p.vel = -p.vel
		else: n.position = next
		var age: float = time - p.born
		if p.kind == "soul":
			n.position.y = 1.2 + 0.15 * sin(age * 4)
			n.scale = Vector3.ONE * clampf(1.5 - age / 6.0, 0.2, 1.0)
			if age > 8:
				puff(n.position, Color("#70b0ff"), 0.4); _remove_pickup(p); continue
			if dying <= 0 and _near_player(n.position, 1.1):
				_remove_pickup(p)
				puff(n.position, Color("#70b0ff"), 0.7)
				score += 50
				soul = min(120, soul + 10)
				sound(["aahh", "yes1", "spell%d" % (1 + rand(3))][rand(3)])
				player.model.gulp()
		else:
			p.vel = p.vel.move_toward(Vector3.ZERO, 2 * dt)
			n.rotation.y += dt * 2
			p.color_i = int(age * 2) % 3
			(n.get_node("Liquid") as MeshInstance3D).material_override = Models.mat((KING_POTION_COLORS if Models.king else POTION_COLORS)[p.color_i], 3)
			if age > 12:
				puff(n.position, Color.WHITE, 0.6); _remove_pickup(p)


# --- angels: they come for those who linger ---

func _update_angels(dt: float) -> void:
	for a in angels.duplicate():
		var n: Node3D = a.node
		if a.slain >= 0:
			n.position.y -= dt * 3
			n.rotation.z += dt * 6
			if time - a.slain > 0.6:
				puff(n.position, Color.WHITE, 1.2); sound("screech"); score += 75
				angels.erase(a); n.queue_free()
			continue
		var target: Vector3 = player.global_position + Vector3(0, 0.6, 0) if player_alive() else n.position + Vector3(0, 5, 0)
		var to := target - n.position
		if not a.struck: n.position += to.normalized() * a.speed * dt
		else: n.position += Vector3(0, 3, 0) * dt
		n.look_at(n.position + Vector3(to.x, 0, to.z) + Vector3(0.001, 0, 0), Vector3.UP)
		for wing in n.get_children():
			if wing.name.begins_with("Wing"): wing.rotation.x = sin(time * 10) * 0.5
		if not a.struck and to.length() < 0.9:
			a.struck = true
			hurt(2, to)
		if a.struck and n.position.y > 8:
			angels.erase(a); n.queue_free()


# --- the gateway: slides to a stop, opens, and takes you to the next tomb ---

func _update_gateways(dt: float) -> void:
	for g in gateways.duplicate():
		var n: Node3D = g.node
		if g.open_until < 0:
			var next: Vector3 = n.position + g.vel * dt
			if arena.blocked(next, 0.8): g.vel = -g.vel * 0.5
			else: n.position = next
			g.vel = g.vel.move_toward(Vector3.ZERO, 12 * dt)
			n.rotation.y += dt * 4
			if g.vel.length() < 0.2:
				g.open_until = time + 7
				sound("cannon2")
				for i in 4: puff(n.position + Vector3(0, 1, 0), Color("#ff30ff"), 0.8)
			continue
		var portal := n.get_node("Portal") as MeshInstance3D
		portal.material_override = Models.mat(Color(Models.SOUL if Models.king else Color(0.6, 0.1, 0.8), 0.5 + 0.3 * sin(time * 8)), 3)
		n.get_node("Ring").rotation.y += dt * 3
		if leaving < 0 and player_alive() and _near_player(n.position, 1.3):
			leaving = time
			messages.clear()                 # stage.gd draws "ENTERING GATEWAY..."
			sound("cannon2")
			puff(n.position + Vector3(0, 1, 0), Color("#ff30ff"), 1.5)
			player.visible = false
			player.process_mode = Node.PROCESS_MODE_DISABLED
		if time > g.open_until and leaving < 0:
			puff(n.position + Vector3(0, 1, 0), Color("#ff30ff"), 1.0)
			gateways.erase(g); n.queue_free()


func _update_ending(dt: float) -> void:
	if leaving >= 0 and time - leaving > 2:
		leaving = -100
		if not powerup.is_empty() and powerup.kind == "might": muscle = powerup.saved
		if level >= 10: finished.emit(true)
		else: next_level.emit(level + 1)
		return
	# the game ends at the next 13 s mark of the level after the body bursts
	if gone >= 0 and time > gone and mark(13, dt):
		gone = -100
		finished.emit(false)
	# the last level has no doors: kill the three wizards and a gateway opens home
	if level == 10 and not victory and player_alive() and time > 5 and _count_kind("magician") == 0:
		victory = true
		score += 50000
		message("VICTORY! FREE AT LAST!", 15)
		var g := Models.gateway()
		add_child(g)
		g.position = arena.center
		gateways.append({ node = g, vel = Vector3.ZERO, open_until = -1.0 })
		sound("cannon2")


# The look changed (V): the living enemies get new bodies, the angels new wings; souls, potions
# and shots in flight keep theirs for the moment they have left.
func restyle() -> void:
	arena.restyle()
	player.restyle()
	for en in get_children():
		if en is Enemy and en.model and not en.is_queued_for_deletion():
			var old: EnemyRig = en.model
			en.model = EnemyRig.new(en, en.kind)
			en.add_child(en.model)
			en.model.transform = old.transform
			old.queue_free()
	for a in angels:
		var old: Node3D = a.node
		var n := Models.angel()
		add_child(n)
		n.transform = old.transform
		a.node = n
		old.queue_free()


# --- effects ---

func puff(at: Vector3, color: Color, size := 0.6) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Models.sphere(0.5)
	m.material_override = Models.mat(Color(Models.tint(color), 0.8), 3)
	add_child(m)
	m.position = at
	m.scale = Vector3.ONE * size * 0.3
	fx.append({ node = m, life = 0.35, total = 0.35, grow = size })


func spark(at: Vector3) -> void:
	puff(at, Color("#fff0a0"), 0.35)


func trail(at: Vector3) -> void:
	puff(at + Vector3(0, 0.9, 0), Color("#7a0a14"), 0.9)


func blood(at: Vector3, damage: int) -> void:
	for i in clampi(damage / 40, 1, 6):
		puff(at + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3)), Color("#a00010"), 0.35)
	var splat := MeshInstance3D.new()
	splat.mesh = Models.cyl(0.4, 0.4, 0.01, 10)
	splat.material_override = Models.mat(Color("#600008"), 0, 1.0)
	add_child(splat)
	splat.position = Vector3(at.x + rng.randf_range(-0.4, 0.4), 0.02, at.z + rng.randf_range(-0.4, 0.4))
	splat.scale = Vector3.ONE * rng.randf_range(0.6, 1.4)
	fx.append({ node = splat, life = 6.0, total = 6.0, grow = 0.0 })


func _update_fx(dt: float) -> void:
	for b in fallen.duplicate():
		if b.lie(dt, arena) and fallen.size() <= 16: continue
		fallen.erase(b)
		b.queue_free()
	for f in fx:
		f.life -= dt
		if f.grow > 0:
			var k: float = 1.0 - f.life / f.total
			f.node.scale = Vector3.ONE * f.grow * (0.3 + k)
	for f in fx.filter(func(f): return f.life <= 0): f.node.queue_free()
	fx = fx.filter(func(f): return f.life > 0)
