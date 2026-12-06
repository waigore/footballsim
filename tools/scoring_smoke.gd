extends SceneTree


const SEEDS := 3
const GOAL_TARGET := 0.10
const GOAL_Z := 1.96


func _init() -> void:
	var out := ""
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--out":
			out = args[i + 1]
	var result := run()
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(result))
		f.close()
	print("SCORING_SMOKE " + JSON.stringify(result))
	quit()


func run() -> Dictionary:
	var rows: Array = []
	var slowest_ms := 0
	for anchor in CensusLib.ANCHORS.keys():
		var sides: Dictionary = CensusLib.ANCHORS[anchor]
		for i in SEEDS:
			var row := CensusLib.run_match(str(sides["home"]), str(sides["away"]),
				CensusLib.seed_for(i))
			row["anchor"] = str(anchor)
			rows.append(row)
			slowest_ms = maxi(slowest_ms, int(row["ms"]))
	return summarise(rows, slowest_ms)


func summarise(rows: Array, slowest_ms: int) -> Dictionary:
	var agg := {
		"smoke_matches": rows.size(), "smoke_slowest_ms": slowest_ms,
		"poisson_goals_ok": true, "goals_xg_ok": true,
		"goals_per_game": 0.0, "xg_per_game": 0.0, "shots_per_game": 0.0,
	}
	var by_anchor: Dictionary = CensusLib.pool_by_anchor(rows)
	var pooled := pooled_check(rows)
	agg["poisson_goals_ok"] = bool(pooled["ok"])
	agg["poisson_goals_gap"] = float(pooled["gap"])
	agg["poisson_goals_tol"] = float(pooled["tol"])
	agg["poisson_lambda_side"] = float(pooled["lambda"])
	agg["poisson_goals_side"] = float(pooled["goals"])
	for anchor in by_anchor.keys():
		var check := anchor_check(by_anchor[anchor])
		agg["poisson_goals_ok"] = bool(agg["poisson_goals_ok"]) and bool(check["ok"])
		for key in check.keys():
			agg["%s_%s" % [anchor, key]] = check[key]
	var bridge: Dictionary = CensusLib.xg_pooled(by_anchor)
	agg["goals_xg_ok"] = float(bridge["gap"]) <= float(bridge["tol"])
	agg["goals_xg_gap"] = float(bridge["gap"])
	agg["goals_xg_tol"] = float(bridge["tol"])
	var goals := 0.0
	var xg := 0.0
	var shots := 0.0
	for r in rows:
		goals += float(r["home_goals"]) + float(r["away_goals"])
		xg += float(r["xg_home"]) + float(r["xg_away"])
		shots += float(r["shots_home"]) + float(r["shots_away"])
	agg["goals_per_game"] = goals / float(rows.size())
	agg["xg_per_game"] = xg / float(rows.size())
	agg["shots_per_game"] = shots / float(rows.size())
	return agg


func pooled_check(rows: Array) -> Dictionary:
	var lam := 0.0
	var goals: Array = []
	for r in rows:
		lam += float(r["lambda_home"]) + float(r["lambda_away"])
		goals.append(int(r["home_goals"]))
		goals.append(int(r["away_goals"]))
	var n := goals.size()
	var lambda_side := lam / float(n)
	var goals_side: float = CensusLib.mean(goals)
	var gap: float = CensusLib.rel_gap(goals_side, lambda_side)
	return {
		"lambda": lambda_side, "goals": goals_side,
		"gap": gap, "tol": goal_tol(lambda_side, n),
		"ok": gap <= goal_tol(lambda_side, n),
	}


func anchor_check(rows: Array) -> Dictionary:
	var n := rows.size()
	var lam_h := 0.0
	var lam_a := 0.0
	var goals_h: Array = []
	var goals_a: Array = []
	for r in rows:
		lam_h += float(r["lambda_home"])
		lam_a += float(r["lambda_away"])
		goals_h.append(int(r["home_goals"]))
		goals_a.append(int(r["away_goals"]))
	lam_h = lam_h / float(n)
	lam_a = lam_a / float(n)
	var mean_h: float = CensusLib.mean(goals_h)
	var mean_a: float = CensusLib.mean(goals_a)
	var gap_h: float = CensusLib.rel_gap(mean_h, lam_h)
	var gap_a: float = CensusLib.rel_gap(mean_a, lam_a)
	var tol_h: float = goal_tol(lam_h, n)
	var tol_a: float = goal_tol(lam_a, n)
	return {
		"goals_home": mean_h, "goals_away": mean_a,
		"lambda_home": lam_h, "lambda_away": lam_a,
		"gap_home": gap_h, "gap_away": gap_a,
		"tol_home": tol_h, "tol_away": tol_a,
		"ok": gap_h <= tol_h and gap_a <= tol_a,
	}


func goal_tol(lam: float, n: int) -> float:
	if lam <= 0.0:
		return 1.0
	return GOAL_TARGET + GOAL_Z * sqrt(lam / float(n)) / lam
