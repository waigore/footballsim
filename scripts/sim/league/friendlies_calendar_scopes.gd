class_name FriendliesCalendarScopes
extends RefCounted


static func _breach(id: String, detail: String) -> Dictionary:
	return FriendliesConstraints.breach(id, detail)


static func _modern_alignment() -> bool:
	if PLDatabase.get_db() == null or not PLDatabase.table_exists("save_meta"):
		return false
	var row := PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'season_alignment' LIMIT 1;")
	if row.is_empty():
		return false
	var raw := str(row.get("value", ""))
	return raw != "" and raw != "{}" and raw != "[]"


static func modern_windows() -> Variant:
	if PLDatabase.get_db() == null or not PLDatabase.table_exists("save_meta"):
		return null
	var row := PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'friendly_windows' LIMIT 1;")
	if not row.is_empty():
		var parsed: Variant = JSON.parse_string(str(row.get("value", "")))
		if parsed is Dictionary:
			return parsed
	if _modern_alignment():
		return {}
	return null


static func window_contains(win: Dictionary, date: String) -> bool:
	if win.is_empty():
		return false
	var start := str(win.get("start", ""))
	var end := str(win.get("end", ""))
	return start != "" and end != "" and start <= end and date >= start and date <= end


static func club_leagues() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club;"):
		out[str(row["id"])] = str(row["competition_id"])
	return out


static func opening_date() -> String:
	if PLDatabase.get_db() == null or not PLDatabase.table_exists("save_meta"):
		return ""
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'opening_date';")
	if not row.is_empty() and str(row.get("value", "")) != "":
		return str(row["value"])
	var start := PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'season_start_epoch';")
	if not start.is_empty() and SeasonStart.valid(str(start.get("value", ""))):
		return SeasonStart.epoch(str(start["value"]))
	return ""


static func tour_cycle() -> String:
	if PLDatabase.get_db() != null and PLDatabase.table_exists("save_meta"):
		var stored := PLDatabase.row(
			"SELECT value FROM save_meta WHERE key = 'friendly_tour_cycle' LIMIT 1;")
		if not stored.is_empty():
			var cycle := str(stored.get("value", ""))
			if SeasonHemisphere.CYCLES.has(cycle):
				return cycle
	for cid in FriendliesScopeQueries.active_leagues():
		if SeasonHemisphere.of(str(cid)) == SeasonHemisphere.EUROPE:
			return SeasonHemisphere.EUROPE
	var windows: Variant = modern_windows()
	if not windows is Dictionary:
		return ""
	var best := ""
	var best_mw1 := ""
	for cid in FriendliesScopeQueries.active_leagues():
		var league := str(cid)
		if LeagueTiers.tier_of(league) != 0:
			continue
		var win: Dictionary = (windows as Dictionary).get(league, {})
		if win.is_empty() or str(win.get("start", "")) > str(win.get("end", "")):
			continue
		var mw1 := str(win.get("mw1", ""))
		if best == "" or mw1 < best_mw1:
			best = league
			best_mw1 = mw1
	return SeasonHemisphere.of(best) if best != "" else ""


static func pairing() -> Array:
	var found: Array = []
	var oneoffs: Array = []
	for cid in FriendliesScopeQueries.friendly_ids():
		if Friendlies.format(str(cid)) == Friendlies.FORMAT_ONEOFF:
			oneoffs.append_array(FriendliesScopeQueries.comp_fixtures(str(cid)))
	var nations := {}
	for cid in FriendliesScopeQueries.active_leagues():
		var country := LeagueTiers.country_of(str(cid))
		if country != "":
			nations[country] = true
	var clubs := club_leagues()
	var modern: Variant = modern_windows()
	var windows: Dictionary = modern if modern is Dictionary else {}
	for raw in oneoffs:
		var fx: Dictionary = raw
		if str(fx.get("venue", "")) == "":
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s has no neutral venue" % str(fx["id"])))
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		var date := str(fx.get("kickoff", ""))
		if modern is Dictionary:
			var home_league := str(clubs.get(home, ""))
			var away_league := str(clubs.get(away, ""))
			if not window_contains(windows.get(home_league, {}), date) \
					or not window_contains(windows.get(away_league, {}), date):
				found.append(_breach(FriendliesConstraints.ID_PAIRING,
					"%s paired two clubs without overlapping windows" % str(fx["id"])))
	if oneoffs.is_empty():
		return found
	var multi := nations.size() > 1
	var cross := false
	for raw in oneoffs:
		var fx: Dictionary = raw
		var hn := LeagueTiers.country_of(
			str(clubs.get(str(fx.get("home_club_id", "")), "")))
		var an := LeagueTiers.country_of(
			str(clubs.get(str(fx.get("away_club_id", "")), "")))
		if hn != "" and an != "" and hn != an:
			cross = true
		if not multi and hn != "" and an != "" and hn != an:
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s paired two nations in a single-nation save" % str(fx["id"])))
	if modern is Dictionary:
		var overlap := false
		var nations_dates: Array = []
		var demand := {}
		for cid in FriendliesScopeQueries.active_leagues():
			demand[str(cid)] = true
		for league in windows.keys():
			if demand.has(str(league)):
				var nation := LeagueTiers.country_of(str(league))
				var win: Dictionary = windows[league]
				if nation == "" or str(win.get("start", "")) > str(win.get("end", "")):
					continue
				nations_dates.append([nation, str(win["start"]), str(win["end"])])
		for i in range(nations_dates.size()):
			for j in range(i + 1, nations_dates.size()):
				var a: Array = nations_dates[i]
				var b: Array = nations_dates[j]
				if str(a[0]) != str(b[0]) and str(a[1]) <= str(b[2]) \
						and str(b[1]) <= str(a[2]):
					overlap = true
		if overlap and not cross:
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"no one-off friendly paired across overlapping nations"))
		return found
	if multi and not cross:
		found.append(_breach(FriendliesConstraints.ID_PAIRING,
			"no one-off friendly paired across nations"))
	return found


static func no_clash() -> Array:
	var found: Array = []
	var supercup := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT f.kickoff, f.competition_id FROM league_fixture f "
			+ "WHERE f.status <> 'played' AND f.stage <> ?;", [TieReports.STAGE]):
		if LeagueCup.kind(str(row.get("competition_id", ""))) == "supercup":
			supercup[str(row["kickoff"])] = true
	var first_league := {}
	for row in PLDatabase.rows(
			"SELECT kickoff, home_club_id, away_club_id, competition_id FROM league_fixture "
			+ "WHERE stage <> ?;", [TieReports.STAGE]):
		var cid := str(row.get("competition_id", ""))
		if Friendlies.is_friendly(cid) or LeagueCup.kind(cid) != "league":
			continue
		var date := str(row["kickoff"])
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row.get(key, ""))
			if not first_league.has(club) or date < str(first_league[club]):
				first_league[club] = date
	var modern: Variant = modern_windows()
	var windows: Dictionary = modern if modern is Dictionary else {}
	var clubs := club_leagues()
	var epoch := opening_date()
	for raw in FriendliesScopeQueries.friendly_fixtures():
		var fx: Dictionary = raw
		var date := str(fx.get("kickoff", ""))
		if supercup.has(date):
			found.append(_breach(FriendliesConstraints.ID_CLASH,
				"%s clashes with a supercup date %s" % [str(fx["id"]), date]))
		if modern is Dictionary and epoch != "" and date < epoch:
			found.append(_breach(FriendliesConstraints.ID_CLASH,
				"%s is dated before the epoch %s" % [str(fx["id"]), epoch]))
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			if first_league.has(club) and date >= str(first_league[club]):
				found.append(_breach(FriendliesConstraints.ID_CLASH,
					"%s is not before matchweek one for %s" % [str(fx["id"]), club]))
			if modern is Dictionary:
				var league := str(clubs.get(club, ""))
				if not window_contains(windows.get(league, {}), date):
					found.append(_breach(FriendliesConstraints.ID_CLASH,
						"%s is outside the pre-season window for %s" % [str(fx["id"]), club]))
	return found


static func coverage() -> Array:
	var found: Array = []
	var hosted := {}
	var tours := {}
	for cid in FriendliesScopeQueries.friendly_ids():
		var rules := Friendlies.rules(str(cid))
		if bool(rules.get("hosted", false)):
			hosted[str(rules.get("country", ""))] = true
		if bool(rules.get("tour", false)):
			var shape := str(rules.get("format", ""))
			tours[shape] = int(tours.get(shape, 0)) + 1
	var modern: Variant = modern_windows()
	var windows: Dictionary = modern if modern is Dictionary else {}
	if modern is Dictionary:
		for cid in FriendliesScopeQueries.active_leagues():
			var league := str(cid)
			if LeagueTiers.tier_of(league) != 0:
				continue
			var win: Dictionary = windows.get(league, {})
			if win.is_empty() or str(win.get("start", "")) > str(win.get("end", "")):
				continue
			var country := LeagueTiers.country_of(league)
			if country != "" and not hosted.has(country):
				found.append(_breach(FriendliesConstraints.ID_COVER,
					"%s has no hosted friendly cup" % country))
			if country != "":
				var hcid := Friendlies.HOSTED_PREFIX + league
				for raw in FriendliesScopeQueries.comp_fixtures(hcid):
					var fx: Dictionary = raw
					var date := str(fx.get("kickoff", ""))
					if not window_contains(win, date):
						found.append(_breach(FriendliesConstraints.ID_COVER,
							"%s is outside the %s top-flight window" % [str(fx["id"]), country]))
		var tour_cycle := tour_cycle()
		var tours_open := false
		for league in windows.keys():
			if SeasonHemisphere.of(str(league)) == tour_cycle:
				var w: Dictionary = windows[league]
				if str(w.get("start", "")) <= str(w.get("end", "")):
					tours_open = true
		for shape in [Friendlies.FORMAT_AUDI, Friendlies.FORMAT_EMIRATES, Friendlies.FORMAT_ICC]:
			var want := 1 if tours_open else 0
			if int(tours.get(shape, 0)) != want:
				found.append(_breach(FriendliesConstraints.ID_COVER,
					"%d %s tour cups, not %d" % [int(tours.get(shape, 0)), shape, want]))
		return found
	for cid in FriendliesScopeQueries.active_leagues():
		if LeagueTiers.tier_of(str(cid)) != 0:
			continue
		var country := LeagueTiers.country_of(str(cid))
		if country != "" and not hosted.has(country):
			found.append(_breach(FriendliesConstraints.ID_COVER,
				"%s has no hosted friendly cup" % country))
	for shape in [Friendlies.FORMAT_AUDI, Friendlies.FORMAT_EMIRATES, Friendlies.FORMAT_ICC]:
		if int(tours.get(shape, 0)) != 1:
			found.append(_breach(FriendliesConstraints.ID_COVER,
				"%d %s tour cups, not one" % [int(tours.get(shape, 0)), shape]))
	if tours.size() > 3:
		found.append(_breach(FriendliesConstraints.ID_COVER,
			"found %d tour cup styles, not three" % tours.size()))
	return found
