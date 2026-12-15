# The AI player. Shared by the trainer (tools/evolve.mjs runs ai/train.gd) and watch mode
# (`godot --path godot -- --ai`).
#
# It is a hand-written strategy with knobs, and evolution tunes the knobs. A raw neural network
# would have to discover from nothing that a blow only hurts when the blade is moving fast, or that
# clearing a level means saving 90 souls for the Gate spell; this way it only has to learn how much
# of each thing to do. Every gene is a number in -1..1 that maps onto a range.
class_name Brain
extends RefCounted

const GENE_RANGES := {
	weapon = [0.5, 3.49],         # 1 sword, 2 mace, 3 axe
	engage = [10, 70],            # how close to drive to the target
	backoff = [0, 40],            # reverse if a foe is closer than this
	swingRange = [40, 160],       # start sweeping the blade when the target is this close
	turnWithSwing = [-1, 1],      # > 0: turn the body along with the sweep for extra force
	aimTol = [0.5, 6],            # how far off (in 32nds of a turn) before steering
	crossbowPull = [-150, 250],   # pretend crossbowmen are this much nearer
	magicianPull = [-150, 250],
	lootRange = [0, 500],         # fetch souls and potions when no foe is nearer than this
	dodgeRange = [0, 200],        # sidestep crossbow bolts and spells this close
	apocCrowd = [2, 10],          # cast Apocalypse when this many foes are within 200
	apocReserve = [0, 80],        # ...and souls stay at least this high afterwards
	gateAt = [90, 115],           # cast Gate once souls reach this
	gateCalm = [40, 250],         # ...and no foe is closer than this
	dragonMin = [1, 130],         # breathe fire when souls are at least this (130 = never)
	dragonCone = [0.5, 6],        # ...and the target is this close to straight ahead
	wallLook = [15, 70],          # how far ahead to look for walls
	sweepRest = [-1, 1],          # > 0: when idle, hold the blade wound back instead of centred
	fleeLife = [3, 6.5],          # at this much damage, back off from foes and fetch souls
	gateRush = [0, 1],            # > 0.5: drive into an opening gateway even with foes around
	spinRange = [0, 150],         # spin on the spot when a foe is this close: turning adds force to every blow
	spinDrive = [-0.2, 1],        # > 0: keep driving while spinning
	soulDash = [0, 300],          # grab a soul this close even in the middle of a fight (they fade fast)
	driveCone = [1, 9],           # only accelerate when the goal is within this of straight ahead
}

var p := {}
var phase := "wind"                 # the blade: 'wind' it back, then 'strike' through
var tap_wait := 0
var gate_cast := 0
var escape := 0
var escape_turn := 0
var stuck := 0
var last_x := 0.0
var last_y := 0.0
var mode := ""
var goal = null
var detour := false
var steer_to = null                 # where it is heading: the goal, or a waypoint around the walls
var prog_x := 0.0                   # progress check: where it was, and for how many ticks it drove
var prog_y := 0.0
var prog_ticks := 0
var prog_gas := 0
var roam = null                     # with nothing to do, walk to here
var roam_until := 0

# --- getting around walls: a grid of 8 px cells, free where the body fits ---
const CELL := 8
const GW := 87                      # 695 / 8, rounded up
const GH := 75
const NAV_R := 24                   # the body reaches 17..22 px from its centre
static var _navs := {}              # frame index -> PackedByteArray, 1 = free
static var _doors := {}             # frame index -> the doors' boxes, grown by NAV_R (doors block too)
var _field := PackedInt32Array()    # steps to the goal cell, -1 = unreachable
var _field_goal := Vector2i(-99, -99)
var _field_t := -99999
var _field_frame := -1


static func genes() -> Array:
	return GENE_RANGES.keys()


func _init(weights: Array) -> void:
	var names := genes()
	for i in names.size():
		var r: Array = GENE_RANGES[names[i]]
		var v: float = clampf(float(weights[i]) if i < weights.size() else 0.0, -1, 1)
		p[names[i]] = r[0] + (v + 1) / 2 * (r[1] - r[0])


static func dir_toward(b, o) -> float:   # in 32nds, like the game
	return atan2(-(o.y - b.y), o.x - b.x) * 16 / PI

static func rel(a: float, b: float) -> float:   # a - b, in -16..16
	return fposmod(a - b + 16, 32) - 16

static func dist(a, b) -> float:
	return Vector2(a.x - b.x, a.y - b.y).length()


static func wall_ahead(g: Mortuum, b: Ent, d: float, reach: float) -> bool:
	var a := d * PI / 16
	for r in [reach * 0.5, reach]:
		var x := Mortuum.js_round(b.x + cos(a) * r)
		var y := Mortuum.js_round(b.y - sin(a) * r)
		if x < 8 or y < 8 or x >= 687 or y >= 592 or g.is_obstacle(x, y): return true
	return false


static func nav(g: Mortuum) -> PackedByteArray:
	if _navs.has(g.frame_index): return _navs[g.frame_index]
	var doors: Array[Rect2] = []
	for d in g.all("door"):
		if d.box(): doors.append(Rect2(d.bx, d.by, d.bi.w, d.bi.h).grow(NAV_R))
	_doors[g.frame_index] = doors
	var free := PackedByteArray()
	free.resize(GW * GH)
	for cy in GH:
		for cx in GW:
			var x := cx * CELL + CELL / 2
			var y := cy * CELL + CELL / 2
			var ok := x >= NAV_R and y >= NAV_R and x < Mortuum.FIELD.end.x - NAV_R and y < 600 - NAV_R \
				and not GameData.any_in(g.sums, x - NAV_R, y - NAV_R, x + NAV_R + 1, y + NAV_R + 1)
			for r in doors:
				if r.has_point(Vector2(x, y)): ok = false
			free[cy * GW + cx] = 1 if ok else 0
	_navs[g.frame_index] = free
	return free


# Is the straight way from a to b clear for something r pixels wide?
static func clear_line(g: Mortuum, a, b, r := 21) -> bool:
	nav(g)
	var doors: Array = _doors[g.frame_index]
	var v := Vector2(b.x - a.x, b.y - a.y)
	var n := maxi(1, int(v.length() / 6))
	for i in range(1, n + 1):
		var x := int(a.x + v.x * i / n)
		var y := int(a.y + v.y * i / n)
		if x < r or y < r or x >= Mortuum.FIELD.end.x - r or y >= 600 - r: return false
		if GameData.any_in(g.sums, x - r, y - r, x + r + 1, y + r + 1): return false
		for d in doors:
			if d.grow(r - NAV_R).has_point(Vector2(x, y)): return false
	return true


static func cell_of(free: PackedByteArray, p) -> Vector2i:
	var c := Vector2i(clampi(int(p.x) / CELL, 0, GW - 1), clampi(int(p.y) / CELL, 0, GH - 1))
	if free[c.y * GW + c.x]: return c
	for r in range(1, 6):   # the nearest free cell
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r: continue
				var x := c.x + dx
				var y := c.y + dy
				if x >= 0 and y >= 0 and x < GW and y < GH and free[y * GW + x]: return Vector2i(x, y)
	return c


static func center(c: Vector2i) -> Vector2:
	return Vector2(c.x * CELL + CELL / 2, c.y * CELL + CELL / 2)


const NEIGHBOURS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

# Steps from every cell to the goal cell (breadth first; no cutting corners).
func _flood(free: PackedByteArray, goal_c: Vector2i) -> void:
	_field.resize(GW * GH)
	_field.fill(-1)
	var queue := PackedInt32Array([goal_c.y * GW + goal_c.x])
	_field[queue[0]] = 0
	var head := 0
	while head < queue.size():
		var i := queue[head]; head += 1
		var x := i % GW
		var y := i / GW
		for k in 8:
			var o: Vector2i = NEIGHBOURS[k]
			var nx := x + o.x
			var ny := y + o.y
			if nx < 0 or ny < 0 or nx >= GW or ny >= GH: continue
			var j := ny * GW + nx
			if _field[j] >= 0 or not free[j]: continue
			if k >= 4 and (not free[y * GW + nx] or not free[ny * GW + x]): continue
			_field[j] = _field[i] + 1
			queue.append(j)


# Where to head for to reach `aim`: straight at it if the way is clear, else the farthest point
# along the shortest path around the walls that can be seen from here.
func waypoint(g: Mortuum, b: Ent, aim):
	detour = false
	if clear_line(g, b, aim): return aim
	var free := nav(g)
	var gc := cell_of(free, aim)
	if _field_frame != g.frame_index or maxi(absi(gc.x - _field_goal.x), absi(gc.y - _field_goal.y)) > 2 or g.t - _field_t > 1000:
		_flood(free, gc)
		_field_goal = gc; _field_t = g.t; _field_frame = g.frame_index
	var c := cell_of(free, b)
	if _field[c.y * GW + c.x] < 0: return aim   # cut off: go straight and hope
	var best = null
	for step in 14:
		var here := _field[c.y * GW + c.x]
		if here <= 0: break
		var next := c
		for o in NEIGHBOURS:
			var n: Vector2i = c + o
			if n.x < 0 or n.y < 0 or n.x >= GW or n.y >= GH: continue
			var v := _field[n.y * GW + n.x]
			if v >= 0 and v < _field[next.y * GW + next.x]: next = n
		if next == c: break
		c = next
		var p := center(c)
		if best == null or clear_line(g, b, p): best = p
		else: break
	if best == null: return aim
	detour = true
	return best


func drive(g: Mortuum, keys: Dictionary) -> void:
	keys.clear()
	if g.scene != "level": return
	var b := g.body
	if b == null or g.intro < 0:
		keys["Enter"] = true; return
	if g.dying or g.leaving: return
	if tap_wait > 0: tap_wait -= 1
	var want := { gas = 0, turn = 0, swing = 0 }
	var heading: float = b.dir + 16 if b.reverse else b.dir

	# --- choose what to go for ---
	var foes := g.enemies()
	var target: Ent = null
	var best := INF
	var nearest_foe := INF
	for e in foes:
		var d := dist(b, e)
		nearest_foe = min(nearest_foe, d)
		if e.kind == "crossbowman": d -= p.crossbowPull
		if e.kind == "magician": d -= p.magicianPull
		if d < best:
			best = d; target = e
	var gates := g.all("gateway")
	var gate: Ent = null if gates.is_empty() else gates[0]
	var hurt: bool = g.life >= p.fleeLife
	var loot: Ent = null
	for l in g.all("soul") + g.all("Potion"):
		if loot == null or dist(b, l) < dist(b, loot): loot = l

	var aim = null
	mode = "fight"
	if gate and (gate.playing(13) or gate.speed == 0) and (p.gateRush > 0.5 or nearest_foe > 80):
		aim = gate; mode = "gate"
	elif loot and (dist(b, loot) < min(nearest_foe, p.lootRange) or dist(b, loot) < p.soulDash or (hurt and dist(b, loot) < 300)):
		aim = loot; mode = "loot"
	elif target: aim = target
	elif loot:
		aim = loot; mode = "loot"
	# nothing to do: walk about the room instead of standing still, ready for the next arrivals
	if aim == null:
		if roam == null or g.t > roam_until or dist(b, roam) < 30:
			var free := nav(g)
			for tries in 20:
				var c := Vector2i(g.rng.randi_range(4, GW - 5), g.rng.randi_range(4, GH - 5))
				if free[c.y * GW + c.x]:
					roam = center(c); break
			roam_until = g.t + 5000
		aim = roam; mode = "roam"
	else: roam = null

	# drifting souls and potions: aim where they will be when we get there
	if mode == "loot" and aim.speed > 0:
		var ticks: float = min(40.0, dist(b, aim) / 3.5)
		var a: float = aim.dir * PI / 16
		aim = Vector2(clampf(aim.x + cos(a) * aim.speed / 8 * ticks, 20, 675), clampf(aim.y - sin(a) * aim.speed / 8 * ticks, 20, 580))
	goal = aim

	# --- steer ---
	if aim != null:
		var d := dist(b, aim)
		var steer = waypoint(g, b, aim)
		var around := detour                          # a wall is in the way: follow the path
		steer_to = steer
		var off := rel(dir_toward(b, steer), heading)
		if absf(off) > p.aimTol: want.turn = 1 if off > 0 else -1
		var near: float = (p.engage + 60 if hurt else p.engage) if mode == "fight" and not around else 0.0
		if absf(off) < p.driveCone and d > near: want.gas = 1
		elif absf(off) >= p.driveCone and b.speed > 12: want.gas = -1   # slow down to turn
		if mode == "fight" and not around and (d < p.backoff or (hurt and d < near)): want.gas = -1

	# dodge missiles coming at us: turn across their path
	for s in g.all("crossbow bolt") + g.all("enemy spell") + g.all("enemy spell 2") + g.all("angel"):
		if dist(b, s) > p.dodgeRange: continue
		if absf(rel(dir_toward(s, b), s.dir)) >= 3: continue   # not coming at us
		want.turn = 1 if rel(s.dir + 8, heading) > 0 else -1
		want.gas = 1
		break
	# walls
	if want.gas > 0 and wall_ahead(g, b, heading, p.wallLook):
		var l := wall_ahead(g, b, heading + 6, p.wallLook)
		var r := wall_ahead(g, b, heading - 6, p.wallLook)
		want.turn = -1 if l and not r else 1
		if l and r: want.gas = -1

	# --- spinning: holding a turn builds "turn power", which adds a full swing to each blow ---
	var spinning := false
	if nearest_foe < p.spinRange and mode == "fight":
		spinning = true
		want.turn = 1
		want.swing = 1
		want.gas = 1 if p.spinDrive > 0 and nearest_foe > 25 else 0

	# --- stuck against something the wall probes missed: back off and turn for a moment ---
	if escape > 0:
		escape -= 1; want.gas = -1; want.turn = escape_turn
	elif want.gas > 0:
		if absf(b.x - last_x) + absf(b.y - last_y) < 0.5: stuck += 1
		else: stuck = 0
		if stuck > 12:
			stuck = 0; escape = 25; escape_turn = 1 if g.rng.randf() < 0.5 else -1
	else: stuck = 0
	last_x = b.x; last_y = b.y
	# ...or grinding along it: driving for most of a second and getting nowhere
	prog_ticks += 1
	if want.gas > 0 and not spinning: prog_gas += 1
	if prog_ticks >= 50:
		if prog_gas >= 35 and absf(b.x - prog_x) + absf(b.y - prog_y) < 12 and escape == 0:
			escape = 25; escape_turn = 1 if g.rng.randf() < 0.5 else -1
			_field_t = -99999
		prog_ticks = 0; prog_gas = 0; prog_x = b.x; prog_y = b.y

	# --- the blade: wind it back on the far side, then sweep it through the target at speed ---
	if spinning:
		pass
	elif target and nearest_foe < p.swingRange:
		var side := signf(rel(dir_toward(b, target), b.dir))   # which side of the body the foe is on
		if side == 0: side = 1
		if phase == "wind":
			want.swing = -side                                  # away from the foe
			if g.swing * side <= -8: phase = "strike"
		else:
			want.swing = side                                   # through the foe
			if g.swing * side >= 8: phase = "wind"
		# turning the same way as the strike puts the body into the blow
		if phase == "strike" and p.turnWithSwing > 0: want.turn = side
		# keep blade's length away while winding up, so the blade is not resting in them
		if phase == "wind" and nearest_foe < p.engage: want.gas = -1
	else:
		phase = "wind"
		var rest := 9 * (signi(g.swing) if g.swing else 1) if p.sweepRest > 0 else 0   # stay wound back, ready
		if g.swing < rest - 1: want.swing = 1
		elif g.swing > rest + 1: want.swing = -1

	# --- spells: 1 Dragon, 3 Apocalypse, 4 Gate ---
	var crowd := 0
	for e in foes:
		if dist(b, e) < 200 and (g.level < 10 or e.kind != "magician"): crowd += 1
	var gate_at: float = p.gateAt if g.rules.gate else INF      # level 10: nothing to save for
	var spell := 0
	if gate: spell = 0
	elif g.rules.gate and g.soul >= p.gateAt and nearest_foe > p.gateCalm and not wall_ahead(g, b, b.dir, 120) and g.t - gate_cast > 3000: spell = 4
	elif g.soul >= 40 + p.apocReserve and crowd >= p.apocCrowd and g.soul < gate_at - 10: spell = 3
	elif g.soul >= p.dragonMin and target and g.soul < gate_at - 20 \
			and absf(rel(dir_toward(b, target), b.dir)) < p.dragonCone and dist(b, target) < 300: spell = 1
	if spell:
		if g.spell != spell:
			if not tap_wait:
				keys["Space"] = true; tap_wait = 2
		elif spell == 1: keys["KeyW"] = true
		elif not tap_wait and not g.keys.has("KeyW"):
			keys["KeyW"] = true; tap_wait = 2
			if spell == 4: gate_cast = g.t

	# --- weapon ---
	var weapon := mini(Mortuum.js_round(p.weapon), g.rules.weapons)      # the best it has found
	if g.weapon != weapon and g.weapon != 4 and not tap_wait:
		keys["Digit%d" % weapon] = true; tap_wait = 2

	# --- keys; driving keys are swapped while reversing ---
	var fwd := "ArrowDown" if b.reverse else "ArrowUp"
	var back := "ArrowUp" if b.reverse else "ArrowDown"
	if want.gas > 0: keys[fwd] = true
	elif want.gas < 0: keys[back] = true
	if want.turn > 0: keys["ArrowLeft"] = true
	elif want.turn < 0: keys["ArrowRight"] = true
	if want.swing > 0: keys["KeyQ"] = true
	elif want.swing < 0: keys["KeyE"] = true


# Feed held keys to the game the same way a keyboard does: a key that goes down this tick is "pressed".
static func apply_keys(g: Mortuum, keys: Dictionary) -> void:
	for k in keys:
		if not g.keys.has(k): g.pressed[k] = true
	g.keys = keys.duplicate()


# Play one whole game without drawing. Returns how it went.
static func play_game(g: Mortuum, weights: Array, seed: int, max_minutes := 15.0) -> Dictionary:
	var brain := Brain.new(weights)
	var keys := {}
	g.rng.seed = seed
	g.persist = false
	g.muted = true
	g.keys = {}
	g.pressed = {}
	g.new_game(1)
	var ticks := 0
	var alive := 0
	var best := 1
	var gates := 0
	var had := false
	var max_soul := 0
	var souls := 0
	var prev_soul := 0
	var limit := int(max_minutes * 60 * 50)
	while g.scene == "level" and ticks < limit:
		brain.drive(g, keys)
		apply_keys(g, keys)
		g.update()
		ticks += 1
		if g.body and not g.dying: alive += 1
		var has := g.count("gateway") > 0
		if has and not had: gates += 1
		had = has
		best = max(best, g.level)
		max_soul = max(max_soul, g.soul)
		if g.soul > prev_soul: souls += 1
		prev_soul = g.soul
	var timed_out := g.scene == "level"
	if timed_out: g.game_over(false)
	return { total = g.total, score = g.score, kills = g.kills, level = best, won = g.won, seconds = alive / 50.0,
		timedOut = timed_out, gates = gates, maxSoul = max_soul, souls = souls }
