class_name CommentaryConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["rng", "truth", "priority", "boundary"]
const DOMAIN := "match-narrative"
const SETTLED_WORDS := ["UNBEATEN IN", "WINLESS IN", " THROUGH", "TROPHY"]


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "scope": scope, "breaches": ["C-NARR-00: unknown scope"]}
	var breaches: Array = []
	match scope:
		"rng":
			breaches = _rng_breaches(ctx)
		"truth":
			breaches = _truth_breaches(ctx)
		"priority":
			breaches = _priority_breaches(ctx)
		"boundary":
			breaches = _boundary_breaches(ctx)
	return {"ok": breaches.is_empty(), "scope": scope, "breaches": breaches}


static func structural(engine: MatchEngine) -> String:
	var events: Array = []
	for raw in engine.events:
		var e: Dictionary = (raw as Dictionary).duplicate(true)
		e.erase("text")
		events.append(e)
	var report: Array = []
	for raw in engine.report_log:
		var r: Dictionary = (raw as Dictionary).duplicate(true)
		r.erase("text")
		report.append(r)
	return var_to_str({
		"events": events, "report": report,
		"goals": engine.goal_sheet.duplicate(true),
		"stats": engine.stats.duplicate(true),
		"score": engine.score.duplicate(),
		"shootout": engine.shootout_score.duplicate(),
		"phase": str(engine.phase), "clock": float(engine.clock),
		"rng_state": int(engine.rng.state),
	})


static func _rng_breaches(ctx: Dictionary) -> Array:
	var out: Array = []
	if ctx.is_empty():
		return out
	var seed_value := int(ctx.get("seed", 7))
	var home := str(ctx.get("home", "ENG-MUN1"))
	var away := str(ctx.get("away", "ENG-MCI1"))
	var rules: Dictionary = ctx.get("rules", {})
	var sides: Dictionary = ctx.get("sides", {})
	var context: Dictionary = ctx.get("context", {})
	var bare := MatchEngine.new(seed_value, home, away, Callable(), rules, sides)
	_run_engine(bare)
	var plain := MatchEngine.new(seed_value, home, away, CommentaryRender.render, rules, sides)
	_run_engine(plain)
	var narrative := MatchEngine.new(seed_value, home, away,
		CommentaryContext.narrator(context), rules, sides)
	_run_engine(narrative)
	var base := structural(bare)
	if structural(plain) != base:
		out.append("C-NARR-01: seed %d plain render diverged from no narrator" % seed_value)
	if structural(narrative) != base:
		out.append("C-NARR-01: seed %d narrative context diverged from no narrator" % seed_value)
	return out


static func _run_engine(engine: MatchEngine) -> void:
	engine.half = 1
	engine.clock = 2699.5
	engine.added[0] = 0.0
	var guard := 0
	while engine.phase != "half_time" and guard < 400:
		engine.tick()
		guard += 1
	if engine.phase == "half_time":
		engine.begin_second_half()
	engine.half = 2
	engine.clock = 5399.5
	engine.added[1] = 0.0
	var scorer = null
	for p in engine.players:
		if p.team == 0 and not p.is_gk:
			scorer = p
			break
	if scorer != null:
		engine.ball.last_touch_id = scorer.id
		engine.ball.last_touch_team = 0
		engine._score_goal(1)
	engine.run_to_full_time()


static func _truth_breaches(ctx: Dictionary) -> Array:
	var out: Array = []
	if not ctx.has("scoring"):
		return out
	for phase in ["half_time", "et_break", "full_time", "shootout"]:
		for hg in range(0, 4):
			for ag in range(0, 4):
				for pens in [[-1, -1], [3, 2], [2, 3]]:
					var state := {"home_goals": hg, "away_goals": ag,
						"pens_home": int(pens[0]), "pens_away": int(pens[1]),
						"shootout_done": int(pens[0]) >= 0, "abandoned": false}
					var line := CommentaryConsequences.break_line(ctx, phase, state)
					if phase == "shootout" and line != "":
						out.append("C-NARR-02: a live shootout printed a consequence: " + line)
						continue
					out.append_array(_claim_breaches(ctx, phase, state, line))
	var abandoned := {"home_goals": 1, "away_goals": 0, "pens_home": -1,
		"pens_away": -1, "shootout_done": false, "abandoned": true}
	if CommentaryConsequences.break_line(ctx, "full_time", abandoned) != "":
		out.append("C-NARR-02: an abandoned match printed a consequence")
	return out


static func _claim_breaches(ctx: Dictionary, phase: String, state: Dictionary,
		line: String) -> Array:
	var out: Array = []
	if line == "":
		return out
	var hg := int(state.get("home_goals", 0))
	var ag := int(state.get("away_goals", 0))
	if phase == "half_time":
		for word in SETTLED_WORDS:
			if line.contains(word):
				out.append("C-NARR-02: Half-Time printed a settled claim: " + line)
				return out
	if line.begins_with("AS IT STANDS:"):
		if line.contains(" ON AGG"):
			out.append_array(_agg_claim(ctx, hg, ag, line, "AS IT STANDS"))
		else:
			var tokens := line.replace("AS IT STANDS:", "").strip_edges().split(" ", false)
			if tokens.size() >= 2:
				var abbr := str(tokens[0])
				var pos := _leading_int(str(tokens[tokens.size() - 1]))
				var club := _club_of_abbr(ctx, abbr)
				var projected := CommentaryConsequences.project_positions(ctx, hg, ag)
				if club == "" or int(projected.get(club, 0)) != pos:
					out.append("C-NARR-02: table claim disagrees with the projection: " + line)
		return out
	if line == "LEVEL ON AGGREGATE":
		var totals := CommentaryConsequences.aggregate_totals(ctx, hg, ag)
		if int(totals[0]) != int(totals[1]):
			out.append("C-NARR-02: aggregate claim is not level: " + line)
		return out
	if line.begins_with("AGG "):
		return _agg_claim(ctx, hg, ag, line, "AGG")
	if line.contains("EXTRA TIME · "):
		var nums := _numbers(line)
		var high := maxi(hg, ag)
		var low := mini(hg, ag)
		if nums.size() < 2 or int(nums[0]) != high or int(nums[1]) != low:
			out.append("C-NARR-02: extra-time claim disagrees with the score: " + line)
		return out
	if line.contains(" THROUGH · "):
		var parts := line.split(" ", false)
		var winner_abbr := str(parts[0]) if parts.size() > 0 else ""
		var winner := _ledger_winner(ctx, hg, ag, int(state.get("pens_home", -1)),
			int(state.get("pens_away", -1)))
		if winner_abbr != _abbr_of(ctx, winner):
			out.append("C-NARR-02: knockout claim disagrees with the ledger: " + line)
		return out
	if line.ends_with(" WIN THE TROPHY"):
		var abbr := line.replace(" WIN THE TROPHY", "")
		var winner := _ledger_winner(ctx, hg, ag, int(state.get("pens_home", -1)),
			int(state.get("pens_away", -1)))
		if abbr != _abbr_of(ctx, winner):
			out.append("C-NARR-02: trophy claim disagrees with the ledger: " + line)
		return out
	if line.contains(" UNBEATEN IN ") or line.contains(" WINLESS IN "):
		return _streak_breaches(ctx, hg, ag, line)
	return out


static func _agg_claim(ctx: Dictionary, hg: int, ag: int, line: String,
		prefix: String) -> Array:
	var out: Array = []
	var nums := _numbers(line)
	var totals := CommentaryConsequences.aggregate_totals(ctx, hg, ag)
	if nums.size() < 2:
		out.append("C-NARR-02: aggregate claim carries no score: " + line)
		return out
	if maxi(int(nums[0]), int(nums[1])) != maxi(int(totals[0]), int(totals[1])) \
			or mini(int(nums[0]), int(nums[1])) != mini(int(totals[0]), int(totals[1])):
		out.append("C-NARR-02: aggregate claim disagrees with the ledger: " + line)
	if prefix == "AGG" and line.contains("DECIDES IT") and int(totals[0]) != int(totals[1]):
		out.append("C-NARR-02: extra-time call on a decided tie: " + line)
	if prefix == "AGG" and line.contains(" AHEAD"):
		var abbr := _token_before(line, " AHEAD")
		if abbr != _aggregate_leader(ctx, totals):
			out.append("C-NARR-02: aggregate leader claim named the wrong club: " + line)
	return out


static func _streak_breaches(ctx: Dictionary, hg: int, ag: int, line: String) -> Array:
	var out: Array = []
	var kind := "unbeaten" if line.contains(" UNBEATEN IN ") else "winless"
	var parts := line.split(" ", false)
	var abbr := str(parts[0])
	var run := _last_int(line)
	var key := "home" if abbr == str(ctx.get("home_abbr", "")) else "away"
	var info: Dictionary = (ctx.get("streaks", {}) as Dictionary).get(key, {})
	if str(info.get("kind", "")) != kind or int(info.get("run", 0)) + 1 != run:
		out.append("C-NARR-02: streak claim disagrees with the ledger: " + line)
	var mine := hg if key == "home" else ag
	var theirs := ag if key == "home" else hg
	if kind == "unbeaten" and mine < theirs:
		out.append("C-NARR-02: unbeaten streak extended after a loss: " + line)
	if kind == "winless" and mine > theirs:
		out.append("C-NARR-02: winless streak extended after a win: " + line)
	return out


static func _priority_breaches(ctx: Dictionary) -> Array:
	var out: Array = []
	if bool(ctx.get("friendly", false)):
		return out
	var order := ["AGGREGATE", "GOLDEN BOOT", "MILESTONE", "HOT FORM", "REUNION",
		"BAN RISK", "HOT SEAT", "STREAK"]
	var eligible := {}
	for raw in ctx.get("home_starters", []):
		var p: Dictionary = raw
		eligible[str(p.get("player_id", ""))] = p
	for raw in ctx.get("away_starters", []):
		var p: Dictionary = raw
		eligible[str(p.get("player_id", ""))] = p
	var cats := {}
	var players := {}
	var last := -1
	for raw in ctx.get("subplots", []):
		var item: Dictionary = raw
		var cat := str(item.get("category", ""))
		var idx := order.find(cat)
		if idx < 0:
			out.append("C-NARR-03: unknown subplot category: " + cat)
			continue
		if idx < last:
			out.append("C-NARR-03: subplot %s came after a lower-priority hook" % cat)
		last = maxi(last, idx)
		if cats.has(cat):
			out.append("C-NARR-03: duplicate subplot category: " + cat)
		cats[cat] = true
		if str(item.get("fact", "")) == "":
			out.append("C-NARR-03: a subplot carries no fact: " + cat)
		if str(item.get("kind", "")) != "player":
			continue
		var pid := str(item.get("entity_id", ""))
		if pid == "":
			out.append("C-NARR-03: a player subplot names nobody")
			continue
		if players.has(pid):
			out.append("C-NARR-03: a player repeated across subplots: " + pid)
		players[pid] = true
		if not eligible.is_empty():
			var entry: Dictionary = eligible.get(pid, {})
			if entry.is_empty() or not bool(entry.get("eligible", false)):
				out.append("C-NARR-03: a subplot names a player outside today's XI: " + pid)
	var tag := str(ctx.get("news_tag", ""))
	if tag == "KNOCKOUT" and cats.has("AGGREGATE"):
		out.append("C-NARR-03: an aggregate subplot repeated the News headline")
	if tag == "HOT SEAT" and cats.has("HOT SEAT"):
		out.append("C-NARR-03: a hot-seat subplot repeated the News headline")
	if tag == "STREAK" and cats.has("STREAK"):
		out.append("C-NARR-03: a streak subplot repeated the News headline")
	return out


static func _boundary_breaches(ctx: Dictionary) -> Array:
	var out: Array = []
	if ctx.is_empty():
		return out
	if bool(ctx.get("friendly", false)):
		if str(ctx.get("stakes_line", "")) != "" \
				or not (ctx.get("subplots", []) as Array).is_empty() \
				or str(ctx.get("news_tag", "")) != "":
			out.append("C-NARR-04: a friendly carried competitive narrative stakes")
		var narrator := CommentaryContext.narrator(ctx)
		var fields := {"team_name": "Home", "a_short": "HOM", "a_score": 1,
			"b_short": "AWY", "b_score": 0}
		for kind in ["kickoff", "half_time", "full_time"]:
			if narrator.is_valid():
				var got := str(narrator.call(kind, 7, fields))
				if got != CommentaryRender.render(kind, 7, fields):
					out.append("C-NARR-04: a friendly changed %s commentary" % kind)
		for phase in ["half_time", "et_break", "full_time", "shootout"]:
			var state := {"home_goals": 1, "away_goals": 0, "pens_home": -1,
				"pens_away": -1, "shootout_done": false, "abandoned": false}
			if CommentaryConsequences.break_line(ctx, phase, state) != "":
				out.append("C-NARR-04: a friendly printed a %s consequence" % phase)
	for phase in ["half_time", "et_break", "full_time"]:
		var state := {"home_goals": 1, "away_goals": 0, "pens_home": -1,
			"pens_away": -1, "shootout_done": false, "abandoned": true}
		if CommentaryConsequences.break_line(ctx, phase, state) != "":
			out.append("C-NARR-04: an abandoned match printed a %s consequence" % phase)
	var live := {"home_goals": 1, "away_goals": 0, "pens_home": 2,
		"pens_away": 1, "shootout_done": false, "abandoned": false}
	if CommentaryConsequences.break_line(ctx, "shootout", live) != "":
		out.append("C-NARR-04: a live shootout printed a consequence")
	return out


static func _ledger_winner(ctx: Dictionary, hg: int, ag: int, pens_home: int,
		pens_away: int) -> String:
	var agg: Dictionary = ctx.get("aggregate", {})
	var winner := ""
	if not agg.is_empty() and bool(agg.get("has_aggregate", false)):
		var totals := CommentaryConsequences.aggregate_totals(ctx, hg, ag)
		if int(totals[0]) > int(totals[1]):
			winner = str(agg.get("tie_home", ""))
		elif int(totals[1]) > int(totals[0]):
			winner = str(agg.get("tie_away", ""))
	elif hg > ag:
		winner = str(ctx.get("home_id", ""))
	elif ag > hg:
		winner = str(ctx.get("away_id", ""))
	if winner == "" and pens_home >= 0 and pens_away >= 0 and pens_home != pens_away:
		winner = str(ctx.get("home_id", "")) if pens_home > pens_away \
			else str(ctx.get("away_id", ""))
	return winner


static func _aggregate_leader(ctx: Dictionary, totals: Array) -> String:
	var agg: Dictionary = ctx.get("aggregate", {})
	if int(totals[0]) > int(totals[1]):
		return str(agg.get("tie_home_abbr", ""))
	if int(totals[1]) > int(totals[0]):
		return str(agg.get("tie_away_abbr", ""))
	return ""


static func _abbr_of(ctx: Dictionary, club_id: String) -> String:
	if club_id == "":
		return ""
	if club_id == str(ctx.get("home_id", "")):
		return str(ctx.get("home_abbr", ""))
	if club_id == str(ctx.get("away_id", "")):
		return str(ctx.get("away_abbr", ""))
	var agg: Dictionary = ctx.get("aggregate", {})
	if club_id == str(agg.get("tie_home", "")):
		return str(agg.get("tie_home_abbr", ""))
	if club_id == str(agg.get("tie_away", "")):
		return str(agg.get("tie_away_abbr", ""))
	return ""


static func _club_of_abbr(ctx: Dictionary, abbr: String) -> String:
	if abbr == str(ctx.get("home_abbr", "")):
		return str(ctx.get("home_id", ""))
	if abbr == str(ctx.get("away_abbr", "")):
		return str(ctx.get("away_id", ""))
	return ""


static func _numbers(line: String) -> Array:
	var out: Array = []
	var current := ""
	for i in range(line.length()):
		var ch := line.unicode_at(i)
		if ch >= 48 and ch <= 57:
			current += line[i]
		elif current != "":
			out.append(int(current))
			current = ""
	if current != "":
		out.append(int(current))
	return out


static func _leading_int(token: String) -> int:
	var current := ""
	for i in range(token.length()):
		var ch := token.unicode_at(i)
		if ch < 48 or ch > 57:
			break
		current += token[i]
	return int(current) if current != "" else 0


static func _last_int(line: String) -> int:
	var nums := _numbers(line)
	return int(nums[nums.size() - 1]) if not nums.is_empty() else 0


static func _token_before(line: String, marker: String) -> String:
	var idx := line.rfind(marker)
	if idx < 0:
		return ""
	var head := line.substr(0, idx).strip_edges()
	var parts := head.split(" ", false)
	return str(parts[parts.size() - 1]) if not parts.is_empty() else ""
