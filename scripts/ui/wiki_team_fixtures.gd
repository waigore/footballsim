class_name WikiTeamFixtures
extends RefCounted


static func append_results(out: Dictionary, club_id: String) -> void:
	var bound := LeagueLedger.bound()
	var active := bound and PLCompetitions.season_owns(PLRepository.competition_of(club_id))
	out["blocks"].append({"k": "section", "text": "RESULTS" if bound \
		else "RESULTS  ·  SNAPSHOT"})
	if bound and not active:
		out["blocks"].append({"k": "note", "text": "NOT SIMULATED IN THIS SAVE"})
		return
	var results: Array = []
	for fx in WikiModel.repo().fixtures(club_id, 8):
		var fixture_text := "%s %d – %d %s" % [str(fx["home_name"]), int(fx["home_goals"]),
			int(fx["away_goals"]), str(fx["away_name"])]
		results.append({
			"cells": [FixtureCalendar.day_label(str(fx["kickoff"])), fixture_text],
			"sort_keys": [str(fx["kickoff"]), fixture_text],
			"target": {"page": WikiModel.TEAM, "id": str(fx["away_club_id"] if str(fx["home_club_id"]) == club_id else fx["home_club_id"])},
			"dates": {0: str(fx["kickoff"])},
		})
	if results.is_empty():
		out["blocks"].append({"k": "note", "text": "NO RESULTS YET  ·  PLAY A GAMEWEEK TO START THE RECORD"})
	else:
		out["blocks"].append({
			"k": "table", "table_id": "team.results", "cols": ["DATE", "FIXTURE"],
			"col_ids": ["date", "fixture"], "sortable": [true, true],
			"widths": [0.16, 0.84], "text_cols": [0, 1],
			"rows": results,
		})


static func append_upcoming(out: Dictionary, club_id: String) -> void:
	var bound := LeagueLedger.bound()
	var active := bound and PLCompetitions.season_owns(PLRepository.competition_of(club_id))
	out["blocks"].append({"k": "section", "text": "NEXT FIXTURES" if bound \
		else "NEXT FIXTURES  ·  SNAPSHOT"})
	if bound and not active:
		out["blocks"].append({"k": "note", "text": "NOT SIMULATED IN THIS SAVE"})
		return
	var with_gw := WikiModel.repo().season_active()
	var next: Array = []
	for fx in WikiModel.repo().upcoming(club_id, 6):
		var opponent := str(fx["away_club_id"] if str(fx["home_club_id"]) == club_id else fx["home_club_id"])
		var fixture_text := "%s v %s" % [str(fx["home_name"]), str(fx["away_name"])]
		var cells := [FixtureCalendar.day_label(str(fx["kickoff"]))]
		var keys: Array = [str(fx["kickoff"])]
		if with_gw:
			cells.append("GW %d" % int(fx["matchday"]))
			keys.append(int(fx["matchday"]))
		cells.append(fixture_text)
		keys.append(fixture_text)
		next.append({
			"cells": cells,
			"sort_keys": keys,
			"target": {"page": WikiModel.TEAM, "id": opponent},
			"dates": {0: str(fx["kickoff"])},
		})
	if next.is_empty():
		var done := "NO FIXTURES LEFT  ·  THE SEASON IS COMPLETE" if bound \
			else "NO FIXTURES LEFT  ·  THE SNAPSHOT ENDS HERE"
		out["blocks"].append({"k": "note", "text": done})
	elif with_gw:
		out["blocks"].append({
			"k": "table", "table_id": "team.fixtures", "cols": ["DATE", "GW", "FIXTURE"],
			"col_ids": ["date", "gw", "fixture"], "sortable": [true, true, true],
			"sort_dirs": {"date": "asc", "gw": "asc"},
			"widths": [0.20, 0.14, 0.66], "text_cols": [0, 1, 2],
			"rows": next,
		})
	else:
		out["blocks"].append({
			"k": "table", "table_id": "team.fixtures", "cols": ["DATE", "FIXTURE"],
			"col_ids": ["date", "fixture"], "sortable": [true, true],
			"sort_dirs": {"date": "asc"},
			"widths": [0.20, 0.80], "text_cols": [0, 1],
			"rows": next,
		})
