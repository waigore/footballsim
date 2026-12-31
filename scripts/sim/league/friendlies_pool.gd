class_name FriendliesPool
extends RefCounted


static func supply_windows(save: LeagueSave, full_active: Array, epoch: String,
		start_token: String, cycle: String) -> Dictionary:
	var full := {}
	for raw in full_active:
		full[str(raw)] = true
	var align := _alignment(save)
	var out := {}
	for raw in LeaguePyramidLinks.shipped():
		var cid := str(raw)
		if full.has(cid):
			continue
		if not _opening(cid, cycle, start_token, align):
			continue
		var win := _window_for(cid, epoch, start_token)
		if not win.is_empty():
			out[cid] = win
	return out


static func pool_leagues(full_leagues: Array, windows: Dictionary) -> Array:
	var out: Array = full_leagues.duplicate()
	for raw in windows.keys():
		var cid := str(raw)
		if not out.has(cid):
			out.append(cid)
	return out


static func cap_for(club: Dictionary) -> int:
	return Friendlies.MAX_TIES if bool(club.get("demand", true)) else Friendlies.GUEST_MAX_TIES


static func tier_band(club: Dictionary) -> int:
	if club.has("tier_band"):
		return int(club["tier_band"])
	return tier_of_league(str(club.get("competition_id", "")))


static func tier_of_league(league: String) -> int:
	return maxi(LeagueTiers.tier_of(league), 0)


static func nation_of_league(league: String) -> String:
	return LeagueTiers.country_of(league)


static func is_shipped_league(league: String) -> bool:
	return LeaguePyramidLinks.is_shipped(league)


static func _alignment(save: LeagueSave) -> Dictionary:
	var raw := str(save.meta.get("season_alignment", ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


static func _opening(cid: String, cycle: String, start_token: String,
		align: Dictionary) -> bool:
	if cycle != "":
		return SeasonHemisphere.of(cid) == cycle
	if align.has(cid):
		var info: Variant = align[cid]
		if info is Dictionary:
			return str((info as Dictionary).get("mode", "")) != "midseason"
	var classified := SeasonStart.classify_rules(CompetitionRules.rules(cid), start_token)
	return str(classified.get("mode", "")) != "midseason"


static func _window_for(cid: String, epoch: String, start_token: String) -> Dictionary:
	var mw1 := FriendliesWindows.mw1_of(cid)
	if mw1 == "":
		var classified := SeasonStart.classify_rules(CompetitionRules.rules(cid), start_token)
		if str(classified.get("mode", "")) == "midseason":
			return {}
		mw1 = str(classified.get("start", ""))
	if mw1 == "":
		return {}
	var start := FixtureCalendar.add_days(mw1, -FriendliesWindows.WINDOW_DAYS)
	if start < epoch:
		start = epoch
	var end := FixtureCalendar.add_days(mw1, -1)
	if start > end:
		return {}
	return {"start": start, "end": end, "mw1": mw1}
