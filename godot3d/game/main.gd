# The program: title screen, the levels in turn, game over; the keyboard and mouse.
#
# Command line (after `--`):
#   --level N        start at level N
#   --seed N         fixed dice, for replaying the same game
#   --demo           a simple bot plays (for trying things out and for screenshots)
#   --shot FILE      save a screenshot after --ticks N physics ticks (default 300), then quit
#   --selftest       run the checks in tests/selftest.gd and quit (use with --headless)
#   --data DIR       where the exported game is (default ../web/data)
class_name Main
extends Node

const RANKS := [[1000000, "ALMIGHTY LORD OF DEATH"], [750000, "AVATAR OF DOOM"], [500000, "DARK LORD"],
	[225000, "SPECTRE OF DREAD"], [100000, "RENOWNED SLAUGHTERER"], [50000, "WALKING NIGHTMARE"],
	[10000, "HORROR FROM THE GRAVE"], [3000, "SMALL-TIME SLAYER"], [499, "UNDEAD WEENIE"], [-1, "NECROMORON"]]
const HIGH_SCORE_FILE := "user://highscore"
const MOUSE_SENS := 0.0028

var data: GameData
var streams := {}
var scene := "title"
var world: World
var hud: Hud
var error := ""
var help := false
var muted := false
var high_score := 0
var seed := -1
var demo := false
var bot: Bot
var scripted := false               # a test sets the controls itself

# the end of a game
var won := false
var score := 0
var kills := 0
var bonus := 0
var total := 0
var last_level := 1
var rank := ""
var new_high := false
var previous_high := 0

var _turn := 0.0
var _pitch := 0.0
var _title_cam: Camera3D
var _title_arena: Node3D
var _shot := ""
var _shot_ticks := 300


func _ready() -> void:
	_input_map()
	hud = Hud.new()
	hud.main = self
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	layer.add_child(hud)
	var dir := GameData.find_dir()
	if dir == "":
		error = "Game data not found: run `npm run export` first (see README), or pass --data DIR."
		push_error(error)
		if OS.get_cmdline_user_args().has("--selftest"): get_tree().quit(1)
		return
	data = GameData.new(dir)
	streams = data.sound_streams()
	if FileAccess.file_exists(HIGH_SCORE_FILE): high_score = int(FileAccess.get_file_as_string(HIGH_SCORE_FILE))
	var args := OS.get_cmdline_user_args()
	seed = _arg(args, "--seed", -1)
	demo = args.has("--demo")
	if args.has("--shot"):
		_shot = args[args.find("--shot") + 1]
		_shot_ticks = _arg(args, "--ticks", 300)
	if args.has("--selftest"):
		var t = load("res://tests/selftest.gd").new()
		add_child(t)
		t.run(self)
		return
	if args.has("--level"): new_game(_arg(args, "--level", 1))
	else: _show_title()


static func _arg(args: PackedStringArray, name: String, dflt: int) -> int:
	var i := args.find(name)
	return int(args[i + 1]) if i >= 0 and i + 1 < args.size() else dflt


func _input_map() -> void:
	var keys := {
		forward = [KEY_W, KEY_UP], back = [KEY_S, KEY_DOWN], left = [KEY_A, KEY_LEFT], right = [KEY_D, KEY_RIGHT],
		jump = [KEY_SPACE], dash = [KEY_SHIFT], swap_hand = [KEY_F], next_spell = [KEY_Q], cast = [KEY_E],
		weapon_1 = [KEY_1], weapon_2 = [KEY_2], weapon_3 = [KEY_3],
	}
	for action in keys:
		if InputMap.has_action(action): continue
		InputMap.add_action(action)
		for k in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)


# --- scenes ---

func _show_title() -> void:
	scene = "title"
	_capture(false)
	if data == null: return
	# behind the title, the first crypt slowly turns
	var a := Arena.new()
	add_child(a)
	a.build(data, 1)
	_title_arena = a
	_title_cam = Camera3D.new()
	a.add_child(_title_cam)
	_title_cam.current = true


func _clear_title() -> void:
	if _title_arena:
		_title_arena.queue_free()
		_title_arena = null


func new_game(level := 1) -> void:
	_clear_title()
	_start_level(level, { score = 0, kills = 0, muscle = 1, soul = 0 })


func _start_level(level: int, carried: Dictionary) -> void:
	if world:
		world.queue_free()
		remove_child(world)
	world = World.new()
	world.muted = muted
	add_child(world)
	world.start(data, level, carried, streams, seed)
	# deferred: these fire from inside the world's own update, which must finish first
	world.finished.connect(_game_over, CONNECT_DEFERRED)
	world.next_level.connect(func(n): _start_level(n, { score = world.score, kills = world.kills, muscle = world.muscle, soul = world.soul }), CONNECT_DEFERRED)
	scene = "level"
	bot = Bot.new() if demo else null
	_capture(not demo)


func _game_over(did_win: bool) -> void:
	won = did_win
	score = world.score
	kills = world.kills
	last_level = world.level
	bonus = kills * kills * last_level / 3
	total = score + bonus
	previous_high = high_score
	new_high = total > high_score
	if new_high:
		high_score = total
		var f := FileAccess.open(HIGH_SCORE_FILE, FileAccess.WRITE)
		if f: f.store_string(str(total))
	for r in RANKS:
		if total > r[0]:
			rank = r[1]; break
	world.queue_free()
	world = null
	scene = "over"
	_show_title_backdrop()


func _show_title_backdrop() -> void:
	_capture(false)
	var a := Arena.new()
	add_child(a)
	a.build(data, 1)
	_title_arena = a
	_title_cam = Camera3D.new()
	a.add_child(_title_cam)
	_title_cam.current = true


func _capture(on: bool) -> void:
	if DisplayServer.get_name() == "headless": return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


# --- input ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F1:
				help = not help
				if world: world.paused = help or world.paused
				return
			KEY_M:
				muted = not muted
				if world: world.muted = muted
				return
			KEY_ESCAPE:
				if help: help = false
				if scene == "level" and world:
					world.paused = not world.paused
					_capture(not world.paused and not demo)
				return
		if scene == "title":
			if event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]: new_game(1)
			elif event.physical_keycode >= KEY_0 and event.physical_keycode <= KEY_9:
				var n: int = event.physical_keycode - KEY_0
				new_game(10 if n == 0 else n)
		elif scene == "over" and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_clear_title()
			_show_title()
	elif event is InputEventMouseButton and event.pressed:
		if help:
			help = false; return
		if scene == "title" and event.button_index == MOUSE_BUTTON_LEFT: new_game(1)
		elif scene == "level" and world:
			if world.paused:
				world.paused = false
				_capture(not demo)
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP: world.choose_weapon(world.weapon + 1)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: world.choose_weapon(world.weapon - 1)
	elif event is InputEventMouseMotion and scene == "level" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_turn -= event.relative.x * MOUSE_SENS
		_pitch -= event.relative.y * MOUSE_SENS


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and world and scene == "level" and not demo and _shot == "":
		world.paused = true
		_capture(false)


func _physics_process(dt: float) -> void:
	if _title_cam and _title_arena:
		var t := Time.get_ticks_msec() / 9000.0
		_title_cam.position = Arena.SIZE.x / 2 * Vector3(1, 0, 0) + Vector3(0, 0, Arena.SIZE.y / 2) + Vector3(cos(t) * 16, 9, sin(t) * 14)
		_title_cam.look_at(Vector3(Arena.SIZE.x / 2, 0, Arena.SIZE.y / 2))
	if scene == "level" and world and not world.paused:
		var c := world.player.controls
		if scripted: pass
		elif bot:
			bot.drive(world, c, dt)
		else:
			c.move = Vector2(Input.get_axis("left", "right"), Input.get_axis("back", "forward"))
			c.jump = Input.is_action_just_pressed("jump")
			c.dash = Input.is_action_just_pressed("dash")
			c.swing_left = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			c.swing_right = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
			c.swap_hand = Input.is_action_just_pressed("swap_hand")
			c.next_spell = Input.is_action_just_pressed("next_spell")
			c.cast = Input.is_action_pressed("cast")
			c.turn = _turn
			for n in [1, 2, 3]:
				if Input.is_action_just_pressed("weapon_%d" % n): world.choose_weapon(n)
			world.cam_pitch.rotation.x = clampf(world.cam_pitch.rotation.x + _pitch, -1.0, 0.45)
		_turn = 0
		_pitch = 0
	if _shot != "":
		_shot_ticks -= 1
		if _shot_ticks == 0: _take_shot()


func _take_shot() -> void:
	for i in 3: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_shot)
	get_tree().quit()
