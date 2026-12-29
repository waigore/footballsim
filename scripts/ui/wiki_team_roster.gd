class_name WikiTeamRoster
extends RefCounted


static func bars(p: Dictionary) -> Array:
	return AttrView.face_values(p)


static func stand_in_id(club_id: String) -> String:
	var team := TeamData.get_team(club_id)
	if team.is_empty():
		return ""
	var xi := LineupConstraints.saved_xi(team)
	if xi.is_empty():
		xi = LineupSelection.pick(team)
	var picked: Variant = KeeperNomination.pick(xi)
	if picked is Dictionary and not KeeperNomination.is_keeper(picked):
		return str((picked as Dictionary).get("id", ""))
	return ""


static func summary_data(club_id: String) -> Dictionary:
	var summary := WikiRegistration.summary(club_id)
	if summary.is_empty():
		return {}
	var competition_id := PLRepository.competition_of(club_id)
	return {
		"competition_id": competition_id, "summary": summary,
		"reading": MarketLists.list_reading(club_id, competition_id),
		"blocking": MarketRepairFloors.blocking_of(club_id, competition_id),
	}


static func summary_blocks(club_id: String, data: Dictionary) -> Array:
	var out: Array = []
	if data.is_empty():
		return out
	var registration: Dictionary = data["summary"]
	var reading: Dictionary = data["reading"]
	var lines := WikiRegistration.merged_lines(registration, reading, club_id)
	if not lines.is_empty():
		out.append({"k": "kv", "items": lines})
	for text in WikiRegistration.merged_notes(registration, reading, str(data["blocking"])):
		out.append({"k": "note", "text": str(text)})
	return out


static func append_registration(out: Dictionary, club_id: String) -> void:
	out["blocks"].append_array(summary_blocks(club_id, summary_data(club_id)))


static func blocking_note(code: String) -> String:
	match code:
		"homegrown_min":
			return "NAME A SHORTER LIST OR ADD HOMEGROWN PLAYERS"
		"association_trained_min", "italy_association_min":
			return "NAME A SHORTER LIST OR ADD ASSOCIATION-TRAINED PLAYERS"
		"italy_club_min":
			return "NAME A SHORTER LIST OR ADD CLUB-TRAINED PLAYERS"
		"non_eu_cap":
			return "TOO MANY NON-EU PLAYERS FOR THE LIST"
		"foreign_cap":
			return "TOO MANY FOREIGNERS FOR THE LIST"
		"senior_foreign_cap":
			return "TOO MANY SENIOR FOREIGNERS FOR THE LIST"
		"domestic_min":
			return "TOO FEW TURKISH PLAYERS ON THE LIST"
		"non_local_cap":
			return "TOO MANY NON-LOCALLY-TRAINED PLAYERS FOR THE LIST"
		"keeper_min":
			return "KEEP AT LEAST TWO GOALKEEPERS"
	return "STILL OVER THE CEILING"


static func projection_line(reading: Dictionary) -> String:
	var projection: Dictionary = reading.get("projection", {})
	var slots := int(projection.get("slots", 0))
	var next := int(projection.get("next_used", 0))
	var lapses := int(projection.get("lapses", 0))
	var day := FixtureCalendar.day_label(str(projection.get("date", "")))
	if day == "":
		return "NEXT LIST %d / %d  ·  %d EXEMPT TURN 21" % [next, slots, lapses]
	return "NEXT LIST %s  ·  %d / %d  ·  %d EXEMPT TURN 21" % [day, next, slots, lapses]


static func uefa_lists(club_id: String) -> Array:
	var out: Array = []
	if not SquadList.available():
		return out
	for competition_id in SquadList.entries(club_id):
		var reading := SquadList.reading(club_id, str(competition_id))
		if reading.is_empty():
			continue
		out.append({"k": "section", "text": "%s LIST  ·  %d / %d" % [
			str(reading["name"]).to_upper(), int(reading["slots_used"]), int(reading["slots"])]})
		var lines := WikiRegistration.uefa_lines(reading)
		if not lines.is_empty():
			out.append({"k": "kv", "items": lines})
		var window := SubsequentRegistration.window(club_id, str(competition_id))
		if bool(window.get("open", false)) \
				and int(window.get("used", 0)) < int(window.get("cap", SubsequentRegistration.CAP)):
			out.append({"k": "note", "text": SubsequentRegistration.window_line(window)})
		var rows: Array = []
		for player in reading["players"]:
			var state := str(player["state"])
			var trained_text := "YES" if bool(player["trained"]) else "NO"
			var state_text := "UNDER 21" if bool(player["exempt"]) else state.to_upper()
			var cells: Array = [str(player["name"]), str(player["pos"]).to_upper(),
				trained_text, state_text]
			rows.append({"cells": cells,
				"sort_keys": [str(player["name"]), WikiTableSort.pos_rank(str(player["pos"])),
					trained_text, state_text],
				"target": {"page": WikiModel.PLAYER, "id": str(player["id"])}})
		out.append({"k": "table", "table_id": "team.lists",
			"cols": ["PLAYER", "POS", "TRAINED", "STATE"],
			"col_ids": ["player", "pos", "trained", "state"],
			"sortable": [true, true, true, true], "sort_dirs": {"pos": "asc"},
			"widths": [0.44, 0.16, 0.18, 0.22], "text_cols": [0, 1, 2, 3], "rows": rows})
	return out
