extends Node2D
## THE HORSE LAB: horses on their own, to get them walking. Four lanes, a
## horse in each, built differently - nothing holding them up or pulling them
## along; their legs are all they've got. Off the right edge: back on at the
## left. Fallen over: it lies there a moment, then a fresh one. Tap: start
## again. < BACK: the title.

const Horse = preload("res://scripts/horse.gd")
const LANES := [
	{"name": "STEADY TROTTER", "color": Color(0.55, 0.35, 0.2), "gait": {"catch": 10.0}},
	{"name": "WEAK-KNEED", "color": Color(0.85, 0.82, 0.75), "gait": {"catch": 10.0, "hip_kp": 100000.0, "hip_kd": 2000.0, "knee_kp": 100000.0, "knee_kd": 2000.0}},
	{"name": "QUICK STEPPER", "color": Color(0.3, 0.25, 0.22), "gait": {"catch": 10.0, "freq": 3.0, "stride": 9.0}},
	{"name": "BOUNDER", "color": Color(0.65, 0.5, 0.35), "gait": {"catch": 10.0, "freq": 2.2, "stride": 12.0, "offsets": [0.0, 0.0, PI, PI], "duty": 0.5, "lift": 10.0}},
]
const LANE_H := 62.0
const TICKS := 240

var horses: Array = []
var fallen_t: Array = []
var falls: Array = []
var started: Array = []
var stuck: Array = []  # [x a while back, how long it's been about there]
var _font: Font
var rng := RandomNumberGenerator.new()
var lanes: Array = []  # this set's horses: {name, color, gait, shape}


func _ready() -> void:
	Engine.physics_ticks_per_second = TICKS
	rng.randomize()
	_roll()
	for i in LANES.size():
		var g := StaticBody2D.new()
		var cs := CollisionShape2D.new()
		var shp := RectangleShape2D.new()
		shp.size = Vector2(2000, 20)
		cs.shape = shp
		g.position = Vector2(240, ground_y(i) + 10)
		g.collision_layer = 1 << i
		g.collision_mask = 0
		var mat := PhysicsMaterial.new()
		mat.friction = 1.0
		g.physics_material_override = mat
		g.add_child(cs)
		add_child(g)
		horses.append(null)
		fallen_t.append(0.0)
		falls.append(0)
		started.append(0.0)
		stuck.append([0.0, 0.0])
		_spawn(i)


## A new random set: each horse its own legs, body, neck, muscle tone, stride.
func _roll() -> void:
	lanes.clear()
	for i in LANES.size():
		var sh := {"thigh": rng.randf_range(11.0, 21.0), "shin": rng.randf_range(12.0, 23.0), "body": rng.randf_range(34.0, 62.0),
			"depth": rng.randf_range(10.0, 19.0), "neck": rng.randf_range(0.7, 1.4), "tone": rng.randf_range(0.45, 1.4)}
		var g := {"catch": 10.0, "freq": rng.randf_range(1.6, 3.0)}
		var kind := "TROT"
		var roll := rng.randf()
		if roll < 0.45:  # the pace: same-side legs together, long strides (the contests' gait)
			kind = "PACE"
			g.offsets = [0.0, PI, 0.0, PI]
			g.duty = 0.45
			g.level_feet = -1.0
			g.stride = (sh.thigh + sh.shin) * 0.38
		elif roll < 0.6:
			kind = "BOUND"
			g.offsets = [0.0, 0.0, PI, PI]
			g.duty = 0.5
		var kb := {"size": rng.randf_range(0.85, 1.2), "weight": rng.randf_range(0.7, 1.4), "grip": rng.randf_range(0.6, 1.5),
			"core": rng.randf_range(0.6, 1.4), "lance": rng.randf_range(60.0, 90.0), "lance_w": rng.randf_range(0.6, 1.5)}
		lanes.append({"knight": kb, "kname": "KNIGHT  SIZE %.1f  WEIGHT %.1f  GRIP %.1f  CORE %.1f  LANCE %d LONG, %.1f HEAVY" % [kb.size, kb.weight, kb.grip, kb.core, kb.lance, kb.lance_w], "name": "%s  LEGS %d+%d  BODY %dx%d  NECK %.1f  TONE %.1f  %.1f HZ" % [kind, sh.thigh, sh.shin, sh.body, sh.depth, sh.neck, sh.tone, g.freq],
			"color": Color.from_hsv(rng.randf_range(0.04, 0.1), rng.randf_range(0.2, 0.7), rng.randf_range(0.25, 0.9)), "gait": g, "shape": sh})


func ground_y(i: int) -> float:
	return 16.0 + LANE_H * (i + 1)


func _spawn(i: int) -> void:
	if horses[i] != null:
		horses[i].queue_free()
	var h := Horse.new()
	add_child(h)
	h.build(Vector2(40, ground_y(i)), 1, 1 << i, 1 << (i + 8), lanes[i].color, lanes[i].gait.duplicate(), lanes[i].shape)
	h.add_knight(Color.from_hsv(rng.randf(), 0.6, 0.7), lanes[i].knight)
	for p in [h.knight, h.k_head, h.k_leg, h.k_arm, h.lance]:  # (on this lane's ground)
		p.collision_mask = 1 << i
	h.knight.collision_mask |= 1 << (i + 8)  # (solid against their own horse)
	h.k_head.collision_mask |= 1 << (i + 8)
	horses[i] = h
	fallen_t[i] = 0.0
	started[i] = Time.get_ticks_msec() / 1000.0
	stuck[i] = [40.0, 0.0]


func _physics_process(dt: float) -> void:
	for i in horses.size():
		var h = horses[i]
		h.control(dt)
		if h.fallen:
			if fallen_t[i] == 0.0:
				falls[i] += 1
			fallen_t[i] += dt
			h.on = fallen_t[i] < 1.5  # (flails a bit, then gives up)
			if fallen_t[i] > 3.0:
				_spawn(i)
		elif h.x() > 500.0:
			_spawn(i)
		else:  # collapsed in a heap without going over: barely moved in 4 s, a fresh one
			if absf(h.x() - stuck[i][0]) > 15.0:
				stuck[i] = [h.x(), 0.0]
			stuck[i][1] += dt
			if stuck[i][1] > 4.0:
				falls[i] += 1
				_spawn(i)


func _process(_dt: float) -> void:
	queue_redraw()


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not e.pressed:
		if Rect2(4, 2, 40, 12).has_point(e.position):
			Engine.physics_ticks_per_second = 240
			get_tree().change_scene_to_file("res://scenes/main.tscn")
			return
		_roll()  # a new random set
		for i in horses.size():
			falls[i] = 0
			_spawn(i)


func font() -> Font:
	if _font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Roboto", "Segoe UI", "Arial", "sans-serif"])
		sf.font_weight = 700
		_font = sf
	return _font


func _draw() -> void:
	draw_rect(Rect2(-200, -200, 880, 670), Color(0.55, 0.72, 0.9))
	for i in LANES.size():
		var gy := ground_y(i)
		draw_rect(Rect2(-200, gy, 880, LANE_H - 46 if i < LANES.size() - 1 else 40), Color(0.78, 0.7, 0.5))
		draw_rect(Rect2(-200, gy, 880, 2), Color(0.55, 0.4, 0.25))
		var h = horses[i]
		var speed: float = (h.x() - 40.0) / maxf(0.5, Time.get_ticks_msec() / 1000.0 - started[i]) if h != null else 0.0
		var label := "%s   %d PX/S   FALLS %d" % [lanes[i].name, roundi(speed), falls[i]] + ("   RIDER OFF!" if h != null and h.rider_off else "")
		draw_string_outline(font(), Vector2(8, gy - LANE_H + 26), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color(0, 0, 0, 0.6))
		draw_string(font(), Vector2(8, gy - LANE_H + 26), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1))
		draw_string_outline(font(), Vector2(8, gy - LANE_H + 36), lanes[i].kname, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, 3, Color(0, 0, 0, 0.6))
		draw_string(font(), Vector2(8, gy - LANE_H + 36), lanes[i].kname, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(1.0, 0.9, 0.6))
	draw_rect(Rect2(0, 0, 480, 14), Color(0.1, 0.07, 0.05, 0.92))
	draw_string(font(), Vector2(6, 10), "< BACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.95, 0.9, 0.8))
	draw_string(font(), Vector2(170, 10), "THE HORSE LAB  -  TAP FOR NEW RANDOM HORSES", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.88, 0.5))
