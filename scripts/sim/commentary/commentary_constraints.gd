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
			breaches = CommentaryTruthScopes.breaches(ctx)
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
