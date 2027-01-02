class_name FixtureScheduleIndex
extends RefCounted


const REPORT_STAGE := "TIE"


static func build(save: LeagueSave) -> Dictionary:
	var state := begin_build(save)
	while not step_build(state, -1):
		pass
	return state


static func begin_build(save: LeagueSave) -> Dictionary:
	var order := {}
	for i in range(save.actives.size()):
		order[str(save.actives[i])] = i
	return {"rows": {}, "on": {}, "order": order, "final": {}, "reserved": {},
		"pending": {}, "dirty": {}, "_last": {}, "_rowid": 0, "_fetched": false,
		"_save": save}


static func step_build(state: Dictionary, limit: int = 3000) -> bool:
	if bool(state.get("_built", false)):
		return true
	if not bool(state["_fetched"]):
		var count := fetch_page(state, limit)
		if limit > 0 and count >= limit:
			return false
		state["_fetched"] = true
		return false
	finalize_build(state)
	return true


static func fetch_page(state: Dictionary, limit: int) -> int:
	var sql := "SELECT rowid AS __rid, id, competition_id, matchday, kickoff, kickoff_time, "
	sql += "home_club_id, away_club_id, status, stage FROM league_fixture "
	sql += "WHERE status <> 'played' AND stage <> ? AND rowid > ? ORDER BY rowid"
	if limit > 0:
		sql += " LIMIT ?;"
		var fetched := PLDatabase.rows(sql, [REPORT_STAGE, int(state["_rowid"]), limit])
		_ingest(state, fetched)
		return fetched.size()
	var all := PLDatabase.rows(sql + ";", [REPORT_STAGE, int(state["_rowid"])])
	_ingest(state, all)
	return all.size()


static func _ingest(state: Dictionary, fetched: Array) -> void:
	var rows: Dictionary = state["rows"]
	var on: Dictionary = state["on"]
	var last: Dictionary = state["_last"]
	for row in fetched:
		var clean: Dictionary = row
		var rid := int(clean["__rid"])
		clean.erase("__rid")
		if rid > int(state["_rowid"]):
			state["_rowid"] = rid
		var id := str(clean["id"])
		rows[id] = clean
		_track_final(last, clean)
		var date := str(clean["kickoff"])
		if not on.has(date):
			on[date] = {}
		var cell: Dictionary = on[date]
		for club in [str(clean["home_club_id"]), str(clean["away_club_id"])]:
			if not cell.has(club):
				cell[club] = []
			(cell[club] as Array).append(id)


static func finalize_build(state: Dictionary) -> void:
	if bool(state.get("_built", false)):
		return
	state["_built"] = true
	var last: Dictionary = state["_last"]
	var final := {}
	for competition_id in last:
		final[str(competition_id)] = str((last[competition_id] as Dictionary)["date"])
	state["final"] = final
	var reserved: Dictionary = reservations(state["_save"])
	state["reserved"] = reserved
	var on: Dictionary = state["on"]
	var dirty := {}
	for date in on:
		var cell: Dictionary = on[date]
		for club in cell:
			var extra := 1 if (reserved.get(date, {}) as Dictionary).has(club) else 0
			if (cell[club] as Array).size() + extra > 1:
				_mark(dirty, str(date), str(club))
	state["dirty"] = dirty
	state.erase("_last")
	state.erase("_rowid")
	state.erase("_fetched")
	state.erase("_save")


static func reservations(save: LeagueSave) -> Dictionary:
	var out := {}
	for raw_id in LeagueCupActive.ids(save):
		var competition_id := str(raw_id)
		if LeagueCup.kind(competition_id) != "supercup":
			continue
		for row in LeagueCup.rounds(competition_id):
			var round_id := str((row as Dictionary).get("id", ""))
			var date := str((row as Dictionary).get("date", ""))
			if date == "" or LeagueCup.has_round(competition_id, round_id):
				continue
			var clubs := LeagueCup.entrants(competition_id, round_id)
			if clubs.size() < 2:
				continue
			if not out.has(date):
				out[date] = {}
			var cell: Dictionary = out[date]
			for club in clubs:
				cell[str(club)] = true
	return out


static func _extra(index: Dictionary, date: String, club: String) -> int:
	var reserved: Dictionary = index["reserved"].get(date, {})
	return 1 if reserved.has(club) else 0


static func collisions(index: Dictionary) -> Array:
	var out: Array = []
	var on: Dictionary = index["on"]
	for date in sorted_keys(on):
		var cell: Dictionary = on[date]
		for club in sorted_keys(cell):
			var ids: Array = (cell[club] as Array).duplicate()
			ids.sort_custom(func(a: String, b: String) -> bool:
				return sort_key(index, a) < sort_key(index, b)
			)
			if ids.size() + _extra(index, str(date), club) > 1:
				out.append({"date": str(date), "club": club, "ids": ids})
	return out


static func first(index: Dictionary, blocked: Dictionary) -> Dictionary:
	var dirty: Dictionary = index["dirty"]
	var on: Dictionary = index["on"]
	for date in sorted_keys(dirty):
		var cell: Dictionary = dirty[date]
		for club in sorted_keys(cell):
			if blocked.has("%s|%s" % [str(date), str(club)]):
				continue
			var ids: Array = (on.get(date, {}) as Dictionary).get(club, [])
			if ids.size() + _extra(index, str(date), str(club)) <= 1:
				_unmark(dirty, str(date), str(club))
				continue
			return {"date": str(date), "club": str(club), "ids": ids.duplicate()}
	return {}


static func _mark(dirty: Dictionary, date: String, club: String) -> void:
	if not dirty.has(date):
		dirty[date] = {}
	(dirty[date] as Dictionary)[club] = true


static func _unmark(dirty: Dictionary, date: String, club: String) -> void:
	var cell: Dictionary = dirty.get(date, {})
	cell.erase(club)
	if cell.is_empty():
		dirty.erase(date)


static func describe(index: Dictionary, hit: Dictionary) -> Dictionary:
	var club := str(hit["club"])
	var date := str(hit["date"])
	var reserved: Dictionary = index["reserved"].get(date, {})
	var fixed := 1 if reserved.has(club) else 0
	for raw_id in hit["ids"]:
		if str((index["rows"][str(raw_id)] as Dictionary).get("stage", "")) != "":
			fixed += 1
	return {
		"date": date, "club": club, "ids": (hit["ids"] as Array).duplicate(),
		"fixed": fixed >= 2,
	}


static func yielder(index: Dictionary, hit: Dictionary) -> String:
	var reserved: Dictionary = index["reserved"].get(str(hit["date"]), {})
	var fixed := 1 if reserved.has(str(hit["club"])) else 0
	var league: Array = []
	var staged: Array = []
	for raw_id in hit["ids"]:
		var row: Dictionary = index["rows"][str(raw_id)]
		if str(row.get("stage", "")) != "":
			fixed += 1
			staged.append(str(raw_id))
		else:
			league.append(str(raw_id))
	if fixed >= 2:
		if staged.is_empty():
			return ""
		staged.sort_custom(func(a: String, b: String) -> bool:
			return sort_key(index, a) < sort_key(index, b)
		)
		return str(staged[staged.size() - 1])
	if league.is_empty():
		return ""
	league.sort_custom(func(a: String, b: String) -> bool:
		return sort_key(index, a) < sort_key(index, b)
	)
	return str(league[0]) if fixed == 1 else str(league[1])


static func sort_key(index: Dictionary, fixture_id: String) -> Array:
	var row: Dictionary = index["rows"][fixture_id]
	var rank := int((index["order"] as Dictionary).get(str(row.get("competition_id", "")), 99))
	return [rank, int(row.get("matchday", 0)), fixture_id]


static func fallback_staged(index: Dictionary, hit: Dictionary, skip_id: String = "") -> Array:
	var ids: Array = []
	for raw_id in hit["ids"]:
		var fixture_id := str(raw_id)
		if fixture_id == skip_id:
			continue
		var row: Dictionary = index["rows"][fixture_id]
		if str(row.get("stage", "")) == "":
			continue
		ids.append(fixture_id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return sort_key(index, a) > sort_key(index, b)
	)
	return ids


static func floor_date(index: Dictionary, fixture_id: String) -> String:
	var row: Dictionary = index["rows"][fixture_id]
	var competition_id := str(row.get("competition_id", ""))
	var matchday := int(row.get("matchday", 0))
	var original := str(row.get("kickoff", ""))
	var last := ""
	for raw_id in index["rows"]:
		var other: Dictionary = index["rows"][raw_id]
		if str(other.get("competition_id", "")) != competition_id:
			continue
		var other_matchday := int(other.get("matchday", 0))
		if other_matchday > matchday:
			continue
		if other_matchday == matchday \
				and str(other.get("kickoff", "")) >= original:
			continue
		var kickoff := str(other.get("kickoff", ""))
		if kickoff > last:
			last = kickoff
	return last


static func final_date(index: Dictionary, save: LeagueSave, competition_id: String) -> String:
	var season_end := str(save.rules_for(competition_id).get("season_end", ""))
	if season_end != "":
		return season_end
	return str((index["final"] as Dictionary).get(competition_id, ""))


static func is_free(index: Dictionary, date: String, home: String, away: String) -> bool:
	var cell: Dictionary = index["on"].get(date, {})
	if cell.has(home) or cell.has(away):
		return false
	var reserved: Dictionary = index["reserved"].get(date, {})
	return not reserved.has(home) and not reserved.has(away)


static func move(index: Dictionary, fixture_id: String, target: String) -> void:
	var row: Dictionary = index["rows"][fixture_id]
	var old := str(row["kickoff"])
	release(index, fixture_id, old, row)
	row["kickoff"] = target
	occupy(index, target, str(row["home_club_id"]), str(row["away_club_id"]), fixture_id)
	(index["pending"] as Dictionary)[fixture_id] = target


static func flush(index: Dictionary) -> void:
	var pending: Dictionary = index["pending"]
	if pending.is_empty():
		return
	var binds: Array = []
	for fixture_id in pending:
		binds.append([str(pending[fixture_id]), str(fixture_id)])
	pending.clear()
	PLDatabase.update_many("UPDATE league_fixture SET kickoff = ? WHERE id = ?;", binds)


static func occupy(index: Dictionary, date: String, home: String, away: String,
		fixture_id: String = "") -> void:
	var on: Dictionary = index["on"]
	if not on.has(date):
		on[date] = {}
	var cell: Dictionary = on[date]
	for club in [home, away]:
		if not cell.has(club):
			cell[club] = []
		if fixture_id != "":
			(cell[club] as Array).append(fixture_id)
			if (cell[club] as Array).size() + _extra(index, date, str(club)) > 1:
				_mark(index["dirty"], date, str(club))


static func release(index: Dictionary, fixture_id: String, date: String,
		row: Dictionary) -> void:
	var on: Dictionary = index["on"]
	if not on.has(date):
		return
	var cell: Dictionary = on[date]
	for club in [str(row["home_club_id"]), str(row["away_club_id"])]:
		if not cell.has(club):
			continue
		var ids: Array = cell[club]
		ids.erase(fixture_id)
		if ids.size() + _extra(index, date, club) <= 1:
			_unmark(index["dirty"], date, str(club))
		if ids.is_empty():
			cell.erase(club)
	if cell.is_empty():
		on.erase(date)


static func sorted_keys(cell: Dictionary) -> Array:
	var out: Array = []
	for key in cell.keys():
		out.append(str(key))
	out.sort()
	return out


static func _track_final(last: Dictionary, row: Dictionary) -> void:
	var competition_id := str(row.get("competition_id", ""))
	var matchday := int(row.get("matchday", 0))
	var date := str(row.get("kickoff", ""))
	if not last.has(competition_id):
		last[competition_id] = {"matchday": matchday, "date": date}
		return
	var marks: Dictionary = last[competition_id]
	if matchday > int(marks["matchday"]) \
			or (matchday == int(marks["matchday"]) and date > str(marks["date"])):
		marks["matchday"] = matchday
		marks["date"] = date
