class_name WikiLeague
extends RefCounted


static func page(competition_id: String = "") -> Dictionary:
	var comp := PLCompetitions.one(
		competition_id if competition_id != "" else PLCompetitions.default_id())
	var comp_id := str(comp.get("id", ""))
	var meta := WikiModel.repo().meta()
	var bound := LeagueLedger.bound()
	var active := bound and PLCompetitions.season_owns(comp_id)
	var out := _page_shell(comp, comp_id, meta, bound, active)
	out["blocks"].append(WikiCompetitions.index(comp_id))
	_append_table(out, comp_id, bound, active)
	out["blocks"].append_array(WikiFinalsHonours.league_blocks(comp_id))
	_append_leaders(out, comp_id, bound, active)
	out["blocks"].append({"k": "section", "text": "CLUB INDEX"})
	out["blocks"].append({"k": "chips", "items": club_chips(comp_id)})
	_append_results(out, comp_id, bound, active)
	if not bound and comp_id == PLCompetitions.default_id():
		out["blocks"].append_array(WikiLedger.league_blocks(comp_id))
	var note := "SELECTED BY CLUB OR PLAYER  ·  ESC OR BACK RETURNS"
	if not bound:
		note += "  ·  REAL DATA: %s" % str(meta.get("source", ""))
	out["blocks"].append({"k": "note", "text": note})
	return out


static func _page_shell(comp: Dictionary, comp_id: String, meta: Dictionary,
		bound: bool = false, active: bool = false) -> Dictionary:
	var season := _season_label(comp, comp_id, meta)
	var name := str(comp.get("name", meta.get("league_name", "Premier League")))
	var subtitle := "%d CLUBS  ·  SNAPSHOT " % int(comp.get("clubs", 0))
	var snapshot := str(meta.get("snapshot_date", ""))
	if bound:
		var state := "NOT IN THIS SAVE"
		if active:
			var save := LeagueSave.current
			state = "COMPLETE" if save != null and save.status() == "complete" else "IN PLAY"
		subtitle = "%d CLUBS  ·  %s" % [int(comp.get("clubs", 0)), state]
		snapshot = ""
	return {
		"page": WikiModel.LEAGUE,
		"id": comp_id,
		"title": name.to_upper(),
		"eyebrow": "%s  ·  %s" % [str(comp.get("short_name", name)).to_upper(), season],
		"subtitle": subtitle,
		"snapshot": snapshot,
		"accent": Color("#f7c948"),
		"palette": WikiClubPalette.neutral(),
		"blocks": [],
	}


static func _season_label(comp: Dictionary, comp_id: String, meta: Dictionary) -> String:
	var cycle := SeasonHemisphere.of(comp_id)
	if cycle != SeasonHemisphere.NORWAY and cycle != SeasonHemisphere.SWEDEN:
		return str(comp.get("season_label", meta.get("season_label", "")))
	if LeagueSave.current != null:
		return SeasonHemisphere.label(LeagueSave.current, cycle)
	return str(LeagueRules.read(comp_id).get("season_start", "")).left(4)


static func _append_table(out: Dictionary, comp_id: String, bound: bool = false,
		active: bool = false) -> void:
	out["blocks"].append({"k": "section", "text": "LEAGUE TABLE"})
	if bound and not active:
		out["blocks"].append({"k": "note", "text": "NOT SIMULATED IN THIS SAVE"})
		return
	var rows: Array = []
	for row in WikiModel.repo().table(comp_id):
		rows.append({
			"cells": [
				str(int(row["position"])), str(row["club_name"]),
				str(int(row["played"])), str(int(row["won"])), str(int(row["drawn"])),
				str(int(row["lost"])), str(int(row["gf"])), str(int(row["ga"])),
				str(int(row["points"])),
			],
			"target": {"page": WikiModel.TEAM, "id": str(row["club_id"])},
			"accent": str(row.get("club_color", "")),
			"club_cell": 1,
		})
	out["blocks"].append({
		"k": "table",
		"cols": ["#", "CLUB", "P", "W", "D", "L", "GF", "GA", "PTS"],
		"widths": [0.04, 0.30, 0.09, 0.09, 0.09, 0.09, 0.10, 0.10, 0.10],
		"text_cols": [1],
		"rows": rows,
	})


static func _append_leaders(out: Dictionary, comp_id: String, bound: bool = false,
		active: bool = false) -> void:
	if bound:
		out["blocks"].append({"k": "section", "text": "TOP SCORERS"})
		if not active:
			out["blocks"].append({"k": "note", "text": "NOT SIMULATED IN THIS SAVE"})
			return
		var leaders := leader_rows(6, "goals", comp_id)
		if leaders.is_empty():
			out["blocks"].append({"k": "note",
				"text": "NO SCORERS YET  ·  PLAY A GAMEWEEK TO START THE RECORD"})
			return
		out["blocks"].append({
			"k": "table", "cols": ["PLAYER", "CLUB", "APPS", "GOALS"],
			"widths": [0.36, 0.22, 0.20, 0.22], "text_cols": [0, 1],
			"rows": leaders,
		})
		return
	out["blocks"].append({"k": "section", "text": "TOP SCORERS  ·  SNAPSHOT"})
	out["blocks"].append({
		"k": "table", "cols": ["PLAYER", "CLUB", "APPS", "GOALS"],
		"widths": [0.36, 0.22, 0.20, 0.22], "text_cols": [0, 1],
		"rows": leader_rows(6, "goals", comp_id),
	})


static func _append_results(out: Dictionary, comp_id: String, bound: bool = false,
		active: bool = false) -> void:
	out["blocks"].append({"k": "section", "text": "LATEST RESULTS" if bound \
		else "LATEST RESULTS  ·  SNAPSHOT"})
	if bound and not active:
		out["blocks"].append({"k": "note", "text": "NOT SIMULATED IN THIS SAVE"})
		return
	var results: Array = []
	for fx in WikiModel.repo().fixtures("", 10, comp_id):
		results.append({
			"cells": [
				FixtureCalendar.day_label(str(fx["kickoff"])), str(fx["home_name"]),
				"%d – %d" % [int(fx["home_goals"]), int(fx["away_goals"])], str(fx["away_name"]),
			],
			"target": {"page": WikiModel.TEAM, "id": str(fx["home_club_id"])},
			"dates": {0: str(fx["kickoff"])}, "club_cell": 1,
		})
	if results.is_empty():
		out["blocks"].append({"k": "note", "text": "NO RESULTS YET  ·  PLAY A GAMEWEEK TO START THE RECORD"})
		return
	out["blocks"].append({
		"k": "table", "cols": ["DATE", "HOME", "", "AWAY"],
		"widths": [0.16, 0.28, 0.22, 0.34], "text_cols": [0, 1, 3],
		"rows": results,
	})


static func leader_rows(limit: int, stat: String, competition_id: String = "") -> Array:
	var rows: Array = []
	for row in WikiModel.repo().leaders(limit, stat, competition_id):
		rows.append({
			"cells": [
				str(row["name"]), str(row["club_name"]), str(int(row["matches"])),
				str(int(row["goals"] if stat == "goals" else row["assists"])),
			],
			"target": {"page": WikiModel.PLAYER, "id": str(row["player_id"])},
		})
	return rows


static func club_chips(competition_id: String = "") -> Array:
	var items: Array = []
	for id in WikiModel.repo().club_ids(competition_id):
		var club := WikiModel.repo().club(id)
		items.append({
			"text": str(club.get("abbr", id)),
			"target": {"page": WikiModel.TEAM, "id": str(id)},
			"accent": WikiModel.hex(club.get("color", Color.WHITE)),
		})
	return items
