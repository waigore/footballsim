class_name GeometryFinalsScopes
extends RefCounted


static func context(season: LeagueSeason, competition_id: String) -> Dictionary:
	var ladder: Array = []
	for row in season.record.standings.table(competition_id):
		ladder.append(str((row as Dictionary)["club_id"]))
	var index := LeagueFinalsSeries.season_index(season, competition_id)
	var honours: Array = []
	for value in LeagueFinalsSeries.honours(season.save, competition_id):
		if int((value as Dictionary)["season_index"]) == index:
			honours.append(value)
	return {"competition_id": competition_id, "ladder": ladder, "honours": honours,
		"rounds": LeagueFinalsRules.rounds(competition_id),
		"bracket": LeagueFinalsSeries.bracket(competition_id)}


static func bracket_breaches(ctx: Dictionary) -> Array:
	var cid := str(ctx.get("competition_id", ""))
	var ladder: Array = ctx.get("ladder", [])
	var rounds: Array = ctx.get("rounds", [])
	if cid == "" or rounds.is_empty():
		return []
	var ties := {}
	for raw in ctx.get("bracket", []):
		ties[str((raw as Dictionary).get("id", ""))] = (raw as Dictionary).get("ties", [])
	var found: Array = []
	var open := false
	var last: Array = []
	for raw in rounds:
		var stage := str((raw as Dictionary).get("stage", ""))
		var have: Array = ties.get(stage, [])
		if have.is_empty():
			open = true
			continue
		if open:
			found.append(_breach("%s %s is drawn before the round ahead of it" % [cid, stage]))
		found.append_array(_round_breaches(cid, raw as Dictionary, have, ladder, ties))
		open = not _complete(have)
		last = have
	found.append_array(_crown_breaches(cid, ladder, last if not open else [],
		ctx.get("honours", []) as Array, rounds.size() == ties.size()))
	return found


static func _round_breaches(cid: String, rule: Dictionary, have: Array, ladder: Array,
		ties: Dictionary) -> Array:
	var stage := str(rule.get("stage", ""))
	var pairs: Array = rule.get("pairs", [])
	if have.size() != pairs.size():
		return [_breach("%s %s holds %d ties, not %d" % [cid, stage, have.size(), pairs.size()])]
	var found: Array = []
	var two_legs := int(rule.get("legs", 1)) > 1
	for i in pairs.size():
		var tie: Dictionary = have[i]
		var sides := [_side((pairs[i] as Array)[0], ladder, ties),
			_side((pairs[i] as Array)[1], ladder, ties)]
		sides.sort_custom(func(a: String, b: String) -> bool:
			return _place(a, ladder) < _place(b, ladder))
		var home := str(sides[1] if two_legs else sides[0])
		var away := str(sides[0] if two_legs else sides[1])
		if str(tie.get("home", "")) != home or str(tie.get("away", "")) != away:
			found.append(_breach("%s %s tie %d is %s v %s, the ladder says %s v %s"
				% [cid, stage, i + 1, str(tie.get("home", "")), str(tie.get("away", "")),
				home, away]))
		var winner := str(tie.get("winner", ""))
		if winner != "" and winner != home and winner != away:
			found.append(_breach("%s %s tie %d is won by %s, who did not play it"
				% [cid, stage, i + 1, winner]))
	return found


static func _crown_breaches(cid: String, ladder: Array, final_ties: Array, honours: Array,
		drawn: bool) -> Array:
	var champion := ""
	if drawn and final_ties.size() == 1:
		champion = str((final_ties[0] as Dictionary).get("winner", ""))
	if champion == "":
		return [] if honours.is_empty() else [
			_breach("%s records a Champion before the Grand Final is won" % cid)]
	if honours.size() != 1:
		return [_breach("%s records %d Champions for one season" % [cid, honours.size()])]
	var found: Array = []
	var record: Dictionary = honours[0]
	if str(record.get("champions", "")) != champion:
		found.append(_breach("%s crowns %s but %s won the Grand Final"
			% [cid, str(record.get("champions", "")), champion]))
	if ladder.is_empty() or str(record.get("premiers", "")) != str(ladder[0]):
		found.append(_breach("%s names %s Premiers, not the top of the ladder"
			% [cid, str(record.get("premiers", ""))]))
	return found


static func _side(token: Variant, ladder: Array, ties: Dictionary) -> String:
	if token is int or token is float:
		var at := int(token) - 1
		return str(ladder[at]) if at >= 0 and at < ladder.size() else ""
	var parts := str(token).split("_")
	var winners: Array = []
	for tie in ties.get(LeagueFinalsRules.PREFIX + parts[0], []):
		if str((tie as Dictionary).get("winner", "")) != "":
			winners.append(str((tie as Dictionary)["winner"]))
	if winners.is_empty():
		return ""
	if parts[1] == "LOW" or parts[1] == "HIGH":
		winners.sort_custom(func(a: String, b: String) -> bool:
			return _place(a, ladder) < _place(b, ladder))
		return str(winners[winners.size() - 1] if parts[1] == "LOW" else winners[0])
	var at := int(parts[1]) - 1
	return str(winners[at]) if at >= 0 and at < winners.size() else ""


static func _place(club: String, ladder: Array) -> int:
	var at := ladder.find(club)
	return at if at >= 0 else 99


static func _complete(ties: Array) -> bool:
	for tie in ties:
		if str((tie as Dictionary).get("winner", "")) == "":
			return false
	return true


static func _breach(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_FINALS, detail)
