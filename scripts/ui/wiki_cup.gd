class_name WikiCup
extends RefCounted


const ACCENT := "#f7c948"


static func page(competition_id: String) -> Dictionary:
	var comp := PLRepository.shared().competition(competition_id)
	var name := str(comp.get("name", competition_id))
	var season := str(comp.get("season_label", PLRepository.shared().meta().get("season_label", "")))
	var bound := LeagueLedger.bound()
	var stage := LeagueCupState.stage(competition_id) if bound else ""
	var honour := LeagueCupState.honours(competition_id) if bound else {}
	var out := {
		"page": WikiModel.CUP, "id": competition_id, "title": name.to_upper(),
		"eyebrow": "%s  ·  %s" % [str(comp.get("short_name", name)).to_upper(), season],
		"subtitle": subtitle(competition_id, stage, honour, bound),
		"snapshot": str(PLRepository.shared().meta().get("snapshot_date", "")),
		"accent": Color(ACCENT), "palette": WikiClubPalette.neutral(), "blocks": [],
	}
	out["blocks"].append(WikiCompetitions.index(competition_id))
	out["blocks"].append({"k": "kv", "items": facts(competition_id, stage, honour, bound)})
	out["blocks"].append({"k": "section", "text": "THE DRAW"})
	out["blocks"].append({"k": "note", "text": draw_note(competition_id, stage)})
	if not bound:
		_append_unbound_notes(out)
		return out
	_append_bracket(out, competition_id)
	_append_fixtures_ahead(out, competition_id)
	_append_results(out, competition_id)
	out["blocks"].append({"k": "note", "text": "A CUP HAS NO TABLE  ·  ITS STANDING IS ITS BRACKET"})
	return out


static func _append_unbound_notes(out: Dictionary) -> void:
	out["blocks"].append({"k": "note",
		"text": "OPEN A SEASON TO READ THIS CUP'S BRACKET  ·  THE SHIPPED SEED CARRIES NO TIES"})
	out["blocks"].append({"k": "note", "text": "A CUP HAS NO TABLE  ·  ITS STANDING IS ITS BRACKET"})


static func _append_bracket(out: Dictionary, competition_id: String) -> void:
	out["blocks"].append({"k": "section", "text": "BRACKET"})
	for row in LeagueCupState.bracket(competition_id):
		var round_row: Dictionary = row
		var rows := tie_rows(competition_id, round_row)
		if rows.is_empty():
			continue
		out["blocks"].append({"k": "section",
			"text": "%s  ·  %s" % [str(round_row["name"]).to_upper(),
				FixtureCalendar.day_label(str(round_row.get("date", "")))]})
		out["blocks"].append({
			"k": "table", "table_id": "cup.bracket",
			"cols": ["HOME", "", "AWAY", "SCORE"], "col_ids": ["home", "", "away", "score"],
			"sortable": [true, false, true, true],
			"widths": [0.38, 0.05, 0.37, 0.20],
			"text_cols": [0, 2], "rows": rows,
		})


static func _append_fixtures_ahead(out: Dictionary, competition_id: String) -> void:
	var ahead := fixtures_ahead(competition_id)
	out["blocks"].append({"k": "section", "text": "FIXTURES AHEAD"})
	if ahead.is_empty():
		out["blocks"].append({"k": "note", "text": "NO CUP NIGHT IS STILL TO COME"})
		return
	out["blocks"].append({
		"k": "table", "table_id": "cup.fixtures",
		"cols": ["DATE", "HOME", "AWAY"], "col_ids": ["date", "home", "away"],
		"sortable": [true, true, true], "sort_dirs": {"date": "asc"},
		"widths": [0.20, 0.42, 0.38],
		"text_cols": [0, 1, 2], "rows": ahead,
	})


static func _append_results(out: Dictionary, competition_id: String) -> void:
	out["blocks"].append({"k": "section", "text": "LATEST RESULTS"})
	var played := results(competition_id)
	if played.is_empty():
		out["blocks"].append({"k": "note", "text": "NO CUP TIE HAS BEEN PLAYED YET"})
		return
	out["blocks"].append({
		"k": "table", "table_id": "cup.results",
		"cols": ["DATE", "HOME", "", "AWAY"], "col_ids": ["date", "home", "", "away"],
		"sortable": [true, true, false, true],
		"widths": [0.18, 0.34, 0.14, 0.34],
		"text_cols": [0, 1, 3], "rows": played,
	})


static func subtitle(competition_id: String, stage: String, honour: Dictionary,
		bound: bool = true) -> String:
	if not honour.is_empty():
		return "WINNER  ·  %s" % str(honour.get("winner_name", ""))
	if not bound:
		return "%d ROUNDS" % LeagueCup.rounds(competition_id).size()
	if stage == "":
		return "NOT DRAWN YET"
	return "%s  ·  %d CLUBS IN" % [LeagueCupView.stage_name(competition_id, stage),
		LeagueCupState.clubs_left(competition_id)]


static func facts(competition_id: String, stage: String, honour: Dictionary,
		bound: bool = true) -> Array:
	var rule := LeagueCup.round_rule(competition_id, stage)
	var next := LeagueCupState.next_date(competition_id) if bound else ""
	var items: Array = [
		["KIND", LeagueCup.kind(competition_id).to_upper()],
		["ROUNDS", str(LeagueCup.rounds(competition_id).size())],
		["STAGE", LeagueCupView.stage_name(competition_id, stage) if stage != "" else "NOT DRAWN"],
	]
	if not rule.is_empty():
		items.append(["LEGS", "TWO" if int(rule.get("legs", 1)) > 1 else "ONE"])
		items.append(["EXTRA TIME", "YES" if bool(rule.get("extra_time", false)) else "PENALTIES ONLY"])
	if next != "":
		items.append(["NEXT NIGHT", FixtureCalendar.day_label(next)])
	elif not bound:
		items.append(["BRACKET", "READS THE OPEN SEASON"])
	if not honour.is_empty():
		items.append(["RUNNER-UP", str(honour.get("runner_up_name", ""))])
	return items


static func draw_note(competition_id: String, stage: String = "") -> String:
	var rule := LeagueCup.round_rule(competition_id, stage)
	var parts: Array = []
	if bool(rule.get("regional", false)):
		parts.append("NORTH AND SOUTH POTS")
	match str(rule.get("host", "draw")):
		"lower":
			parts.append("THE LOWER CLUB HOSTS")
		"lower_two":
			parts.append("THE FIRST CLUB DRAWN HOSTS  ·  TWO DIVISIONS LOWER HOSTS")
		"champion":
			parts.append("THE LEAGUE CHAMPION HOSTS AT ITS OWN GROUND")
		"neutral":
			var venue := str(rule.get("venue", ""))
			var second := str(rule.get("second_venue", ""))
			if venue != "" and second != "":
				parts.append("%s / %s  ·  NO HOME ADVANTAGE" % [venue.to_upper(),
					second.to_upper()])
			elif venue != "":
				parts.append("%s  ·  NO HOME ADVANTAGE" % venue.to_upper())
			else:
				parts.append("A NEUTRAL VENUE")
		"draw":
			if stage != "":
				parts.append("THE FIRST CLUB DRAWN HOSTS")
	return "  ·  ".join(PackedStringArray(parts)) if not parts.is_empty() \
		else "AN OPEN DRAW FROM THE SEASON SEED"


static func tie_rows(competition_id: String, round_row: Dictionary) -> Array:
	var rows: Array = []
	for tie in round_row.get("ties", []):
		var data: Dictionary = tie
		var score := LeagueCupView.score_line(data)
		var score_key: Variant = null
		if bool(data.get("played", false)):
			score_key = int(data.get("home_goals", 0)) + int(data.get("away_goals", 0))
		rows.append({
			"cells": [str(data.get("home_name", "")), "v", str(data.get("away_name", "")),
				score if score != "" else "TO PLAY"],
			"sort_keys": [str(data.get("home_name", "")), null,
				str(data.get("away_name", "")), score_key],
			"target": {"page": WikiModel.TEAM, "id": str(data.get("home", ""))},
			"club_cell": 0,
		})
	return rows


static func fixtures_ahead(competition_id: String) -> Array:
	var rows: Array = []
	for row in LeagueCupState.fixtures_ahead(competition_id):
		rows.append({
			"cells": [FixtureCalendar.day_label(str(row["kickoff"])), str(row["home_name"]),
				str(row["away_name"])],
			"sort_keys": [str(row["kickoff"]), str(row["home_name"]), str(row["away_name"])],
			"target": {"page": WikiModel.TEAM, "id": str(row["home_club_id"])},
			"dates": {0: str(row["kickoff"])}, "club_cell": 1,
		})
	return rows


static func results(competition_id: String) -> Array:
	var rows: Array = []
	for row in LeagueCupState.results(competition_id):
		rows.append({
			"cells": [FixtureCalendar.day_label(str(row["kickoff"])), str(row["home_name"]),
				"%d – %d" % [int(row["home_goals"]), int(row["away_goals"])], str(row["away_name"])],
			"sort_keys": [str(row["kickoff"]), str(row["home_name"]), null, str(row["away_name"])],
			"target": {"page": WikiModel.TEAM, "id": str(row["home_club_id"])},
			"club_cell": 1,
		})
	return rows
