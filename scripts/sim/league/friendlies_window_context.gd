class_name FriendliesWindowContext
extends RefCounted


const FIXTURE_CHUNK := 800


static func step(state: Dictionary) -> void:
	var stage := str(state.get("ctx_stage", "clubs"))
	if stage == "clubs":
		_clubs(state)
		return
	if stage == "fixtures":
		_fixtures(state)
		return
	if stage == "reserved":
		_reserved(state)
		return
	_finish(state)


static func _clubs(state: Dictionary) -> void:
	var clubs: Array = state["clubs"]
	var club_by := {}
	var club_windows := {}
	var ties := {}
	var min_start := ""
	var max_end := ""
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club["id"])
		club_by[cid] = club
		var ws := str(club.get("window_start", ""))
		var we := str(club.get("window_end", ""))
		club_windows[cid] = {"start": ws, "end": we}
		ties[cid] = 0
		if min_start == "" or ws < min_start:
			min_start = ws
		if max_end == "" or we > max_end:
			max_end = we
	var supercups := {}
	for row in PLRepository.shared().competitions():
		var cid2 := str((row as Dictionary).get("id", ""))
		if LeagueCup.kind(cid2) == "supercup":
			supercups[cid2] = true
	state["ctx_partial"] = {"club_by": club_by, "club_windows": club_windows,
		"ties": ties, "min_start": min_start, "max_end": max_end, "supercups": supercups}
	state["ctx_occupied"] = {}
	state["ctx_blocked"] = {}
	state["fixture_last_id"] = ""
	state["ctx_stage"] = "fixtures"


static func _fixtures(state: Dictionary) -> void:
	var partial: Dictionary = state["ctx_partial"]
	var occupied: Dictionary = state["ctx_occupied"]
	var blocked: Dictionary = state["ctx_blocked"]
	var supercups: Dictionary = partial["supercups"]
	var last_id := str(state["fixture_last_id"])
	var rows := PLDatabase.rows(
		"SELECT id, kickoff, home_club_id, away_club_id, competition_id FROM league_fixture "
		+ "WHERE status <> 'played' AND stage <> ? AND id > ? ORDER BY id LIMIT ?;",
		[TieReports.STAGE, last_id, FIXTURE_CHUNK])
	for row in rows:
		var date := str(row["kickoff"])
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		cell[str(row["home_club_id"])] = true
		cell[str(row["away_club_id"])] = true
		if supercups.has(str(row.get("competition_id", ""))):
			blocked[date] = true
		last_id = str(row["id"])
	state["fixture_last_id"] = last_id
	if rows.size() < FIXTURE_CHUNK:
		state["ctx_stage"] = "reserved"


static func _reserved(state: Dictionary) -> void:
	var occupied: Dictionary = state["ctx_occupied"]
	var blocked: Dictionary = state["ctx_blocked"]
	var reserved := FixtureScheduleIndex.reservations(state["save"])
	for raw_date in reserved.keys():
		var date := str(raw_date)
		blocked[date] = true
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		for club in (reserved[date] as Dictionary).keys():
			cell[str(club)] = true
	state["ctx_stage"] = "venues"


static func _finish(state: Dictionary) -> void:
	var clubs: Array = state["clubs"]
	var venues: Array = []
	var all_venues: Array = []
	for raw in clubs:
		var stadium := str((raw as Dictionary).get("stadium", ""))
		if stadium != "" and not all_venues.has(stadium):
			all_venues.append(stadium)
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
			var venue := str((entry as Dictionary).get("venue", ""))
			if venue != "" and not venues.has(venue):
				venues.append(venue)
	venues.sort()
	for venue in venues:
		if not all_venues.has(venue):
			all_venues.append(venue)
	all_venues.sort()
	var partial: Dictionary = state["ctx_partial"]
	state["ctx"] = {"season": state["season"], "season_index": int(state["season_index"]),
		"seed": int(state["seed"]), "clubs": clubs, "club_by": partial["club_by"],
		"club_windows": partial["club_windows"], "ties": partial["ties"],
		"demand_clubs": state.get("demand_clubs", clubs),
		"demand_ids": state.get("demand_ids", {}),
		"occupied": state["ctx_occupied"], "blocked": state["ctx_blocked"], "dates": [],
		"venues": venues, "all_venues": all_venues, "day_counts": {},
		"start": partial["min_start"], "end": partial["max_end"],
		"windows": state["windows"], "top_ids": state["tops"],
		"top_cycles": state["top_cycles"], "tour_cycle": state["t_cycle"],
		"tour_anchor": state["anchor"], "tours_on": state["tours_on"],
		"cycle": state["cycle"]}
	state["phase"] = "clear"
