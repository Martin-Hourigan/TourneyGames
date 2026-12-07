extends "res://tests/suite.gd"
## TOURNEY GAMES checks, in sections (each starts a new game, so any one runs
## on its own): godot --headless --path . --script res://tests/tourney.gd -- joust,ground

const Knights = preload("res://scripts/knights.gd")
const Events = preload("res://scripts/events.gd")
const SECTIONS := ["knights", "joust", "ring", "quintain", "arena", "ground", "bets", "day"]

var g


func _initialize() -> void:
	start(200.0)
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	_go.call_deferred()


func _go() -> void:
	await process_frame
	await run_sections("tourney", SECTIONS)


func fresh() -> void:
	g.test_mode = false
	g.new_game()
	g.mode = "ground"


## Play an event many times: every run's outcome, the winners.
func many(ev: String, n: int, riders: int) -> Dictionary:
	var seen := {}
	var ok := true
	for k in n:
		var ids: Array = Knights.pick(riders, g.rng)
		var r: Dictionary = Events.play(ev, ids.map(func(i): return g.roster[i]), g.rng)
		ok = ok and r.winner >= 0 and r.winner < riders and not r.runs.is_empty()
		for run in r.runs:
			var key: String = run.get("mishap", "") if ev == "joust" else run.result
			if ev == "joust" and key == "":
				for h in run.hits:
					seen[h.get("result", "")] = true
				if run.off[0] or run.off[1]:
					seen["unhorsed"] = true
			elif ev == "quintain" and run.get("whacked", false):
				seen["whacked"] = true
			seen[key] = true
	return {"ok": ok, "seen": seen}


## Watch a contest through (sped up): how long it took (game seconds).
func watch_out(limit := 400.0) -> float:
	Engine.time_scale = 10.0
	Engine.physics_ticks_per_second = 1200
	Engine.max_physics_steps_per_frame = 200
	var t := 0.0
	while g.mode == "watch" and t < limit:
		await physics_frame
		t += 1.0 / 120.0
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120
	return t


func _knights() -> void:
	fresh()
	check(g.roster.size() == 20 and g.coins == 100 and g.card.size() == 5, "a new game: 20 knights, 100p, five contests today")
	check(g.roster.all(func(k): return k.name.begins_with("SIR ") or k.name.begins_with("DAME ")), "  sirs and dames", g.roster[0].name)
	check(g.roster.all(func(k): return Knights.EVENTS.any(func(ev): return k.rec[ev].n > 0)), "  everyone has a record already (a past)")
	var evs: Array = g.card.map(func(c): return c.event)
	check(evs.has("joust") and evs.has("ring") and evs.has("quintain"), "  the jousts, the ring, the quintain on the card", str(evs))
	var od: Array = Knights.odds(g.roster, g.card[1].knights, g.card[1].event)
	check(od.size() == g.card[1].knights.size() and od.all(func(x): return x >= 1.1), "  odds for each", str(od))


func _joust() -> void:
	fresh()
	var m := many("joust", 200, 2)
	check(m.ok, "THE JOUST: always a winner")
	for k in ["miss", "glance", "break", "helm", "unhorsed", "fall"]:
		check(m.seen.has(k), "  happens: " + k, str(m.seen.keys()) if not m.seen.has(k) else "")


func _ring() -> void:
	fresh()
	var m := many("ring", 100, 5)
	check(m.ok, "RUNNING AT THE RING: always a winner")
	for k in ["speared", "clipped", "miss"]:
		check(m.seen.has(k), "  happens: " + k)


func _quintain() -> void:
	fresh()
	var m := many("quintain", 100, 5)
	check(m.ok, "THE QUINTAIN: always a winner")
	for k in ["hit", "centre", "miss", "whacked"]:
		check(m.seen.has(k), "  happens: " + k)


## The puppets: each contest played out with real bodies, to a winner; the
## joust's knights come off their horses sometimes (over a few).
func _arena() -> void:
	fresh()
	var Arena = load("res://scripts/arena.gd")
	Engine.time_scale = 10.0
	Engine.physics_ticks_per_second = 1200
	Engine.max_physics_steps_per_frame = 200
	var offs := 0
	for ev in ["joust", "joust", "joust", "ring", "quintain"]:
		var a = Arena.new()
		root.add_child(a)
		var n := 2 if ev == "joust" else 3
		a.setup(ev, g.roster.slice(offs, offs + n), offs + 3)
		offs += 2
		var t := 0.0
		var said := []
		while not a.finished and t < 150.0:
			await physics_frame
			t += 1.0 / 120.0
			said.append_array(a.said)
			a.said.clear()
		check(a.finished and a.winner >= 0 and a.winner < n, "%s with the puppets: plays out to a winner (%.0f s)" % [ev.to_upper(), t], str(said.slice(maxi(0, said.size() - 3))))
		a.queue_free()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120


## Walk to where the next contest is: its bookmaker. Elsewhere: nothing on.
func _ground() -> void:
	fresh()
	var n: int = g.next_contest()
	var venue: String = g.VENUE_OF[g.card[n].event]
	var other: String = "ring" if venue != "ring" else "quintain"
	g.tap(g.PLACES[other].rect.get_center())
	var t := 0.0
	while g.mode == "ground" and t < 10.0:
		g._process(1.0 / 30.0)
		t += 1.0 / 30.0
	check(g.mode == "venue" and g.cur == -1, "walk to a venue with nothing on: nothing to bet on", "%s %d" % [g.mode, g.cur])
	g.mode = "ground"
	g.tap(g.PLACES[venue].rect.get_center())
	t = 0.0
	while g.mode == "ground" and t < 10.0:
		g._process(1.0 / 30.0)
		t += 1.0 / 30.0
	check(g.mode == "venue" and g.cur == n, "  where the next contest is: its bookmaker (%.1f s walk)" % t)
	g.test_mode = true
	check(g.contest_at(other) >= 0 or not g.card.any(func(c): return g.VENUE_OF[c.event] == other), "  testing mode: every venue's contest open")
	g.test_mode = false


## A bet on each kind of contest, watched to the end and paid right.
func _bets() -> void:
	fresh()
	for ev in Knights.EVENTS:
		for i in g.card.size():
			if g.card[i].event == ev and not g.card[i].done:
				g.cur = i
				break
		g.odds = Knights.odds(g.roster, g.card[g.cur].knights, ev)
		g.pick = 0
		g.stake = 10
		var before: int = g.coins
		g.place_bet()
		check(g.mode == "watch" and g.coins == before - 10, ev.to_upper() + ": bet 10p, it starts")
		var t: float = await watch_out()
		check(g.mode == "result" and g.card[g.cur].done, "  it plays out (%.0f s)" % t)
		var won: bool = g.win == 0
		check(g.coins == before - 10 + (g.payout if won else 0) and (g.payout > 0) == won, "  paid right (%s)" % ("won" if won else "lost"))
		check(g.lines.size() >= 2, "  the commentator talked", str(g.lines.map(func(l): return l[0])))
		g.mode = "ground"


func _day() -> void:
	fresh()
	var before: int = g.coins
	g.sleep()
	check(g.day == 2 and g.coins == before + 10 and g.card.all(func(c): return not c.done), "TENT: a new day, 10p wages, a new card")
