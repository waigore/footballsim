class_name RulesSplit
extends RefCounted


static func handles(competition_id: String, rules: Dictionary) -> bool:
	return int(rules.get("split_after", 0)) > 0 and competition_id != "" \
		and not LeagueRulesStore.shipped(competition_id)


static func owns(season: LeagueSeason, competition_id: String) -> bool:
	return season != null and season.save != null \
		and handles(competition_id, season.save.rules_for(competition_id))


static func ids(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	for cid in season.save.actives:
		if owns(season, str(cid)):
			out.append(str(cid))
	return out


static func spec(competition_id: String, rules: Dictionary) -> Dictionary:
	var after := int(rules.get("split_after", 0))
	var clubs := int(rules.get("clubs", 0))
	return {"meta": LeagueStandingsLocks.meta_of(competition_id),
		"competition_id": competition_id, "after": after, "pre": int(clubs / 2) * after,
		"clubs": clubs, "prefix": competition_id.to_lower() + "-sp"}


static func sizes(rules: Dictionary) -> Dictionary:
	var clubs := int(rules.get("clubs", 0))
	var raw: Variant = rules.get("split_bands", [])
	var bands: Array = (raw as Array).duplicate() if raw is Array else []
	if bands.is_empty():
		var size := int(rules.get("split_size", int(clubs / 2)))
		for _i in range(int(clubs / size) if size > 0 else 0):
			bands.append(size)
	var out := {}
	for i in range(bands.size()):
		out["band%d" % (i + 1)] = int(bands[i])
	return out


static func legs(rules: Dictionary, bands: Dictionary) -> int:
	var longest := 0
	for band in bands:
		longest = maxi(longest, int(bands[band]))
	var per := longest - 1 if longest % 2 == 0 else longest
	var post := int(rules.get("matchdays", 0)) - int(rules.get("split_after", 0))
	return 2 if per > 0 and post >= 2 * per else 1


static func halved(rows: Array) -> Dictionary:
	var out := {}
	for row in rows:
		var reg := int((row as Dictionary).get("points", 0))
		out[str((row as Dictionary)["club_id"])] = int((reg + 1) / 2) - reg
	return out


static func apply(season: LeagueSeason, competition_id: String) -> bool:
	if not owns(season, competition_id):
		return false
	var rules := season.save.rules_for(competition_id)
	var bands := sizes(rules)
	var plan := spec(competition_id, rules)
	var lock := SplitLock.next_lock(season, plan, bands)
	if lock.is_empty():
		return false
	if not lock.has("competition_id"):
		lock["competition_id"] = competition_id
		if str(rules.get("split_points", "full")) == "halved":
			lock["pts_delta"] = halved(season.record.standings.table(competition_id))
	return SplitLock.install_bands(season, plan, bands, lock, legs(rules, bands),
		str(rules.get("season_start", "")))


static func maybe_apply(season: LeagueSeason) -> bool:
	var any := false
	for cid in ids(season):
		any = apply(season, str(cid)) or any
	return any


static func settle(season: LeagueSeason) -> bool:
	var any := false
	for cid in ids(season):
		any = SplitLock.settle(season, LeagueStandingsLocks.meta_of(str(cid))) or any
	return any


static func clear(season: LeagueSeason) -> void:
	for cid in ids(season):
		SplitLock.clear(season, LeagueStandingsLocks.meta_of(str(cid)))


static func pre_split(mode: String, rules: Dictionary, seed: int, competition_id: String,
		align_years: int = 0) -> Array:
	var after := int(rules.get("split_after", 0))
	var capped := rules.duplicate()
	capped["fill_to_matchdays"] = true
	capped["matchdays"] = after
	var out: Array = []
	for row in FixtureCalendar.build(mode, capped, seed, competition_id, align_years):
		if int((row as Dictionary).get("matchday", 0)) <= after:
			out.append(row)
	return out
