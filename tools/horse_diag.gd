extends SceneTree
## The horse lab, headless: a horse (gait settings from the G env var, as
## JSON) on flat ground for T seconds; where it got, its height, its tilt.
##   G='{"freq": 2.5}' godot --headless --path . --script res://tools/horse_diag.gd
const Horse = preload("res://scripts/horse.gd")

func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func(): print("TIMED OUT"); quit(1))
	_go.call_deferred()

func _go() -> void:
	var ticks := int(OS.get_environment("TICKS")) if OS.get_environment("TICKS") != "" else 240
	Engine.physics_ticks_per_second = ticks * 8
	Engine.time_scale = 8.0
	Engine.max_physics_steps_per_frame = 400
	var ground := StaticBody2D.new()
	var cs := CollisionShape2D.new()
	var shp := RectangleShape2D.new()
	shp.size = Vector2(100000, 200)
	cs.shape = shp
	ground.position = Vector2(0, 300)
	var mat := PhysicsMaterial.new()
	mat.friction = 1.0
	ground.physics_material_override = mat
	ground.add_child(cs)
	root.add_child(ground)
	var g := {}
	if OS.get_environment("G") != "":
		g = JSON.parse_string(OS.get_environment("G"))
	var h = Horse.new()
	root.add_child(h)
	h.build(Vector2(0, 200), 1, 1, 2, Color(0.6, 0.4, 0.2), g)
	if OS.get_environment("K") == "1":
		h.add_knight(Color(0.7, 0.2, 0.2))
	var T := float(OS.get_environment("T")) if OS.get_environment("T") != "" else 10.0
	var t := 0.0
	var next := 0.0
	var min_h := INF
	var max_ang := 0.0
	var fell_at := -1.0
	while t < T:
		await physics_frame
		h.control(1.0 / ticks)
		t += 1.0 / ticks
		min_h = minf(min_h, h.height())
		max_ang = maxf(max_ang, absf(h.body.rotation))
		if h.fallen and fell_at < 0.0:
			fell_at = t
		if t >= next:
			next += float(OS.get_environment("DT")) if OS.get_environment("DT") != "" else 1.0
			print("  t%.0f x%.0f h%.0f ang%.2f v%.0f down%s" % [t, h.x(), h.height(), h.body.rotation, h.body.linear_velocity.x, str(h.feet_down())])
	print("RESULT dist=%.0f speed=%.0f min_h=%.0f max_ang=%.2f fell=%.1f rider_off=%s holds=%s k_ang=%.2f" % [h.x(), h.x() / T, min_h, max_ang, fell_at, h.rider_off, str(h.holds.map(func(x): return x.name)), h.knight.rotation if h.knight else 0.0])
	quit(0)
