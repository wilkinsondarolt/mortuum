# One thing in the arena: the body, an enemy, a soul, a puff of smoke...
class_name Ent
extends RefCounted

var data: GameData
var def: Dictionary
var kind: String
var x: float
var y: float
var mv: Dictionary
var dir := 0
var speed := 0.0
var decel := 0.0
var dead := false
var hidden := false
var anim := -1
var forced := -1
var frame := 0
var counter := 0.0
var done := false
var finished := -1
var repeats := 0
var born := 0
var stopped := false

# enemies
var stun := 0
var wounds := 0
var aggro := 0
var cooldown := 0
var charge := 0
var cast := 0
var hit_cool := 0
var blink_at := 0
# other kinds
var becomes := ""                   # nascent: what it turns into
var spell := ""                     # player spell: fire or lightning
var slain := 0                      # angel: when it was cut down
var struck := false                 # angel: it already hurt you
var rest := 0                       # potion: when it came to rest
var opened := false                 # gateway
# the body's race-car steering
var rot := 0
var reverse := false
var held := false
var bouncing := false               # going back the way it came until it has braked to a stop

# where the current image sits, filled in by box()
var bi: GameData.Img
var bx := 0
var by := 0

var _anims: Dictionary
var _entry_key := -1
var _entry = null
var _img_entry = null
var _img_frame := -1
var _img: GameData.Img


func _init(g, d: Dictionary, px: float, py: float, name: String) -> void:
	data = g.data
	def = d
	kind = name
	x = px; y = py
	mv = d.get("movement", {})
	_anims = d.get("anims", {})
	if mv.has("dirs"): dir = Mortuum.random_dir_from_mask(g, int(mv.dirs))
	if mv.has("moveAtStart") and int(mv.moveAtStart): speed = float(mv.get("speed", 0))
	if mv.has("deceleration") and int(mv.deceleration): decel = Mortuum.accel(int(mv.deceleration))
	born = g.t
	choose_anim()


func has(a: int) -> bool:
	return _anims.has(a) and not _anims[a].dirs.is_empty()


func auto_anim() -> int:
	if speed > 0 and has(1): return 1
	if has(0): return 0
	if _anims.is_empty(): return 0
	var keys := _anims.keys()
	keys.sort()
	return keys[0]


func choose_anim() -> void:
	var a := forced if forced >= 0 and has(forced) else auto_anim()
	if a != anim:
		anim = a; frame = 0; counter = 0; done = false
		var e = entry()
		repeats = e.repeat if e else 0


func force(a: int) -> void:
	forced = a; anim = -1; choose_anim()


func playing(a: int) -> bool:
	return anim == a and not done


# The animation for the current direction, or the nearest one it has.
func entry():
	var key := anim * 64 + dir
	if key == _entry_key: return _entry
	_entry_key = key
	_entry = null
	if not _anims.has(anim): return null
	var a: Dictionary = _anims[anim]
	if a.dirs.has(dir):
		_entry = a.dirs[dir]
		return _entry
	var bd := 99
	for k in a.keys:
		var d: int = min((k - dir + 32) % 32, (dir - k + 32) % 32)
		if d < bd or (d == bd and k > dir):
			bd = d; _entry = a.dirs[k]
	return _entry


func image() -> String:
	var e = entry()
	if e == null or e.frames.is_empty(): return ""
	return e.frames[min(frame, e.frames.size() - 1)]


func animate() -> void:
	finished = -1
	choose_anim()
	var e = entry()
	if e == null or done or (e.frames.size() <= 1 and e.repeat == 0): return
	counter += e.min_speed + (e.max_speed - e.min_speed) * min(100.0, speed) / 100.0
	while counter >= 100:
		counter -= 100
		frame += 1
		if frame < e.frames.size(): continue
		if e.repeat == 0:
			frame = min(e.back_to, e.frames.size() - 1); continue
		repeats -= 1
		if repeats > 0:
			frame = min(e.back_to, e.frames.size() - 1); continue
		frame = e.frames.size() - 1
		done = true
		finished = anim
		if forced == anim: forced = -1
		break


# Straight-line motion at the current speed, slowing down if the movement says so.
func glide() -> void:
	if speed <= 0: return
	x += Mortuum.COS[dir] * speed / 8.0
	y += Mortuum.SIN[dir] * speed / 8.0
	if decel > 0:
		speed = max(0.0, speed - decel)
		if speed == 0: stopped = true


# Path movement (movement type 5): walk the steps at their speed, then start again from where
# the thing was made if the path loops. Pauses are counted in hundredths of a second.
var _path_i := 0
var _path_done := 0.0
var _path_wait := 0
var _path_start = null

func follow_path() -> void:
	var steps: Array = mv.get("steps", [])
	if steps.is_empty() or _path_i >= steps.size(): return
	if _path_start == null: _path_start = Vector2(x, y)
	if _path_wait > 0:
		_path_wait -= Mortuum.TICK; return
	var budget: float = float(steps[_path_i][0]) / 8.0
	while budget > 0 and _path_i < steps.size():
		var st: Array = steps[_path_i]
		var length: float = maxf(1.0, float(st[4]))
		dir = int(st[1])
		var go := minf(budget, length - _path_done)
		x += float(st[2]) * go / length
		y += float(st[3]) * go / length
		_path_done += go
		budget -= go
		if _path_done >= length:
			_path_i += 1; _path_done = 0
			if int(st[5]) > 0:
				_path_wait = int(st[5]) * 10; budget = 0
			if _path_i >= steps.size() and int(mv.get("loop", 0)):
				_path_i = 0
				if int(mv.get("reposition", 0)):
					x = _path_start.x; y = _path_start.y


func look_at_point(px: float, py: float) -> void:
	dir = Mortuum.dir_to(x, y, px, py)


# Find the current image and its top-left corner (bi, bx, by). False when it shows nothing.
func box() -> bool:
	var e = entry()
	if e == null or e.frames.is_empty():
		bi = null; return false
	if e != _img_entry or frame != _img_frame:
		_img_entry = e; _img_frame = frame
		_img = data.image(e.frames[min(frame, e.frames.size() - 1)])
	bi = _img
	if bi == null: return false
	bx = floori(x - bi.hx + 0.5)
	by = floori(y - bi.hy + 0.5)
	return true


func near(o: Ent, r: float) -> bool:
	return absf(x - o.x) < r and absf(y - o.y) < r
