extends SceneTree

## Full-match duel survey: plays real headless matches and reports the longest
## active two-player exchange, opposing transfers, beaten-carrier recovery
## breaches, pass volume, goals, fouls and tackles per side.
##
##   godot --headless --path . --script res://tools/sim/duel_survey.gd
##   godot --headless --path . --script res://tools/sim/duel_survey.gd -- 101,202,303,404,505,606 ENG-MUN1 ENG-MCI1
##
## The default sample is the issue #2078 seed list. Exits non-zero when an
## unfinished match, a duel past 3.5 s, a recovery breach, a contact-oracle
## breach, or a sample mean tackle count outside 12..25 per side appears.

const DEFAULT_SEEDS := "101,202,303,404,505,606"
const DEFAULT_HOME := "ENG-MUN1"
const DEFAULT_AWAY := "ENG-MCI1"
const MAX_TICKS := 60 * 60 * 140


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_text := str(args[0]) if args.size() > 0 else DEFAULT_SEEDS
	var home := str(args[1]) if args.size() > 1 else DEFAULT_HOME
	var away := str(args[2]) if args.size() > 2 else DEFAULT_AWAY
	var seeds: Array = []
	for part in seed_text.split(","):
		var token := part.strip_edges()
		if token != "":
			seeds.append(int(token))
	if seeds.is_empty():
		print("No seeds supplied")
		quit(1)
		return
	MatchContactConstraints.enabled = true
	MatchContactConstraints.assert_on_breach = false
	MatchContactConstraints.clear()
	var started_ms := Time.get_ticks_msec()
	print("\nDuel survey - %d matches, %s v %s" % [seeds.size(), home, away])
	var failed := 0
	var rows: Array = []
	for seed_in in seeds:
		var row: Dictionary = _run_match(int(seed_in), home, away)
		rows.append(row)
		var bad: bool = _row_failed(row)
		if bad:
			failed += 1
		print("  seed %-4d  %.1fs  combined %4d  goals %d-%d  fouls %2d-%2d  tackles %2d-%2d  max-duel %.2fs  max-xfer %d  recovery %d  %s"
			% [int(row["seed"]), float(row["seconds"]), int(row["combined"]),
				int(row["score"][0]), int(row["score"][1]),
				int(row["fouls"][0]), int(row["fouls"][1]),
				int(row["tackles"][0]), int(row["tackles"][1]),
				float(row["max_duel"]), int(row["max_transfers"]),
				int(row["recovery_breaches"]),
				"FAIL" if bad else "PASS"])
		if not (row["breaches"] as Array).is_empty():
			print("    breaches: %s" % JSON.stringify(row["breaches"]))
	var worst_duel := 0.0
	var total_passes := 0
	var total_goals := 0
	var min_tackle := 99
	var max_tackle := 0
	var tackle_sum := 0
	var tackle_sides := 0
	for raw in rows:
		var row: Dictionary = raw
		worst_duel = maxf(worst_duel, float(row["max_duel"]))
		total_passes += int(row["combined"])
		total_goals += int(row["score"][0]) + int(row["score"][1])
		for t in range(2):
			var tackled: int = int(row["tackles"][t])
			min_tackle = mini(min_tackle, tackled)
			max_tackle = maxi(max_tackle, tackled)
			tackle_sum += tackled
			tackle_sides += 1
	var n: int = maxi(rows.size(), 1)
	var mean_tackle: float = float(tackle_sum) / float(maxi(tackle_sides, 1))
	var tackle_ok: bool = mean_tackle >= 12.0 and mean_tackle <= 25.0
	print("\nSample - %d matches in %.1fs" % [rows.size(), float(Time.get_ticks_msec() - started_ms) / 1000.0])
	print("  worst active duel %.2fs (cap 3.50s), tackles per side mean %.1f range %d..%d (target 12..25)"
		% [worst_duel, mean_tackle, min_tackle, max_tackle])
	print("  mean combined passes %.0f (target 1000..1400), mean goals %.2f"
		% [float(total_passes) / float(n), float(total_goals) / float(n)])
	print("  contact-oracle breaches %d" % MatchContactConstraints.breaches().size())
	MatchContactConstraints.enabled = false
	if failed > 0 or not tackle_ok:
		if failed > 0:
			print("\n%d of %d match(es) failed" % [failed, rows.size()])
		if not tackle_ok:
			print("\nmean tackles per side %.1f left the 12..25 band" % mean_tackle)
		quit(1)
		return
	print("\nAll duel-survey gates pass")
	quit(0)


func _run_match(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := MatchEngine.new(seed_in, home, away)
	eng.verbose = false
	eng.record_trails = false
	var guard := 0
	var max_duel := 0.0
	var max_transfers := 0
	while eng.phase != "full_time" and guard < MAX_TICKS:
		if eng.phase == "half_time":
			eng.begin_second_half()
		var before: Dictionary = eng.duel_state.duplicate(true)
		eng.tick()
		guard += 1
		var active: Dictionary = eng.duel_state
		if int(active.get("b", -1)) >= 0:
			max_duel = maxf(max_duel, eng.clock - float(active.get("started", eng.clock)))
			max_transfers = maxi(max_transfers, int(active.get("transfers", 0)))
		elif int(before.get("b", -1)) >= 0:
			max_duel = maxf(max_duel, eng.clock - float(before.get("started", eng.clock)))
			max_transfers = maxi(max_transfers, int(before.get("transfers", 0)))
	return {
		"seed": seed_in,
		"finished": eng.phase == "full_time",
		"seconds": float(eng.clock),
		"combined": int(eng.stats[0]["passes"]) + int(eng.stats[1]["passes"]),
		"score": [int(eng.score[0]), int(eng.score[1])],
		"fouls": [int(eng.stats[0]["fouls"]), int(eng.stats[1]["fouls"])],
		"tackles": [int(eng.stats[0]["tackles"]), int(eng.stats[1]["tackles"])],
		"max_duel": max_duel,
		"max_transfers": max_transfers,
		"recovery_breaches": int(eng.recovery_breaches),
		"breaches": MatchContactConstraints.breaches().duplicate(true),
	}


func _row_failed(row: Dictionary) -> bool:
	if not bool(row.get("finished", false)):
		return true
	if float(row["max_duel"]) > MatchContact.DUEL_CEILING + 0.001:
		return true
	if int(row["recovery_breaches"]) > 0:
		return true
	if not (row["breaches"] as Array).is_empty():
		return true
	return false
