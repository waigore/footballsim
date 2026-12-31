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
	if not bound:
		out["blocks"].append({"k": "note",
			"text": "REAL DATA: %s" % str(meta.get("source", ""))})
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
			if save != null and save.status() == "complete":
				state = "COMPLETE"
			elif save != null and save.is_fast(comp_id):
				state = "FAST SIM"
			else:
				state = "FULL SIM"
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
		var position := int(row["position"])
		var played := int(row["played"])
		var won := int(row["won"])
		var drawn := int(row["drawn"])
		var lost := int(row["lost"])
		var gf := int(row["gf"])
		var ga := int(row["ga"])
		var points := int(row["points"])
		rows.append({
			"cells": [
				str(position), str(row["club_name"]), str(played), str(won), str(drawn),
				str(lost), str(gf), str(ga), str(points),
			],
			"sort_keys": [position, str(row["club_name"]), played, won, drawn, lost, gf, ga,
				points],
			"target": {"page": WikiModel.TEAM, "id": str(row["club_id"])},
			"accent": str(row.get("club_color", "")),
			"club_cell": 1,
		})
	out["blocks"].append({
		"k": "table", "table_id": "league.table",
		"cols": ["#", "CLUB", "P", "W", "D", "L", "GF", "GA", "PTS"],
		"col_ids": ["pos", "club", "played", "won", "drawn", "lost", "gf", "ga", "pts"],
		"sortable": [true, true, true, true, true, true, true, true, true],
		"sort_dirs": {"pos": "asc"},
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
		out["blocks"].append(_scorers_block(leaders))
		return
	out["blocks"].append({"k": "section", "text": "TOP SCORERS  ·  SNAPSHOT"})
	out["blocks"].append(_scorers_block(leader_rows(6, "goals", comp_id)))


static func _scorers_block(rows: Array) -> Dictionary:
	return {
		"k": "table", "table_id": "league.scorers",
		"cols": ["PLAYER", "CLUB", "APPS", "GOALS"],
		"col_ids": ["player", "club", "apps", "goals"],
		"sortable": [true, true, true, true],
		"widths": [0.36, 0.22, 0.20, 0.22], "text_cols": [0, 1],
		"rows": rows,
	}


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
			"sort_keys": [
				str(fx["kickoff"]), str(fx["home_name"]), null, str(fx["away_name"]),
			],
			"target": {"page": WikiModel.TEAM, "id": str(fx["home_club_id"])},
			"dates": {0: str(fx["kickoff"])}, "club_cell": 1,
		})
	if results.is_empty():
		out["blocks"].append({"k": "note", "text": "NO RESULTS YET  ·  PLAY A GAMEWEEK TO START THE RECORD"})
		return
	out["blocks"].append({
		"k": "table", "table_id": "league.results",
		"cols": ["DATE", "HOME", "", "AWAY"],
		"col_ids": ["date", "home", "", "away"],
		"sortable": [true, true, false, true],
		"widths": [0.16, 0.28, 0.22, 0.34], "text_cols": [0, 1, 3],
		"rows": results,
	})


static func leader_rows(limit: int, stat: String, competition_id: String = "") -> Array:
	var rows: Array = []
	for row in WikiModel.repo().leaders(limit, stat, competition_id):
		var matches := int(row["matches"])
		var value := int(row.get(stat, 0))
		rows.append({
			"cells": [str(row["name"]), str(row["club_name"]), str(matches), str(value)],
			"sort_keys": [str(row["name"]), str(row["club_name"]), matches, value],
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
