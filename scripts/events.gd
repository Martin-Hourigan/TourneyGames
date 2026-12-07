extends RefCounted
## The contests, worked out (the drawing of them is separate - this also plays
## out the contests nobody watches). Each gives back its runs in order - what
## happened on each, what the commentator says - the scores, the winner.
##
## THE JOUST: two ride at each other down the tilt, three passes. A miss, a
## glance (nothing), a broken lance (1), a blow to the helm (2); a hard
## enough blow and the other's UNHORSED - that's the joust. Level after
## three: more passes. Mishaps: a horse refuses, someone falls off on their
## own, a lance hits the barrier.
## RUNNING AT THE RING: each rides at a ring hanging from a post, to spear it
## on the lance tip - three rounds, the ring smaller each time (1, 2, 3
## points). Clip it and it swings; miss it altogether.
## THE QUINTAIN: each rides at a shield on a pivoting arm with a sandbag on
## the other end - hit the shield (1; the middle, 2; a mighty blow, +1) and
## the arm swings round: ride on fast enough, or hit it too hard, and the
## sandbag WHACKS you in the back of the head (nothing for that run, and
## maybe off you go).

const RING_PTS := [1, 2, 3]
const RING_SIZE := [7.0, 5.0, 3.2]  # the ring's radius each round (px)


static func play(ev: String, ks: Array, rng: RandomNumberGenerator) -> Dictionary:
	match ev:
		"joust":
			return joust(ks, rng)
		"ring":
			return ring(ks, rng)
		_:
			return quintain(ks, rng)


static func _speed(k: Dictionary) -> float:
	return k.speed * (1.15 if k.temper == "reckless" else (0.88 if k.temper == "cautious" else 1.0))


static func _pick(rng: RandomNumberGenerator, options: Array) -> String:
	return options[rng.randi() % options.size()]


# ── The joust ────────────────────────────────────────────────────────────────

static func joust(ks: Array, rng: RandomNumberGenerator) -> Dictionary:
	var runs := []
	var pts := [0, 0]
	var winner := -1
	var pass_n := 0
	while winner < 0 and pass_n < 6:
		pass_n += 1
		var run := {"pass": pass_n, "hits": [{}, {}], "mishap": "", "who": -1, "off": [false, false], "line": ""}
		# mishaps first
		for s in 2:
			var k: Dictionary = ks[s]
			var fall := 0.06 if k.temper == "nervous" else 0.008
			if rng.randf() < fall:
				run.mishap = "fall"
				run.who = s
				run.off[s] = true
				winner = 1 - s
				run.line = _pick(rng, ["%s FALLS OFF ALL BY THEMSELVES!", "%s SLIDES GENTLY OFF THE HORSE. OH DEAR.", "NOBODY TOUCHED %s! OFF THEY COME!"]) % k.name
				break
			if rng.randf() < 0.04:
				run.mishap = "refuse"
				run.who = s
				run.line = _pick(rng, ["%s'S HORSE REFUSES TO GO!", "%s'S HORSE HAS STOPPED FOR A SNACK.", "THE HORSE SAYS NO, %s."]) % k.name
				break
		if run.mishap == "":
			for s in 2:
				run.hits[s] = _strike(ks[s], ks[1 - s], rng)
				pts[s] += run.hits[s].pts
				if run.hits[s].unhorse:
					run.off[1 - s] = true
			if run.off[0] and run.off[1]:
				run.line = "THEY'VE BOTH COME OFF! WHAT A MESS!"
				winner = 0 if pts[0] > pts[1] else (1 if pts[1] > pts[0] else rng.randi() % 2)
			elif run.off[0] or run.off[1]:
				var w: int = 1 if run.off[0] else 0
				winner = w
				run.line = _pick(rng, ["%s UNHORSES %s!", "%s KNOCKS %s CLEAN OUT OF THE SADDLE!", "DOWN GOES %s! %s TAKES IT!"])
				run.line = run.line % ([ks[1 - w].name, ks[w].name] if run.line.begins_with("DOWN") else [ks[w].name, ks[1 - w].name])
			else:
				run.line = _pass_line(ks, run.hits, rng)
		run.pts = pts.duplicate()
		runs.append(run)
		if winner < 0 and pass_n >= 3 and pts[0] != pts[1]:
			winner = 0 if pts[0] > pts[1] else 1
	if winner < 0:  # level after all that
		winner = rng.randi() % 2
		runs.append({"pass": pass_n + 1, "mishap": "coin", "who": winner, "hits": [{}, {}], "off": [false, false], "pts": pts.duplicate(),
			"line": "STILL LEVEL! THE HERALD FLIPS A COIN... %s!" % ks[winner].name})
	return {"event": "joust", "runs": runs, "scores": pts, "winner": winner}


## One knight's strike on the other: where the lance lands, and whether the
## other stays on.
static func _strike(x: Dictionary, y: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var spd := _speed(x)
	var aim: float = x.skill.joust * 0.65 + x.nerve * 0.25 + x.mood - maxf(0.0, spd - 0.8) * 0.3 + rng.randfn(0.0, 0.17)
	var waved := false
	if x.temper == "showoff" and rng.randf() < 0.15:
		aim -= 0.3
		waved = true
	var out := {"result": "miss", "pts": 0, "unhorse": false, "waved": waved}
	if aim >= 0.85:
		out.result = "helm"
		out.pts = 2
	elif aim >= 0.58:
		out.result = "break"
		out.pts = 1
	elif aim >= 0.38:
		out.result = "glance"
	elif rng.randf() < 0.15:
		out.result = "tilt"  # into the barrier
	if out.pts > 0:
		var impact: float = x.strength * 0.55 + spd * 0.45 + (0.15 if out.result == "helm" else 0.0) + (0.08 if x.temper == "reckless" else 0.0)
		var seat: float = y.strength * 0.5 + y.nerve * 0.25 + y.skill.joust * 0.25 + rng.randfn(0.0, 0.12)
		out.unhorse = impact - seat > 0.28
	return out


static func _pass_line(ks: Array, hits: Array, rng: RandomNumberGenerator) -> String:
	var best := 0 if hits[0].pts >= hits[1].pts else 1
	var h: Dictionary = hits[best]
	var who: String = ks[best].name
	if hits[0].result == "miss" and hits[1].result == "miss":
		return _pick(rng, ["TWO MISSES! THE CROWD BOOS.", "THEY BOTH MISS. SOMEONE THROWS A CABBAGE.", "WHOOSH. NOTHING."])
	if hits[0].get("waved", false) or hits[1].get("waved", false):
		var s := 0 if hits[0].get("waved", false) else 1
		return "%s WAS WAVING TO THE CROWD!" % ks[s].name
	match h.result:
		"helm":
			return _pick(rng, ["%s RINGS THE HELM LIKE A BELL! 2 POINTS!", "A BLOW TO THE HEAD FROM %s! 2 POINTS!"]) % who
		"break":
			return _pick(rng, ["%s SHATTERS A LANCE! 1 POINT!", "SPLINTERS EVERYWHERE! A POINT TO %s!", "CRACK! %s BREAKS A LANCE!"]) % who
		"glance":
			return "%s GLANCES OFF THE SHIELD. NO POINT." % who
		"tilt":
			return "%s HITS THE BARRIER. THE BARRIER WINS." % who
	return "A MISS."


# ── Running at the ring ──────────────────────────────────────────────────────

static func ring(ks: Array, rng: RandomNumberGenerator) -> Dictionary:
	var runs := []
	var pts := []
	pts.resize(ks.size())
	pts.fill(0)
	for rd in 3:
		for i in ks.size():
			runs.append(_ring_run(ks, i, rd, rd, pts, rng))
	var winner := _rideoffs(ks, pts, runs, rng, func(i, n): return _ring_run(ks, i, 2, 3 + n, pts, rng))
	return {"event": "ring", "runs": runs, "scores": pts, "winner": winner}


static func _ring_run(ks: Array, i: int, size_i: int, rd: int, pts: Array, rng: RandomNumberGenerator) -> Dictionary:
	var k: Dictionary = ks[i]
	var hit: float = k.skill.ring * 0.6 + k.nerve * 0.2 + k.speed * 0.1 + k.mood + 0.12 - size_i * 0.12 + rng.randfn(0.0, 0.14)
	if k.temper == "reckless":
		hit -= 0.06
	var run := {"rider": i, "round": rd, "size": size_i, "result": "miss", "pts": 0, "line": ""}
	if k.temper == "showoff" and rng.randf() < 0.12:
		run.line = "%s WAVES TO THE CROWD... AND MISSES." % k.name
	elif k.temper == "nervous" and rng.randf() < 0.05:
		run.result = "drop"
		run.line = "%s DROPS THE LANCE!" % k.name
	elif hit > 0.62:
		run.result = "speared"
		run.pts = RING_PTS[size_i] if rd < 3 else 1
		run.line = _pick(rng, ["%s SPEARS IT!", "THROUGH THE RING! %s!", "PING! %s HAS IT!"]) % k.name
	elif hit > 0.45:
		run.result = "clipped"
		run.line = _pick(rng, ["%s CLIPS IT. IT SPINS AWAY.", "SO CLOSE, %s!", "%s KNOCKS THE RING INTO THE CROWD."]) % k.name
	else:
		run.line = _pick(rng, ["%s MISSES BY A MILE.", "%s SPEARS THE AIR.", "NOWHERE NEAR, %s."]) % k.name
	pts[i] += run.pts
	run.pts_now = pts.duplicate()
	return run


## Level at the top: they ride again (just them), up to three times; then
## the herald's coin.
static func _rideoffs(ks: Array, pts: Array, runs: Array, rng: RandomNumberGenerator, again: Callable) -> int:
	for n in 3:
		var top: int = pts.max()
		var tied := []
		for i in pts.size():
			if pts[i] == top:
				tied.append(i)
		if tied.size() == 1:
			return tied[0]
		for i in tied:
			var r: Dictionary = again.call(i, n)
			r.rideoff = true
			runs.append(r)
	var best: int = pts.max()
	var still := []
	for i in pts.size():
		if pts[i] == best:
			still.append(i)
	var w: int = still[rng.randi() % still.size()]
	if still.size() > 1:
		runs.append({"rider": w, "round": 9, "result": "coin", "pts": 0, "pts_now": pts.duplicate(), "size": 2,
			"line": "STILL LEVEL! THE HERALD'S COIN SAYS... %s!" % ks[w].name})
	return w


# ── The quintain ─────────────────────────────────────────────────────────────

static func quintain(ks: Array, rng: RandomNumberGenerator) -> Dictionary:
	var runs := []
	var pts := []
	pts.resize(ks.size())
	pts.fill(0)
	for rd in 3:
		for i in ks.size():
			runs.append(_quintain_run(ks, i, rd, pts, rng))
	var winner := _rideoffs(ks, pts, runs, rng, func(i, n): return _quintain_run(ks, i, 3 + n, pts, rng))
	return {"event": "quintain", "runs": runs, "scores": pts, "winner": winner}


static func _quintain_run(ks: Array, i: int, rd: int, pts: Array, rng: RandomNumberGenerator) -> Dictionary:
	var k: Dictionary = ks[i]
	var spd := _speed(k)
	var aim: float = k.skill.quintain * 0.6 + k.nerve * 0.25 + k.mood + rng.randfn(0.0, 0.15)
	var power: float = k.strength * 0.6 + spd * 0.4 + rng.randfn(0.0, 0.08)
	if k.temper == "reckless":
		power += 0.15
	elif k.temper == "cautious":
		power -= 0.15
	var run := {"rider": i, "round": rd, "result": "miss", "pts": 0, "power": clampf(power, 0.2, 1.2), "whacked": false, "falls": false, "line": ""}
	if aim < 0.35:
		run.line = _pick(rng, ["%s MISSES THE SHIELD ENTIRELY.", "%s RIDES RIGHT PAST IT.", "WAS %s EVEN AIMING?"]) % k.name
	else:
		run.result = "centre" if aim > 0.7 else "hit"
		run.pts = 2 if aim > 0.7 else 1
		if power > 0.75:
			run.pts += 1
		var escape: float = spd * 0.55 + k.skill.quintain * 0.35 + rng.randfn(0.0, 0.1)
		if power * 0.95 > escape + 0.12:  # hit too hard for how fast they ride on: the sandbag comes round
			run.whacked = true
			run.pts = 0
			run.falls = rng.randf() < 0.5
			run.line = (_pick(rng, ["WHACK! THE SANDBAG FLATTENS %s!", "%s GETS THE SANDBAG RIGHT IN THE BACK OF THE HEAD!"]) % k.name) + (" OFF THEY GO!" if run.falls else "")
		elif run.pts >= 3:
			run.line = "A MIGHTY BLOW FROM %s! THE ARM'S STILL SPINNING!" % k.name
		elif run.result == "centre":
			run.line = "%s HITS IT DEAD CENTRE!" % k.name
		else:
			run.line = "%s CATCHES THE EDGE OF THE SHIELD." % k.name
	pts[i] += run.pts
	run.pts_now = pts.duplicate()
	return run
