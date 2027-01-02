class_name ConmebolAccessSeasonScopes
extends RefCounted


static func projection(ctx: Dictionary) -> Array:
	var found: Array = ConmebolAccessFieldScopes.fallback_breaches(
		ctx, ConmebolAccessConstraints.ID_PROJECTION)
	var expected: Variant = ctx.get("rollover", [])
	var projected: Variant = ctx.get("projected", [])
	if not (expected is Array) or not (projected is Array):
		return found
	for entry in (expected as Array):
		if not (projected as Array).has(str(entry)):
			found.append(_breach(ConmebolAccessConstraints.ID_PROJECTION,
				"the rollover writes %s, the projection does not" % str(entry)))
	for entry in (projected as Array):
		if not (expected as Array).has(str(entry)):
			found.append(_breach(ConmebolAccessConstraints.ID_PROJECTION,
				"the projection adds %s, the rollover does not" % str(entry)))
		if found.size() >= 8:
			break
	return found


static func prizes(ctx: Dictionary) -> Array:
	var found: Array = []
	for cid in LeagueConmebol.IDS:
		var rule := MarketPrize.conmebol_rule(str(cid))
		if rule.is_empty():
			found.append(_breach(ConmebolAccessConstraints.ID_PRIZES,
				"%s has no CONMEBOL prize table" % str(cid)))
	for row in PLDatabase.rows(
			"SELECT club_id, counterparty, season_index, COUNT(*) AS n, MIN(amount) AS lo "
			+ "FROM club_ledger WHERE kind = ? AND (counterparty LIKE 'LIB:%' "
			+ "OR counterparty LIKE 'SUD:%' OR counterparty LIKE 'REC:%') "
			+ "GROUP BY club_id, counterparty, season_index;",
			[MarketFinance.KIND_PRIZE]):
		if int(row.get("n", 0)) > 1:
			found.append(_breach(ConmebolAccessConstraints.ID_PRIZES,
				"%s paid %d times for %s"
				% [str(row["club_id"]), int(row.get("n", 0)), str(row["counterparty"])]))
		if int(row.get("lo", 0)) <= 0:
			found.append(_breach(ConmebolAccessConstraints.ID_PRIZES,
				"%s received non-positive prize for %s"
				% [str(row["club_id"]), str(row["counterparty"])]))
	found.append_array(FastOnlyPrizeScopes.ledger(ctx,
		ConmebolAccessConstraints.ID_PRIZES, ["LIB", "SUD", "REC"]))
	return found


static func live(ctx: Dictionary) -> Array:
	var found: Array = []
	if not _enabled(ctx):
		return found
	for cid in LeagueConmebol.IDS:
		var competition_id := str(cid)
		var rounds := LeagueConmebol.round_ids(competition_id)
		for i in range(rounds.size()):
			var round_id := str(rounds[i])
			if not LeagueConmebol.has_stage(competition_id, round_id):
				continue
			if i > 0:
				var previous := str(rounds[i - 1])
				if not LeagueConmebol.stage_complete(competition_id, previous):
					found.append(_breach(ConmebolAccessConstraints.ID_LIVE,
						"%s %s is drawn before %s is complete"
						% [competition_id, round_id, previous]))
			if not LeagueConmebol.stage_complete(competition_id, round_id):
				continue
			var next := CompetitionRules.next_round(competition_id, round_id)
			if next != "":
				if not LeagueConmebol.has_stage(competition_id, next):
					found.append(_breach(ConmebolAccessConstraints.ID_LIVE,
						"%s %s is complete but %s is not drawn"
						% [competition_id, round_id, next]))
				continue
			if LeagueTieStore.winner_of(competition_id, round_id) == "":
				found.append(_breach(ConmebolAccessConstraints.ID_LIVE,
					"%s %s is complete without a champion"
					% [competition_id, round_id]))
	return found


static func _enabled(ctx: Dictionary) -> bool:
	if ctx.has("enabled"):
		return bool(ctx["enabled"])
	var save := LeagueSave.current
	return save != null and not LeagueConmebol.active_ids(save).is_empty()


static func _breach(id: String, detail: String) -> Dictionary:
	return ConmebolAccessConstraints.breach(id, detail)
