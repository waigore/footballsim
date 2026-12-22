class_name CommentaryTruthScopes
extends RefCounted


static func breaches(ctx: Dictionary) -> Array:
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
		for word in CommentaryConstraints.SETTLED_WORDS:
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
