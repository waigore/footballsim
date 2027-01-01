class_name FriendliesGuestScopes
extends RefCounted


static func eligibility() -> Array:
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if not modern is Dictionary:
		return []
	var windows: Dictionary = modern
	var found: Array = []
	var cups := _cups()
	var busy := _busy_map(cups)
	var non_stub := FriendliesScopeQueries.non_stub_clubs()
	var counts := FriendliesScopeQueries.fixture_club_counts(FriendliesScopeQueries.friendly_fixtures())
	var demand := _demand_set()
	for raw in cups:
		var cup: Dictionary = raw
		var cid := str(cup["id"])
		var guests: Array = cup["guests"]
		if guests.is_empty():
			continue
		var dates: Array = cup["dates"]
		for raw_guest in guests:
			var club := str(raw_guest)
			if not non_stub.has(club):
				found.append(_breach(FriendliesConstraints.ID_COVER,
					"%s guest %s is not a non-stub club" % [cid, club]))
				continue
			var league := str(non_stub[club])
			var win: Dictionary = windows.get(league, {})
			if win.is_empty() or str(win.get("start", "")) > str(win.get("end", "")):
				found.append(_breach(FriendliesConstraints.ID_COVER,
					"%s guest %s has no opening window" % [cid, club]))
				continue
			for raw_date in dates:
				if not FriendliesCalendarScopes.window_contains(win, str(raw_date)):
					found.append(_breach(FriendliesConstraints.ID_COVER,
						"%s guest %s falls outside its league window" % [cid, club]))
					break
			if _busy_elsewhere(busy, dates, club, cid):
				found.append(_breach(FriendliesConstraints.ID_COVER,
					"%s guest %s is not free on all cup dates" % [cid, club]))
			var cap := Friendlies.MAX_TIES if demand.has(league) else Friendlies.GUEST_MAX_TIES
			if int(counts.get(club, 0)) > cap:
				found.append(_breach(FriendliesConstraints.ID_COVER,
					"%s guest %s exceeds the tie cap %d" % [cid, club, cap]))
	return found


static func quality() -> Array:
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if not modern is Dictionary:
		return []
	var windows: Dictionary = modern
	var cups := _cups()
	if cups.is_empty():
		return []
	var busy := _busy_map(cups)
	var non_stub := FriendliesScopeQueries.non_stub_clubs()
	var counts := FriendliesScopeQueries.fixture_club_counts(FriendliesScopeQueries.friendly_fixtures())
	var demand := _demand_set()
	var found: Array = []
	for raw in cups:
		var cup: Dictionary = raw
		var cid := str(cup["id"])
		var guests: Array = cup["guests"]
		if guests.is_empty():
			continue
		var dates: Array = cup["dates"]
		var games := int(cup["games"])
		var needed := int(cup["needed"])
		var host := str(cup["host"])
		var host_nation := _club_nation(host, non_stub)
		var guest_ids := {}
		for raw_guest in guests:
			guest_ids[str(raw_guest)] = true
		var cup_counts := FriendliesScopeQueries.fixture_club_counts(cup["fixtures"] as Array)
		var candidates := _candidates(non_stub, windows, dates, host, host_nation,
			demand, counts, cup_counts, games, busy, cid)
		var guest_infos := _guest_infos(guests, non_stub)
		_check_top_flight(found, cid, guest_infos, candidates, host_nation, needed)
		_check_quality(found, cid, guest_infos, candidates, host_nation, guest_ids)
	return found


static func _candidates(non_stub: Dictionary, windows: Dictionary, dates: Array,
		host: String, host_nation: String,
		demand: Dictionary, counts: Dictionary, cup_counts: Dictionary,
		games: int, busy: Dictionary, own_cid: String) -> Array:
	var out: Array = []
	for raw in non_stub.keys():
		var club := str(raw)
		if club == host:
			continue
		var league := str(non_stub[raw])
		var win: Dictionary = windows.get(league, {})
		if win.is_empty() or str(win.get("start", "")) > str(win.get("end", "")):
			continue
		var covers := true
		for raw_date in dates:
			if not FriendliesCalendarScopes.window_contains(win, str(raw_date)):
				covers = false
				break
		if not covers:
			continue
		var nation := LeagueTiers.country_of(league)
		if nation == "":
			continue
		if host != "" and nation == host_nation:
			continue
		var cap := Friendlies.MAX_TIES if demand.has(league) else Friendlies.GUEST_MAX_TIES
		var others := int(counts.get(club, 0)) - int(cup_counts.get(club, 0))
		if others + games > cap:
			continue
		if _busy_elsewhere(busy, dates, club, own_cid):
			continue
		out.append({"id": club, "tier": maxi(LeagueTiers.tier_of(league), 0),
			"nation": nation})
	return out


static func _guest_infos(guests: Array, non_stub: Dictionary) -> Array:
	var out: Array = []
	for raw in guests:
		var club := str(raw)
		var league := str(non_stub.get(club, ""))
		var nation := LeagueTiers.country_of(league) if league != "" else ""
		var tier := maxi(LeagueTiers.tier_of(league), 0) if league != "" else 99
		out.append({"id": club, "league": league, "tier": tier, "nation": nation})
	return out


static func _check_top_flight(found: Array, cid: String, guest_infos: Array,
		candidates: Array, host_nation: String, needed: int) -> void:
	var top_nations := {}
	for raw in candidates:
		var cand: Dictionary = raw
		if int(cand["tier"]) == 0 and str(cand["nation"]) != host_nation:
			top_nations[str(cand["nation"])] = true
	if top_nations.size() < needed:
		return
	for raw in guest_infos:
		var guest: Dictionary = raw
		if int(guest["tier"]) != 0:
			found.append(_breach(FriendliesConstraints.ID_QUALITY,
				"%s guest %s is not top flight while distinct-nation top-flight guests exist"
				% [cid, str(guest["id"])]))
			return
		if str(guest["nation"]) == host_nation:
			found.append(_breach(FriendliesConstraints.ID_QUALITY,
				"%s guest %s repeats the host nation while distinct-nation top-flight guests exist"
				% [cid, str(guest["id"])]))
			return
	var seen := {}
	for raw in guest_infos:
		var nation := str((raw as Dictionary)["nation"])
		if seen.has(nation):
			found.append(_breach(FriendliesConstraints.ID_QUALITY,
				"%s guest %s repeats a nation while %d distinct top-flight nations are eligible"
				% [cid, str((raw as Dictionary)["id"]), top_nations.size()]))
			return
		seen[nation] = true


static func _check_quality(found: Array, cid: String, guest_infos: Array,
		candidates: Array, host_nation: String, guest_ids: Dictionary) -> void:
	var guest_nations := {}
	for raw in guest_infos:
		var nation := str((raw as Dictionary)["nation"])
		guest_nations[nation] = int(guest_nations.get(nation, 0)) + 1
	for raw in guest_infos:
		var guest: Dictionary = raw
		var tier := int(guest["tier"])
		var nation := str(guest["nation"])
		var repeat := nation == host_nation or int(guest_nations.get(nation, 0)) > 1
		for raw_c in candidates:
			var cand: Dictionary = raw_c
			if guest_ids.has(str(cand["id"])):
				continue
			var cand_tier := int(cand["tier"])
			var cand_nation := str(cand["nation"])
			if cand_tier < tier:
				found.append(_breach(FriendliesConstraints.ID_QUALITY,
					"%s guest %s has a worse tier than available %s"
					% [cid, str(guest["id"]), str(cand["id"])]))
				break
			if repeat and cand_tier <= tier and cand_nation != host_nation \
					and not guest_nations.has(cand_nation):
				found.append(_breach(FriendliesConstraints.ID_QUALITY,
					"%s repeats nation %s while %s is available"
					% [cid, nation, cand_nation]))
				break


static func _cups() -> Array:
	var out: Array = []
	for raw in FriendliesScopeQueries.friendly_ids():
		var cid := str(raw)
		var rules := Friendlies.rules(cid)
		var hosted := bool(rules.get("hosted", false))
		var tour := bool(rules.get("tour", false))
		if not hosted and not tour:
			continue
		var fixtures := FriendliesScopeQueries.comp_fixtures(cid)
		if fixtures.is_empty():
			continue
		var dates: Array = []
		var participants: Array = []
		for raw_fx in fixtures:
			var fx: Dictionary = raw_fx
			var date := str(fx.get("kickoff", ""))
			if not dates.has(date):
				dates.append(date)
			for key in ["home_club_id", "away_club_id"]:
				var club := str(fx.get(key, ""))
				if not participants.has(club):
					participants.append(club)
		dates.sort()
		var format := Friendlies.format(cid)
		var host := str(rules.get("host_club_id", ""))
		var guests: Array = []
		for raw_p in participants:
			if str(raw_p) != host:
				guests.append(raw_p)
		var icc := format == Friendlies.FORMAT_ICC
		out.append({"id": cid, "rules": rules, "fixtures": fixtures, "dates": dates,
			"host": host, "guests": guests, "games": 3 if icc else 2,
			"needed": 8 if icc else 3})
	return out


static func _busy_map(cups: Array) -> Dictionary:
	var dates: Array = []
	for raw in cups:
		for raw_date in (raw as Dictionary)["dates"]:
			var date := str(raw_date)
			if not dates.has(date):
				dates.append(date)
	var out := {}
	if dates.is_empty():
		return out
	for row in PLDatabase.select_in(
			"SELECT kickoff, home_club_id, away_club_id, competition_id FROM league_fixture WHERE",
			"kickoff", dates, ";"):
		var date := str(row["kickoff"])
		if not out.has(date):
			out[date] = {}
		var cell: Dictionary = out[date]
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row.get(key, ""))
			if not cell.has(club):
				cell[club] = {}
			var comp := str(row.get("competition_id", ""))
			(cell[club] as Dictionary)[comp] = true
	return out


static func _busy_elsewhere(busy: Dictionary, dates: Array, club: String,
		own_cid: String) -> bool:
	for raw_date in dates:
		var cell: Dictionary = busy.get(str(raw_date), {})
		var comps: Variant = cell.get(club)
		if comps is Dictionary:
			for raw_c in (comps as Dictionary).keys():
				if str(raw_c) != own_cid:
					return true
	return false


static func _demand_set() -> Dictionary:
	var out := {}
	for raw in FriendliesScopeQueries.active_leagues():
		out[str(raw)] = true
	return out


static func _club_nation(club: String, non_stub: Dictionary) -> String:
	if club == "":
		return ""
	var league := str(non_stub.get(club, ""))
	if league == "":
		return ""
	return LeagueTiers.country_of(league)


static func _breach(id: String, detail: String) -> Dictionary:
	return FriendliesConstraints.breach(id, detail)
