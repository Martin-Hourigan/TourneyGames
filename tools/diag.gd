extends SceneTree
## Tuning: contests played out with the puppets, what happens printed.
## godot --headless --path . --script res://tools/diag.gd -- joust ring quintain  (S=n: which knights)
const Knights = preload("res://scripts/knights.gd")
const Arena = preload("res://scripts/arena.gd")

func _initialize() -> void:
	create_timer(150.0).timeout.connect(func(): print("TIMED OUT"); quit(1))
	_go.call_deferred()

func _go() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var roster := Knights.make(rng)
	Engine.time_scale = 10.0
	Engine.physics_ticks_per_second = 1200
	Engine.max_physics_steps_per_frame = 200
	for ev in OS.get_cmdline_user_args():
		var n := 2 if ev == "joust" else 3
		var a = Arena.new()
		root.add_child(a)
		a.setup(ev, roster.slice(int(OS.get_environment("S")), int(OS.get_environment("S")) + n), 11 + int(OS.get_environment("S")))
		var t := 0.0
		var last := -1.0
		while not a.finished and t < 200.0:
			await physics_frame
			t += 1.0 / 120.0
			if t - last > float(OS.get_environment("DT") if OS.get_environment("DT") != "" else "0.5") and not a.rigs.is_empty():
				last = t
				var r = a.rigs[0]
				print("  t%.1f %s x%.0f y%.0f ang%.2f v%.0f seated%s k_ang%.2f kw%.2f lance%.2f helm%.2f" % [t, a.label, r.x(), r.torso.global_position.y, r.torso.rotation, r.torso.linear_velocity.x, r.seated, r.knight.rotation, r.knight.angular_velocity, r.lance.rotation if r.lance else 0.0, r.helm.rotation])
			for s in a.said:
				print("%.1f  %s" % [t, s])
			a.said.clear()
		print(ev, " done ", a.finished, " in ", t, " scores ", a.scores)
		a.queue_free()
	quit(0)
