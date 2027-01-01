class_name FriendliesOneoffScopes
extends RefCounted


static func pairing() -> Array:
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if not modern is Dictionary:
		return _legacy_pairing()
	var windows: Dictionary = modern
	var found: Array = []
	var fixtures := _oneoffs()
	if fixtures.is_empty():
		return found
	var demand := _demand_leagues()
	var leagues := FriendliesScopeQueries.club_leagues()
	var tiers := _tier_map(leagues)
	var nations := _nation_map(leagues)
	var neutral_exists := neutral_available()
	var mix := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		var fx_id := str(fx.get("id", ""))
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		var home_league := str(leagues.get(home, ""))
		var away_league := str(leagues.get(away, ""))
		var date := str(fx.get("kickoff", ""))
		if not FriendliesCalendarScopes.window_contains(windows.get(home_league, {}), date) \
				or not FriendliesCalendarScopes.window_contains(
					windows.get(away_league, {}), date):
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s paired two clubs without overlapping windows" % fx_id))
		var home_demand := demand.has(home_league)
		var away_demand := demand.has(away_league)
		if not home_demand and not away_demand:
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s pairs two supply-only clubs" % fx_id))
		var cross := _nation(nations, home) != _nation(nations, away)
		var top: bool = int(tiers.get(home, 0)) == 0 and int(tiers.get(away, 0)) == 0
		var venue := str(fx.get("venue", ""))
		if top and cross:
			if venue == "" and neutral_exists:
				found.append(_breach(FriendliesConstraints.ID_PAIRING,
					"%s top-flight cross-nation one-off has no neutral venue" % fx_id))
		elif venue != "":
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s domestic or lower-tier one-off has a neutral venue %s"
				% [fx_id, venue]))
		_bump_mix(mix, home, home_demand, cross)
		_bump_mix(mix, away, away_demand, cross)
	found.append_array(_mix_check(mix, windows, tiers, leagues, nations))
	return found


static func balance() -> Array:
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if not modern is Dictionary:
		return []
	var demand := _demand_leagues()
	var leagues := FriendliesScopeQueries.club_leagues()
	var homes := {}
	var aways := {}
	for raw in _oneoffs():
		var fx: Dictionary = raw
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		if demand.has(str(leagues.get(home, ""))):
			homes[home] = int(homes.get(home, 0)) + 1
		if demand.has(str(leagues.get(away, ""))):
			aways[away] = int(aways.get(away, 0)) + 1
	var found: Array = []
	for raw in homes.keys():
		var club := str(raw)
		var h := int(homes.get(club, 0))
		var w := int(aways.get(club, 0))
		if absi(h - w) > 1:
			found.append(_breach(FriendliesConstraints.ID_BALANCE,
				"%s plays %d home and %d away one-offs" % [club, h, w]))
	for raw in aways.keys():
		var club := str(raw)
		if homes.has(club):
			continue
		var w := int(aways.get(club, 0))
		if w > 1:
			found.append(_breach(FriendliesConstraints.ID_BALANCE,
				"%s plays 0 home and %d away one-offs" % [club, w]))
	return found


static func _legacy_pairing() -> Array:
	var found: Array = []
	var oneoffs := _oneoffs()
	for raw in oneoffs:
		var fx: Dictionary = raw
		if str(fx.get("venue", "")) == "":
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s has no neutral venue" % str(fx["id"])))
	if oneoffs.is_empty():
		return found
	var nations := {}
	for raw in FriendliesScopeQueries.active_leagues():
		var country := LeagueTiers.country_of(str(raw))
		if country != "":
			nations[country] = true
	var clubs := FriendliesScopeQueries.club_leagues()
	var multi := nations.size() > 1
	var cross := false
	for raw in oneoffs:
		var fx: Dictionary = raw
		var hn := LeagueTiers.country_of(str(clubs.get(str(fx.get("home_club_id", "")), "")))
		var an := LeagueTiers.country_of(str(clubs.get(str(fx.get("away_club_id", "")), "")))
		if hn != "" and an != "" and hn != an:
			cross = true
		if not multi and hn != "" and an != "" and hn != an:
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s paired two nations in a single-nation save" % str(fx["id"])))
	if multi and not cross:
		found.append(_breach(FriendliesConstraints.ID_PAIRING,
			"no one-off friendly paired across nations"))
	return found


static func _oneoffs() -> Array:
	var out: Array = []
	for raw in FriendliesScopeQueries.friendly_ids():
		var cid := str(raw)
		if Friendlies.format(cid) == Friendlies.FORMAT_ONEOFF:
			out.append_array(FriendliesScopeQueries.comp_fixtures(cid))
	return out


static func _demand_leagues() -> Dictionary:
	var out := {}
	for raw in FriendliesScopeQueries.active_leagues():
		out[str(raw)] = true
	return out


static func _tier_map(leagues: Dictionary) -> Dictionary:
	var out := {}
	for raw in leagues.keys():
		var cid := str(raw)
		var league := str(leagues[raw])
		out[cid] = maxi(LeagueTiers.tier_of(league), 0)
	return out


static func _nation_map(leagues: Dictionary) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id, competition_id, country FROM club;"):
		var club := str(row.get("id", ""))
		var league := str(leagues.get(club, row.get("competition_id", "")))
		var nation := LeagueTiers.country_of(league)
		if nation == "":
			nation = str(row.get("country", ""))
		out[club] = nation
	return out


static func _nation(nations: Dictionary, club: String) -> String:
	return str(nations.get(club, ""))


static func _bump_mix(mix: Dictionary, club: String, demand: bool, cross: bool) -> void:
	if not demand or club == "":
		return
	var entry: Dictionary = mix.get(club, {"n": 0, "f": 0})
	entry["n"] = int(entry.get("n", 0)) + 1
	if cross:
		entry["f"] = int(entry.get("f", 0)) + 1
	mix[club] = entry


static func _mix_check(mix: Dictionary, windows: Dictionary, tiers: Dictionary,
		leagues: Dictionary, nations: Dictionary) -> Array:
	var found: Array = []
	for raw in mix.keys():
		var club := str(raw)
		var entry: Dictionary = mix[raw]
		var n := int(entry.get("n", 0))
		if n == 0:
			continue
		var f := int(entry.get("f", 0))
		var league := str(leagues.get(club, ""))
		if int(tiers.get(club, 0)) != 0:
			if n <= 3 and f > 0:
				found.append(_breach(FriendliesConstraints.ID_PAIRING,
					"%s lower-tier one-off mix has %d cross-nation ties in %d ties"
					% [club, f, n]))
			elif n >= 4 and f > 1:
				found.append(_breach(FriendliesConstraints.ID_PAIRING,
					"%s lower-tier one-off mix has %d cross-nation ties in %d ties"
					% [club, f, n]))
			continue
		if n < 3:
			continue
		var target := roundi(0.6 * float(n))
		var own_nation := _nation(nations, club)
		if _cross_possible(windows, league, own_nation):
			if f != target:
				found.append(_breach(FriendliesConstraints.ID_PAIRING,
					"%s top-flight one-off mix has %d cross-nation ties in %d ties, not %d"
					% [club, f, n, target]))
		elif f != 0:
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s top-flight one-off mix has %d cross-nation ties without a cross-nation opponent"
				% [club, f]))
	return found


static func _cross_possible(windows: Dictionary, own_league: String,
		own_nation: String) -> bool:
	if own_nation == "":
		return false
	var own_win: Variant = windows.get(own_league, {})
	if not own_win is Dictionary or (own_win as Dictionary).is_empty():
		return false
	var own_start := str((own_win as Dictionary).get("start", ""))
	var own_end := str((own_win as Dictionary).get("end", ""))
	if own_start == "" or own_end == "" or own_start > own_end:
		return false
	for raw in windows.keys():
		var league := str(raw)
		if league == own_league:
			continue
		var nation := LeagueTiers.country_of(league)
		if nation == "" or nation == own_nation:
			continue
		var win: Variant = windows[raw]
		if not win is Dictionary:
			continue
		var start := str((win as Dictionary).get("start", ""))
		var end := str((win as Dictionary).get("end", ""))
		if start == "" or end == "" or start > end:
			continue
		if start <= own_end and own_start <= end:
			return true
	return false


static func neutral_available() -> bool:
	for row in PLRepository.shared().competitions():
		var rules: Variant = (row as Dictionary).get("rules", {})
		if rules is String:
			rules = JSON.parse_string(rules as String)
		if not rules is Dictionary:
			continue
		if str((rules as Dictionary).get("kind", "")) == "friendly":
			continue
		for entry in (rules as Dictionary).get("rounds", []):
			if not entry is Dictionary:
				continue
			if str((entry as Dictionary).get("host", "")) != "neutral":
				continue
			if str((entry as Dictionary).get("venue", "")) != "":
				return true
	return false


static func _breach(id: String, detail: String) -> Dictionary:
	return FriendliesConstraints.breach(id, detail)
