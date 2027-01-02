class_name FixtureInstallReconcile
extends RefCounted


const MIDWEEK := [2, 3, 4]
const MAX_SEARCH_DAYS := 400


static func installed_conflicts(save: LeagueSave, fixtures: Array) -> bool:
	if save == null or fixtures.is_empty():
		return false
	var dates: Dictionary = {}
	var counts: Dictionary = {}
	var ids: Array = []
	for raw in fixtures:
		var row: Dictionary = raw
		var date := str(row.get("kickoff", ""))
		var fixture_id := str(row.get("id", ""))
		if date == "" or fixture_id == "":
			continue
		dates[date] = true
		ids.append(fixture_id)
		for column in ["home_club_id", "away_club_id"]:
			var club := str(row.get(column, ""))
			if club == "":
				continue
			var cell := "%s|%s" % [date, club]
			counts[cell] = int(counts.get(cell, 0)) + 1
			if int(counts[cell]) > 1:
				return true
	if dates.is_empty():
		return false
	var date_list: Array = dates.keys()
	var binds: Array = date_list.duplicate()
	var sql := ("SELECT id, kickoff, home_club_id, away_club_id FROM league_fixture "
		+ "WHERE status <> 'played' AND stage = '' AND kickoff IN ("
		+ ConstraintCommon.marks(date_list.size()) + ")")
	if not ids.is_empty():
		sql += " AND id NOT IN (" + ConstraintCommon.marks(ids.size()) + ")"
		binds.append_array(ids)
	for row in PLDatabase.rows(sql + ";", binds):
		var record: Dictionary = row
		var date := str(record.get("kickoff", ""))
		for column in ["home_club_id", "away_club_id"]:
			var club := str(record.get(column, ""))
			if club == "":
				continue
			var cell := "%s|%s" % [date, club]
			counts[cell] = int(counts.get(cell, 0)) + 1
			if int(counts[cell]) > 1:
				return true
	var reserved := FixtureScheduleIndex.reservations(save)
	for raw_date in date_list:
		var date := str(raw_date)
		var cell_reserved: Dictionary = reserved.get(date, {})
		for raw_club in cell_reserved.keys():
			if int(counts.get("%s|%s" % [date, str(raw_club)], 0)) > 0:
				return true
	return false


static func reconcile_installed(save: LeagueSave, fixtures: Array) -> void:
	if PLDatabase.defer_schedule or save == null or fixtures.is_empty():
		return
	var reserved: Dictionary = FixtureScheduleIndex.reservations(save)
	var clauses: Array = []
	var binds: Array = []
	for raw in fixtures:
		var fx: Dictionary = raw
		var date := str(fx.get("kickoff", ""))
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		if date == "" or home == "" or away == "":
			continue
		clauses.append("(kickoff = ? AND (home_club_id IN (?, ?) OR away_club_id IN (?, ?)))")
		binds.append_array([date, home, away, home, away])
	if clauses.is_empty():
		return
	var updates: Array = []
	for raw in PLDatabase.rows(
			"SELECT id, competition_id, kickoff, home_club_id, away_club_id "
			+ "FROM league_fixture WHERE status <> 'played' AND stage = '' AND ("
			+ " OR ".join(clauses) + ");", binds):
		var row: Dictionary = raw
		var target := _free_installed_date(save, str(row.get("competition_id", "")),
			str(row.get("kickoff", "")), str(row.get("home_club_id", "")),
			str(row.get("away_club_id", "")), reserved)
		if target == "":
			continue
		updates.append([target, str(row.get("id", ""))])
	if not updates.is_empty():
		if PLDatabase.update_many(
				"UPDATE league_fixture SET kickoff = ? WHERE id = ?;", updates):
			PLRepository.shared().invalidate()
	LeagueInterest.resync()


static func _free_installed_date(save: LeagueSave, competition_id: String, after: String,
		home: String, away: String, reserved: Dictionary) -> String:
	var rules := save.rules_for(competition_id)
	var final := str(rules.get("season_end", ""))
	if final == "":
		return ""
	var gap := FixtureBreak.window(rules)
	var lower := FixtureCalendar.add_days(after, 1)
	if lower > final:
		return ""
	var last_day := FixtureCalendar.days_from(final)
	for midweek_only in [true, false]:
		var day := FixtureCalendar.days_from(lower)
		var seen := 0
		while day <= last_day and seen < MAX_SEARCH_DAYS:
			seen += 1
			var date := FixtureCalendar.date_from(day)
			var weekday := FixtureCalendar.weekday_of(day)
			day += 1
			if FixtureBreak.covers(gap, date):
				continue
			if midweek_only and not MIDWEEK.has(weekday):
				continue
			if _installed_date_taken(reserved, date, home, away):
				continue
			return date
	return ""


static func _installed_date_taken(reserved: Dictionary, date: String, home: String,
		away: String) -> bool:
	var held: Dictionary = reserved.get(date, {})
	if held.has(home) or held.has(away):
		return true
	return not PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE status <> 'played' AND kickoff = ? "
		+ "AND (home_club_id IN (?, ?) OR away_club_id IN (?, ?)) LIMIT 1;",
		[date, home, away, home, away]).is_empty()
