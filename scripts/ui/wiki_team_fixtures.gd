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
		results.append({
			"cells": [
				FixtureCalendar.day_label(str(fx["kickoff"])),
				"%s %d – %d %s" % [str(fx["home_name"]), int(fx["home_goals"]), int(fx["away_goals"]), str(fx["away_name"])],
			],
			"target": {"page": WikiModel.TEAM, "id": str(fx["away_club_id"] if str(fx["home_club_id"]) == club_id else fx["home_club_id"])},
			"dates": {0: str(fx["kickoff"])},
		})
	if results.is_empty():
		out["blocks"].append({"k": "note", "text": "NO RESULTS YET  ·  PLAY A GAMEWEEK TO START THE RECORD"})
	else:
		out["blocks"].append({
			"k": "table", "cols": ["DATE", "FIXTURE"],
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
		var cells := [FixtureCalendar.day_label(str(fx["kickoff"]))]
		if with_gw:
			cells.append("GW %d" % int(fx["matchday"]))
		cells.append("%s v %s" % [str(fx["home_name"]), str(fx["away_name"])])
		next.append({
			"cells": cells,
			"target": {"page": WikiModel.TEAM, "id": opponent},
			"dates": {0: str(fx["kickoff"])},
		})
	if next.is_empty():
		var done := "NO FIXTURES LEFT  ·  THE SEASON IS COMPLETE" if bound \
			else "NO FIXTURES LEFT  ·  THE SNAPSHOT ENDS HERE"
		out["blocks"].append({"k": "note", "text": done})
	elif with_gw:
		out["blocks"].append({
			"k": "table", "cols": ["DATE", "GW", "FIXTURE"],
			"widths": [0.20, 0.14, 0.66], "text_cols": [0, 1, 2],
			"rows": next,
		})
	else:
		out["blocks"].append({
			"k": "table", "cols": ["DATE", "FIXTURE"],
			"widths": [0.20, 0.80], "text_cols": [0, 1],
			"rows": next,
		})
