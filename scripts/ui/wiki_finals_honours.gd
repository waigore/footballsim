class_name WikiFinalsHonours
extends RefCounted


static func league_blocks(competition_id: String) -> Array:
	var rows: Array = []
	for record in _records(competition_id):
		var premiers := str((record as Dictionary).get("premiers", ""))
		var champions := str((record as Dictionary).get("champions", ""))
		rows.append({
			"cells": ["SEASON %d" % (int((record as Dictionary)["season_index"]) + 1),
				LeagueTie.club_name(premiers), LeagueTie.club_name(champions)],
			"target": {"page": WikiModel.TEAM, "id": champions},
			"club_cell": 2,
		})
	if rows.is_empty():
		return []
	rows.reverse()
	return [{"k": "section", "text": "PREMIERS AND CHAMPIONS"},
		{"k": "table", "cols": ["SEASON", "PREMIERS · LADDER 1ST", "CHAMPIONS · GRAND FINAL"],
			"widths": [0.20, 0.40, 0.40], "text_cols": [0, 1, 2], "rows": rows}]


static func club_blocks(club_id: String, competition_id: String) -> Array:
	var premiers := 0
	var champions := 0
	for record in _records(competition_id):
		if str((record as Dictionary).get("premiers", "")) == club_id:
			premiers += 1
		if str((record as Dictionary).get("champions", "")) == club_id:
			champions += 1
	if premiers + champions == 0:
		return []
	return [{"k": "section", "text": "HONOURS"},
		{"k": "kv", "items": [["PREMIERS", str(premiers), true], ["CHAMPIONS", str(champions), true]]}]


static func _records(competition_id: String) -> Array:
	if LeagueSave.current == null or not LeagueFinalsRules.has_finals(competition_id):
		return []
	return LeagueFinalsSeries.honours(LeagueSave.current, competition_id)
