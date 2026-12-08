extends Node2D
## A contest, played out with the puppets (side-on, real bodies knocking into
## each other - nothing decided beforehand):
## THE JOUST: the two ride at each other (either side of the tilt - the horses
## pass through each other, the lances and knights don't). A lance into the
## other knight: a point (the helm, 2); hit hard, the lance shatters; jolted
## out of the saddle: UNHORSED, and that's the joust. Three passes; level:
## more; then the herald's coin.
## RUNNING AT THE RING: one at a time at a ring hanging on a rope - the lance
## tip has to go through it (then it rides off on the lance); clip it and it
## swings. Three rounds, the ring smaller (and worth more) each time.
## THE QUINTAIN: one at a time at a shield on an arm that spins about the top
## of a post, a sandbag on the other end. Hit the shield (a point; it spins
## fast - a mighty blow, another) - and the sandbag comes round: still under
## it, it gets you (nothing for that run - and maybe off you come).

const Horse = preload("res://scripts/horse.gd")
const Part = preload("res://scripts/part.gd")
const Painter = preload("res://scripts/painter.gd")
const Art = preload("res://scripts/art.gd")
const Events = preload("res://scripts/events.gd")

const GROUND := 214.0
const G_BIT := 1
const HORSE_A := 2
const HORSE_B := 4
const A_BIT := 8  # (the knights)
const B_BIT := 16
const LANCE_A := 32
const LANCE_B := 64
const PROP := 128
const RING_X := 300.0
const POST_X := 300.0
const PIVOT_Y := GROUND - 100.0

var event := ""
var ks: Array = []
var rng := RandomNumberGenerator.new()
var rigs: Array = []
var scores: Array = []
var label := ""
var rider := -1  # (ring, quintain) whose run it is
var round_n := 0
var pass_n := 0
var t := 0.0
var state := "go"  # go, after
var after := 0.0
var finished := false
var winner := -1
var said: Array = []  # new lines for the commentator (the screen takes them)
var cheer := 0.0
var sparks: Array = []  # [p, v, life, colour]
var bits: Array = []  # what's left lying about this run (lance pieces)
var scored := [false, false]
var aim_err := [Vector2.ZERO, Vector2.ZERO]
var _once := {}
# the ring
var ring: RigidBody2D
var ring_hold: PinJoint2D
var ring_r := 7.0
var speared := false
var props: Array = []
# the quintain
var rotor: RigidBody2D
var run_pts := 0
var hit_at := -1.0
var whacked := false


func setup(ev: String, knights: Array, seed_value: int) -> void:
	event = ev
	ks = knights
	rng.seed = seed_value
	scores = []
	scores.resize(ks.size())
	scores.fill(0)
	var back := Painter.new()
	back.z_index = -5
	back.paint = _draw_back
	add_child(back)
	var ground := StaticBody2D.new()
	var cs := CollisionShape2D.new()
	var shp := RectangleShape2D.new()
	shp.size = Vector2(3000, 200)
	cs.shape = shp
	ground.position = Vector2(240, GROUND + 100)
	ground.collision_layer = G_BIT
	ground.collision_mask = 0
	var mat := PhysicsMaterial.new()
	mat.friction = 0.9
	mat.bounce = 0.15
	ground.physics_material_override = mat
	ground.add_child(cs)
	add_child(ground)
	if event == "joust":
		var fence := Painter.new()
		fence.z_index = 0
		fence.paint = _draw_tilt
		add_child(fence)
	var front := Painter.new()
	front.z_index = 4
	front.paint = _draw_sparks
	add_child(front)
	if event == "joust":
		_start_pass()
	else:
		rider = 0
		round_n = 0
		_start_run()


func say(s: String) -> void:
	said.append(s)


func _say_once(key: String, s: String) -> void:
	if _once.has(key):
		return
	_once[key] = true
	say(s)


func _clear() -> void:
	for r in rigs:
		r.queue_free()
	rigs.clear()
	for b in bits + props:
		if is_instance_valid(b):
			b.queue_free()
	bits.clear()
	props.clear()
	ring = null
	rotor = null
	_once.clear()


## A horse (the horse lab's: muscles, gravity) with the knight on it - its
## build from the knight's record: their horse's speed and balance, their
## strength and nerve (kept to builds that can mostly ride).
func _new_rig(k: Dictionary, d: int, x: float, side: int) -> Node2D:
	var r := Horse.new()
	r.z_index = 1 if side == 0 else -1
	add_child(r)
	r.k = k
	var h := hash(k.name)
	var u := func(n: int) -> float: return float((h >> (n * 4)) & 15) / 15.0  # (the same build every time for this knight)
	var shape := {"thigh": 15.0 + 3.0 * u.call(0), "shin": 16.0 + 4.0 * u.call(1), "body": 44.0 + 8.0 * u.call(2), "depth": 12.0 + 3.0 * u.call(3),
		"neck": 0.9 + 0.3 * u.call(4), "tone": 1.05 + 0.4 * k.get("balance", 0.6)}
	var gait := {"catch": 10.0, "offsets": [0.0, PI, 0.0, PI], "duty": 0.45, "level_feet": -1.0, "stride": 11.0, "freq": 1.7 + 0.8 * k.speed * (1.15 if k.temper == "reckless" else (0.88 if k.temper == "cautious" else 1.0))}
	var build_k := {"size": 0.95 + 0.15 * u.call(5), "weight": 0.9 + 0.3 * u.call(6), "grip": 1.25 + 0.4 * k.nerve + 0.3 * k.strength,
		"core": 0.8 + 0.5 * k.strength, "lance": 70.0 + 10.0 * u.call(7), "lance_w": 0.8}
	r.build(Vector2(x, GROUND), d, G_BIT, HORSE_A if side == 0 else HORSE_B, Color(k.horse), gait, shape)
	r.add_knight(Color(k.arms.field), build_k)
	if side == 0:  # (lances hit the other knight and the props - not horses, not each other)
		r.set_layers(A_BIT, G_BIT | LANCE_B | PROP, LANCE_A, G_BIT | B_BIT | PROP)
	else:
		r.set_layers(B_BIT, G_BIT | LANCE_A | PROP, LANCE_B, G_BIT | A_BIT | PROP)
	r.lance.contact_monitor = true
	r.lance.max_contacts_reported = 4
	r.lance.body_entered.connect(_lance_hit.bind(side, r))
	rigs.append(r)
	return r


func _roll_aim(side: int) -> void:
	var k: Dictionary = ks[side] if event == "joust" else ks[rider]
	var skill: float = k.skill[event]
	var wild := 1.3 if k.temper == "reckless" else (0.8 if k.temper == "cautious" else 1.0)
	aim_err[side] = Vector2(0, rng.randfn(0.0, (3.0 + (1.0 - skill) * 16.0) * wild))


# ── Each step ────────────────────────────────────────────────────────────────

func _physics_process(dt: float) -> void:
	if rigs.is_empty():
		return
	if finished:  # (they carry on wobbling about)
		for r in rigs:
			r.control(dt)
		return
	t += dt
	cheer = maxf(0.0, cheer - dt)
	for i in rigs.size():
		var r = rigs[i]
		_aim(i, r)
		r.control(dt)
		for n in r.news:
			_news(n, r)
		r.news.clear()
	match event:
		"joust":
			_joust_step(dt)
		"ring":
			_ring_step(dt)
		"quintain":
			_quintain_step(dt)


func _aim(i: int, r) -> void:
	var target := Vector2.ZERO
	match event:
		"joust":
			var other = rigs[1 - i]
			target = other.knight.global_position + Vector2(0, -6)
			if r.k.temper == "showoff" and other.helm != null:  # (going for the helm: more points, harder to hit)
				target = other.helm.global_position
		"ring":
			target = ring.global_position if ring != null else Vector2(RING_X, GROUND - 64)
		"quintain":
			target = rotor.to_global(Vector2(0, 38)) if rotor != null else Vector2(POST_X, GROUND - 62)
	r.aim = target + Vector2(0, aim_err[i].y) + Vector2(0, rng.randfn(0.0, 0.6 if r.k.temper != "nervous" else 2.5))
	var dist: float = absf(target.x - r.lance.global_position.x) if r.lance != null else INF
	r.aim_on = dist < 200.0 and (target.x - r.x()) * r.dir > -10.0


func _news(n: String, r) -> void:
	var nm: String = r.k.name
	match n:
		"fall":
			say(["%s'S HORSE FALLS OVER!" % nm, "%s'S HORSE HAS LAIN DOWN FOR A REST." % nm, "TIMBER! %s'S HORSE GOES OVER!" % nm][rng.randi() % 3])
			cheer = 1.0
		"unhorsed":
			say(["%s IS UNHORSED!" % nm, "OFF COMES %s!" % nm, "%s HITS THE DIRT!" % nm][rng.randi() % 3])
			cheer = 2.0


func _lance_hit(body: Node, side: int, r) -> void:
	if state != "go" or not is_instance_valid(body) or r.lance == null:
		return
	var role: String = body.get_meta("role") if body.has_meta("role") else ""
	var whose = body.get_meta("rig") if body.has_meta("rig") else null
	if whose != null and whose != r and role in ["torso", "helm"]:
		whose.knock = 0.35
	match event:
		"joust":
			if whose == null or whose == r or side >= rigs.size():
				return
			var rel: float = (r.lance.linear_velocity - (body as RigidBody2D).linear_velocity).length()
			if role in ["torso", "helm"] and not scored[side] and rel > 25.0:
				scored[side] = true
				var pts := 2 if role == "helm" else 1
				# the shove of it (the stronger, the harder; the helm, harder still)
				var shove: float = rel * (0.5 + r.k.strength) * (1.8 if pts == 1 else 3.0)
				(body as RigidBody2D).apply_central_impulse(Vector2(r.dir, -0.3) * shove)
				scores[side] += pts
				_burst(r.tip(), Color(1, 0.95, 0.6), 10)
				cheer = 1.2
				if rel > 70.0 + r.k.strength * 40.0:  # hit hard: the lance goes
					_snap.call_deferred(r)
					say(("%s SHATTERS A LANCE ON %s! " % [r.k.name, whose.k.name]) + ("2 POINTS - THE HELM!" if pts == 2 else "1 POINT!"))
				else:
					say(("%s CLONKS %s ON THE HELM! 2 POINTS!" % [r.k.name, whose.k.name]) if pts == 2 else ("%s CATCHES %s ON THE SHIELD. 1 POINT." % [r.k.name, whose.k.name]))
			elif role == "lance":
				_burst(r.tip(), Color(1, 0.9, 0.6), 6)
				_say_once("tangle", "THE LANCES TANGLE!")
			elif role == "horse":
				_say_once("horse%d" % side, "%s POKES THE OTHER HORSE. NO POINTS FOR THAT." % r.k.name)
		"quintain":
			if body == rotor and hit_at < 0.0:
				hit_at = t
				run_pts = 1
				_burst(r.tip(), Color(1, 0.95, 0.6), 10)
				cheer = 0.8


func _snap(r) -> void:
	if r == null or not is_instance_valid(r):
		return
	var at: Vector2 = r.tip()
	for b in r.break_lance():
		bits.append(b)
	_burst(at, Color(0.85, 0.75, 0.55), 18)


func _burst(at: Vector2, col: Color, n: int) -> void:
	for i in n:
		sparks.append([at, Vector2(rng.randf_range(-1, 1), rng.randf_range(-1.3, 0.3)) * rng.randf_range(40, 160), rng.randf_range(0.4, 0.9), col])


func _process(dt: float) -> void:
	for s in sparks:
		s[0] += s[1] * dt
		s[1].y += 300.0 * dt
		s[2] -= dt
	sparks = sparks.filter(func(s): return s[2] > 0.0)


# ── The joust ────────────────────────────────────────────────────────────────

func _start_pass() -> void:
	_clear()
	pass_n += 1
	label = "PASS %d" % pass_n
	scored = [false, false]
	t = 0.0
	state = "go"
	_new_rig(ks[0], 1, 30.0, 0)
	_new_rig(ks[1], -1, 450.0, 1)
	_roll_aim(0)
	_roll_aim(1)


func _joust_step(dt: float) -> void:
	var a = rigs[0]
	var b = rigs[1]
	if state == "go":
		var off: bool = not a.seated or not b.seated
		var passed: bool = a.x() - b.x() > 170.0
		var stuck: bool = t > 14.0
		if off or passed or stuck:
			state = "after"
			after = 2.4 if off else 1.2
			if not off and not scored[0] and not scored[1]:
				say(["NEITHER LANDS A THING.", "TWO MISSES. SOMEONE THROWS A CABBAGE.", "WHOOSH. NOTHING."][rng.randi() % 3] if passed
					else "THE HORSES ARE GETTING NOWHERE.")
		return
	after -= dt
	if after > 0.0:
		return
	var a_off: bool = not a.seated
	var b_off: bool = not b.seated
	if a_off != b_off:
		_end(0 if b_off else 1)
		return
	if a_off and b_off:
		say("THEY'VE BOTH COME OFF!")
	var level: bool = scores[0] == scores[1]
	if (pass_n >= 3 and not level) or (a_off and b_off and not level):
		_end(0 if scores[0] > scores[1] else 1)
	elif pass_n >= 5:
		var w := rng.randi() % 2
		say("STILL LEVEL! THE HERALD FLIPS A COIN... %s!" % ks[w].name)
		_end(w)
	else:
		_start_pass()


# ── Running at the ring ──────────────────────────────────────────────────────

func _start_run() -> void:
	_clear()
	t = 0.0
	state = "go"
	speared = false
	run_pts = 0
	hit_at = -1.0
	whacked = false
	label = "ROUND %d" % (round_n + 1)
	if event == "ring":
		label += "  -  RING WORTH %d" % Events.RING_PTS[round_n]
		_build_ring()
	else:
		_build_quintain()
	var r := _new_rig(ks[rider], 1, 60.0, 0)
	r.z_index = 1
	_roll_aim(0)


func _build_ring() -> void:
	ring_r = Events.RING_SIZE[round_n] + 1.5
	var post := Painter.new()
	post.paint = func(ci: CanvasItem):
		ci.draw_rect(Rect2(RING_X + 28, GROUND - 118, 5, 118), Color(0.5, 0.34, 0.2))
		ci.draw_rect(Rect2(RING_X - 4, GROUND - 118, 37, 4), Color(0.5, 0.34, 0.2))
	add_child(post)
	props.append(post)
	var anchor := StaticBody2D.new()
	anchor.position = Vector2(RING_X, GROUND - 114)
	anchor.collision_layer = 0
	add_child(anchor)
	props.append(anchor)
	var prev: PhysicsBody2D = anchor
	var y := GROUND - 114.0
	for i in 3:  # the string: three links
		var link := Part.new()
		link.pts = Art.box_pts(1.2, 12)
		link.fill = Color(0.35, 0.28, 0.2)
		link.edge = Color(0, 0, 0, 0)
		link.mass = 0.05
		link.collision_layer = 0
		link.collision_mask = 0
		link.position = Vector2(RING_X, y + 6)
		add_child(link)
		props.append(link)
		_pin(prev, link, Vector2(RING_X, y))
		prev = link
		y += 12.0
	ring = Part.new()
	ring.mass = 0.12
	ring.collision_layer = PROP
	ring.collision_mask = LANCE_A
	for s in [-1, 1]:  # the hoop, edge-on: what the lance can clip, top and bottom
		var cs := CollisionShape2D.new()
		var c := CircleShape2D.new()
		c.radius = 1.2
		cs.shape = c
		cs.position = Vector2(0, s * ring_r)
		ring.add_child(cs)
	ring.paint = func(ci: CanvasItem):
		ci.draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 18, Color(0.95, 0.8, 0.3), 1.6)
	ring.position = Vector2(RING_X, y + ring_r)
	add_child(ring)
	props.append(ring)
	ring_hold = _pin(prev, ring, Vector2(RING_X, y))


func _pin(a: PhysicsBody2D, b: PhysicsBody2D, at: Vector2) -> PinJoint2D:
	var j := PinJoint2D.new()
	j.position = at
	add_child(j)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	props.append(j)
	return j


func _ring_step(dt: float) -> void:
	var r = rigs[0]
	if state == "go":
		if not speared and ring != null and r.lance != null and r.seated:
			var tip: Vector2 = r.tip()
			var local := ring.to_local(tip)
			if absf(local.x) < 4.0 and absf(local.y) < ring_r - 1.0:  # through the ring
				speared = true
				_spear.call_deferred(r)
				scores[rider] += Events.RING_PTS[round_n]
				_burst(tip, Color(1, 0.95, 0.5), 12)
				cheer = 1.5
				say(["%s SPEARS IT!" % r.k.name, "THROUGH THE RING! %s!" % r.k.name, "PING! %s HAS IT!" % r.k.name][rng.randi() % 3])
		_run_over(r, dt)
	else:
		_after_run(dt)


func _spear(r) -> void:
	if ring == null or r.lance == null:
		return
	if is_instance_valid(ring_hold):
		ring_hold.queue_free()
	ring.collision_mask = 0
	var j := PinJoint2D.new()
	j.position = r.tip()
	add_child(j)
	j.node_a = j.get_path_to(r.lance)
	j.node_b = j.get_path_to(ring)
	props.append(j)


## A run's over when they're past (or off, or it's taking forever).
func _run_over(r, _dt: float) -> void:
	var past: bool = r.x() > (RING_X + 110.0 if event == "ring" else POST_X + 130.0)
	if past or not r.seated or t > 12.0:
		state = "after"
		after = 1.8 if not r.seated else 0.6
		if event == "ring" and not speared and r.seated and past:
			var d: float = absf(ring.global_position.x - RING_X) if ring != null else 0.0
			say(("%s CLIPS IT. IT SWINGS ABOUT." % r.k.name) if d > 2.0 else ["%s MISSES." % r.k.name, "%s SPEARS THE AIR." % r.k.name][rng.randi() % 2])
		if event == "quintain":
			_quintain_tally(r)


func _after_run(dt: float) -> void:
	after -= dt
	if after > 0.0:
		return
	rider += 1
	if rider >= ks.size():
		rider = 0
		round_n += 1
	if round_n >= 3:
		var best: int = scores.max()
		var top := []
		for i in scores.size():
			if scores[i] == best:
				top.append(i)
		var w: int = top[rng.randi() % top.size()]
		if top.size() > 1:
			say("LEVEL AT THE TOP! THE HERALD'S COIN SAYS... %s!" % ks[w].name)
		_end(w)
		return
	_start_run()


# ── The quintain ─────────────────────────────────────────────────────────────

func _build_quintain() -> void:
	var post := Painter.new()
	post.z_index = -1
	post.paint = func(ci: CanvasItem):
		ci.draw_rect(Rect2(POST_X - 3, PIVOT_Y - 4, 6, GROUND - PIVOT_Y + 4), Color(0.5, 0.34, 0.2))
	add_child(post)
	props.append(post)
	var anchor := StaticBody2D.new()
	anchor.position = Vector2(POST_X, PIVOT_Y)
	anchor.collision_layer = 0
	add_child(anchor)
	props.append(anchor)
	rotor = Part.new()
	rotor.mass = 1.2
	rotor.gravity_scale = 0.0
	rotor.angular_damp = 0.25
	rotor.collision_layer = PROP
	rotor.collision_mask = LANCE_A | A_BIT
	var shield := CollisionShape2D.new()
	var sb := RectangleShape2D.new()
	sb.size = Vector2(10, 18)
	shield.shape = sb
	shield.position = Vector2(0, 38)
	rotor.add_child(shield)
	var bag := CollisionShape2D.new()
	var bc := CircleShape2D.new()
	bc.radius = 8.0
	bag.shape = bc
	bag.position = Vector2(-26, -26)
	rotor.add_child(bag)
	rotor.paint = func(ci: CanvasItem):  # the arm, the shield (a target on it), the sandbag
		ci.draw_line(Vector2(0, 0), Vector2(0, 30), Color(0.45, 0.3, 0.18), 3.0)
		ci.draw_line(Vector2(0, 0), Vector2(-26, -26), Color(0.45, 0.3, 0.18), 3.0)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-6, 29), Vector2(6, 29), Vector2(6, 42), Vector2(0, 48), Vector2(-6, 42)]), Color(0.75, 0.2, 0.2))
		ci.draw_circle(Vector2(0, 37), 3.0, Color(0.95, 0.85, 0.4))
		ci.draw_circle(Vector2(-26, -26), 8.0, Color(0.72, 0.62, 0.42))
		ci.draw_arc(Vector2(-26, -26), 8.0, 0.0, TAU, 14, Color(0.4, 0.32, 0.2), 1.0)
		ci.draw_line(Vector2(-29, -33), Vector2(-23, -31), Color(0.4, 0.32, 0.2), 1.0)
		ci.draw_circle(Vector2.ZERO, 2.5, Color(0.3, 0.2, 0.12))
	rotor.position = Vector2(POST_X, PIVOT_Y)
	rotor.contact_monitor = true
	rotor.max_contacts_reported = 4
	rotor.body_entered.connect(_rotor_hit)
	add_child(rotor)
	props.append(rotor)
	_pin(anchor, rotor, Vector2(POST_X, PIVOT_Y))


## The sandbag came round into them.
func _rotor_hit(body: Node) -> void:
	if state != "go" or whacked or not is_instance_valid(body):
		return
	var role: String = body.get_meta("role") if body.has_meta("role") else ""
	if role in ["torso", "helm"] and body.has_meta("rig"):
		body.get_meta("rig").knock = 0.35
	if role in ["torso", "helm"] and absf(wrapf(rotor.rotation, -PI, PI)) > 1.3:
		whacked = true
		_burst((body as Node2D).global_position + Vector2(0, -8), Color(1, 1, 0.6), 12)
		say(["WHACK! THE SANDBAG GETS %s!" % rigs[0].k.name, "%s GETS THE SANDBAG RIGHT IN THE BACK!" % rigs[0].k.name][rng.randi() % 2])
		cheer = 1.8
		# a good thump on top of the knock itself
		(body as RigidBody2D).apply_central_impulse(Vector2(60, -20) * 3.0)


func _quintain_step(dt: float) -> void:
	var r = rigs[0]
	if state == "go":
		if hit_at >= 0.0 and t - hit_at > 0.2 and run_pts == 1 and not whacked and absf(rotor.angular_velocity) > 4.0:
			run_pts = 2
			_say_once("mighty", "A MIGHTY BLOW FROM %s! IT'S SPINNING!" % r.k.name)
		_run_over(r, dt)
	else:
		_after_run(dt)


func _quintain_tally(r) -> void:
	if whacked:
		return
	if hit_at < 0.0:
		say(["%s MISSES THE SHIELD ENTIRELY." % r.k.name, "WAS %s EVEN AIMING?" % r.k.name][rng.randi() % 2])
		return
	if not r.seated:
		return
	scores[rider] += run_pts
	if run_pts == 1:
		say("%s HITS THE SHIELD. 1 POINT." % r.k.name)
	else:
		say("...AND GETS AWAY WITH IT! 2 POINTS!")


func _end(w: int) -> void:
	winner = w
	finished = true
	say("%s WINS!" % ks[w].name)
	cheer = 3.0


# ── Drawing: the backdrop, the tilt, sparks ──────────────────────────────────

func _draw_back(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(-200, -50, 880, 160), Color(0.55, 0.72, 0.9))
	ci.draw_rect(Rect2(-200, 96, 880, 56), Color(0.45, 0.32, 0.2))
	var now := Time.get_ticks_msec()
	for row in 3:
		for i in 42:
			var x := -4.0 + i * 12.0 + row * 4.0
			var jump := sin(now / 70.0 + i * 1.7 + row) * 2.5 if cheer > 0.0 else sin(now / 400.0 + i) * 0.5
			var y := 108.0 + row * 13.0 + jump
			ci.draw_rect(Rect2(x - 3, y, 6, 6), Color.from_hsv(fposmod(i * 0.37 + row * 0.2, 1.0), 0.4, 0.7))
			ci.draw_circle(Vector2(x, y - 2), 2.6, Color(0.95, 0.8, 0.65))
	for i in 12:
		var bx := 20.0 + i * 40.0
		ci.draw_colored_polygon(PackedVector2Array([Vector2(bx, 92), Vector2(bx + 14, 92), Vector2(bx + 7, 104)]), Color.from_hsv(fposmod(i * 0.21, 1.0), 0.6, 0.8))
	ci.draw_rect(Rect2(-200, 92, 880, 3), Color(0.35, 0.22, 0.12))
	ci.draw_rect(Rect2(-200, 148, 880, 200), Color(0.78, 0.7, 0.5))
	ci.draw_rect(Rect2(-200, 148, 880, 4), Color(0.55, 0.4, 0.25))


func _draw_tilt(ci: CanvasItem) -> void:  # the barrier down the middle (the far knight behind it)
	for x in range(-10, 491, 6):
		ci.draw_rect(Rect2(x, GROUND - 26, 3, 20), Color(0.55, 0.38, 0.22, 0.9))
	ci.draw_rect(Rect2(-10, GROUND - 24, 500, 4), Color(0.85, 0.82, 0.7, 0.9))
	ci.draw_rect(Rect2(-10, GROUND - 16, 500, 4), Color(0.75, 0.25, 0.22, 0.9))


func _draw_sparks(ci: CanvasItem) -> void:
	for s in sparks:
		ci.draw_rect(Rect2(s[0] - Vector2(1, 1), Vector2(2, 1.5)), Color(s[3], clampf(s[2] * 2.0, 0.0, 1.0)))
