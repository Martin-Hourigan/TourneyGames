extends SceneTree
## What the test suites share: a hard cutoff (a broken script fails fast,
## never hangs), checks, and SECTIONS - run just some of a suite:
##   godot --headless --path . --script res://tests/spincity.gd -- store,search
## (no names: all of it). tools/test.py picks them from what's changed.

var fails := 0
var checks := 0  # (a section that never gets to a check has broken)
var only: Array = []  # the sections asked for (none: all)


func start(limit: float) -> void:
	create_timer(limit, true, false, true).timeout.connect(func():  # (real seconds, however fast the game runs)
		print("TIMED OUT")
		quit(1))
	for a in OS.get_cmdline_user_args():
		only.append_array(Array(a.split(",", false)))


func wants(section: String) -> bool:
	return only.is_empty() or section in only


func check(ok: bool, what: String, info := "") -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what + ("  " + info if info != "" else ""))
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Runs the asked-for sections (each a method named after it), then quits.
func run_sections(suite: String, names: Array) -> void:
	for s in only:
		if not s in names:
			check(false, "no section called " + s, "(%s has: %s)" % [suite, ", ".join(names)])
	for s in names:
		if wants(s):
			print("-- " + s)
			var before := checks
			await call("_" + s)
			if checks == before:
				check(false, s + ": never got to a check (a script error?)")
	print(suite.to_upper() + " " + ("OK" if fails == 0 else "FAILED (%d failed)" % fails))
	quit(0 if fails == 0 else 1)
