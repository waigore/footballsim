class_name WikiTeamRoster
extends RefCounted


static func bars(p: Dictionary) -> Array:
	return AttrView.face_values(p)


static func _even_widths(count: int) -> Array:
	var out: Array = []
	var width := 1.0 / float(maxi(count, 1))
	for i in range(count):
		out.append(width)
	return out


static func append_squad(out: Dictionary, club_id: String, mode: String, club: Dictionary) -> void:
	out["blocks"].append({"k": "section", "text": "SQUAD"})
	var squad := WikiModel.repo().squad(club_id)
	var stand_in := stand_in_id(club_id)
	var absences := _merged_absences(club_id, squad)
	var registrations := WikiRegistration.flags(club_id)
	var view := AttrView.normalize(mode)
	var full := view == "FULL"
	out["blocks"].append({"k": "door", "items": [
		{"text": "SIMPLIFIED", "id": "attrs:SIMPLIFIED",
			"accent": WikiModel.hex(club.get("color", Color.WHITE)), "on": not full},
		{"text": "FULL", "id": "attrs:FULL",
			"accent": WikiModel.hex(club.get("color", Color.WHITE)), "on": full},
	]})
	var show_condition := SeasonCondition.enabled()
	var conditions := SeasonCondition.map_all()
	var squad_rows := _squad_rows(squad, stand_in, full, show_condition, conditions)
	var extras := _append_extras(squad_rows, squad, stand_in, absences, registrations)
	var columns := _squad_columns(full, show_condition, extras)
	out["blocks"].append({
		"k": "table", "cols": columns["head"],
		"widths": columns["widths"], "text_cols": columns["text"],
		"rows": squad_rows,
	})


static func _merged_absences(club_id: String, squad: Array) -> Dictionary:
	var absences := WikiAbsence.statuses(club_id)
	for p in squad:
		var labels := CupTied.labels_at(club_id, str(p.get("id", "")))
		if labels.is_empty():
			continue
		var pid := str(p.get("id", ""))
		var parts: Array = []
		var existing := str(absences.get(pid, ""))
		if existing != "":
			parts.append_array(Array(existing.split(WikiAbsence.SEPARATOR)))
		for label in labels:
			if not parts.has(label):
				parts.append(label)
		absences[pid] = WikiAbsence.SEPARATOR.join(PackedStringArray(parts))
	return absences


static func _squad_rows(squad: Array, stand_in: String, full: bool,
		show_condition: bool, conditions: Dictionary) -> Array:
	var squad_rows: Array = []
	for p in squad:
		var pos_text := "GK" if str(p.get("id", "")) == stand_in else str(p["pos"])
		var cells: Array = [str(p["number"]), str(p["name"]), pos_text, str(p["ovr"])]
		if show_condition:
			cells.append(SeasonCondition.band(
				SeasonCondition.read_in(conditions, str(p.get("id", "")))))
		if full:
			for bar in bars(p):
				cells.append(str(bar))
		squad_rows.append({
			"cells": cells,
			"club_cell": 1,
			"target": {"page": WikiModel.PLAYER, "id": str(p["id"])},
		})
	return squad_rows


static func _append_extras(squad_rows: Array, squad: Array, stand_in: String,
		absences: Dictionary, registrations: Dictionary) -> Array:
	var extras: Array = []
	if not absences.is_empty():
		extras.append("STATUS")
	if stand_in != "" and absences.is_empty():
		extras.append("STATUS")
	if not registrations.is_empty():
		extras.append("LIST")
	for i in range(squad_rows.size()):
		var row: Dictionary = squad_rows[i]
		var pid := str(squad[i].get("id", ""))
		if not absences.is_empty():
			var status := str(absences.get(pid, ""))
			if pid == stand_in:
				status = "STAND-IN" if status == "" else status + " · STAND-IN"
			row["cells"].append(status)
		elif stand_in != "":
			row["cells"].append("STAND-IN" if pid == stand_in else "")
		if not registrations.is_empty():
			row["cells"].append(str(registrations.get(pid, "")))
	return extras


static func _squad_columns(full: bool, show_condition: bool, extras: Array) -> Dictionary:
	var squad_head := ["#", "PLAYER", "POS", "OVR"]
	var squad_widths := [0.09, 0.55, 0.19, 0.17]
	var squad_text := [1, 2]
	if show_condition:
		squad_head.append("CONDITION")
		squad_widths = [0.08, 0.42, 0.14, 0.12, 0.24]
	if full:
		squad_head.append_array(AttrView.FACE_HEADS)
		squad_widths = [0.05, 0.29, 0.09, 0.07, 0.07]
		squad_text = [1, 2]
	squad_head.append_array(extras)
	if extras.size() == 1 and not full and not show_condition:
		squad_widths = [0.08, 0.46, 0.16, 0.13, 0.17]
		squad_text = [1, 2, 4]
	elif extras.size() >= 2 and not full and not show_condition:
		squad_widths = [0.07, 0.30, 0.12, 0.09, 0.26, 0.16]
		squad_text = [1, 2, 4, 5]
	elif squad_widths.size() != squad_head.size():
		squad_widths = _even_widths(squad_head.size())
	return {"head": squad_head, "widths": squad_widths, "text": squad_text}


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


static func append_registration(out: Dictionary, club_id: String) -> void:
	var registration := WikiRegistration.summary(club_id)
	if registration.is_empty():
		return
	out["blocks"].append({"k": "section", "text": "REGISTRATION"})
	var lines: Array = [
		["STATE", str(registration["state"]).to_upper(), true],
		["SLOTS", "%d / %d" % [int(registration["slots"]), int(registration["slots_max"])], false],
	]
	lines.append_array(WikiRegistration.australia_lines(registration))
	if int(registration.get("non_local_cap", -1)) >= 0:
		lines.append(["NON-LOCAL", "%d / MAX %d" % [int(registration["non_local"]),
			int(registration["non_local_cap"])], false])
	elif int(registration.get("foreign_cap", -1)) < 0 \
			and int(registration.get("visa_cap", -1)) < 0:
		lines.append(["HOMEGROWN", "%d / %d" % [int(registration["homegrown"]),
			int(registration["homegrown_min"])], false])
		lines.append(["ASSOCIATION", "%d / %d" % [int(registration["association"]),
			int(registration["association_min"])], false])
	if int(registration["non_eu_cap"]) >= 0:
		var non_eu_label := "%d / %d" % [int(registration["non_eu"]),
			int(registration["non_eu_cap"])]
		if int(registration.get("senior_non_eu_cap", -1)) >= 0:
			non_eu_label = "%s · SENIOR %d / %d" % [non_eu_label,
				int(registration.get("senior_non_eu", 0)),
				int(registration["senior_non_eu_cap"])]
		lines.append(["NON-EU", non_eu_label, false])
		if int(registration["non_eu_cap"]) == 0:
			lines.append(["NON-EU", "NO NON-EU PLACE · A CAP OF ZERO", false])
	var asia := WikiRegistration.japan_lines(registration, club_id)
	asia.append_array(WikiRegistration.korea_lines(registration))
	asia.append_array(WikiRegistration.sweden_lines(registration, club_id))
	lines.append_array(asia)
	if int(registration.get("matchday_non_eu_cap", -1)) >= 0 and asia.is_empty():
		lines.append(["MATCHDAY", "MAX %d NON-EU" % int(registration["matchday_non_eu_cap"]),
			false])
	if int(registration.get("foreign_cap", -1)) >= 0:
		var foreign_label := "%d / %d" % [int(registration["foreign"]),
			int(registration["foreign_cap"])]
		if int(registration.get("senior_foreign_cap", -1)) >= 0:
			var young := maxi(int(registration["foreign_cap"])
				- int(registration["senior_foreign_cap"]), 0)
			foreign_label = "%d / %d (%d+%d)" % [int(registration["foreign"]),
				int(registration["foreign_cap"]), int(registration["senior_foreign_cap"]),
				young]
		lines.append(["FOREIGN", foreign_label, false])
	if int(registration.get("domestic_min", -1)) >= 0:
		lines.append(["DOMESTIC", "%d / %d" % [int(registration["domestic"]),
			int(registration["domestic_min"])], false])
	if int(registration.get("matchday_foreign_cap", -1)) >= 0:
		lines.append(["MATCHDAY", "MAX %d FOREIGNERS ON PITCH"
			% int(registration["matchday_foreign_cap"]), false])
	out["blocks"].append({"k": "kv", "items": lines})
	if bool(registration.get("cup_exemption", false)):
		out["blocks"].append({"k": "note",
			"text": "SEASON 1 CUP EXEMPTION  ·  DOMESTIC-UNLISTED AND OVER-CAP SENIORS CAN PLAY IN THE TURKIYE KUPASI"})


static func append_squad_list(out: Dictionary, club_id: String) -> void:
	if not MarketDealRecords.available():
		return
	var competition_id := PLRepository.competition_of(club_id)
	var reading := MarketLists.list_reading(club_id, competition_id)
	out["blocks"].append({"k": "section", "text": "SQUAD LIST"})
	var lines: Array = [
		["STATE", str(reading["state"]).to_upper(), true],
		["SLOTS", "%d / %d" % [int(reading["used"]), int(reading["slots"])], true],
	]
	if int(reading["homegrown_min"]) > 0:
		lines.append(["HOMEGROWN", "%d / %d" % [int(reading["homegrown"]),
			int(reading["homegrown_min"])], false])
	out["blocks"].append({"k": "kv", "items": lines})
	var blocking := MarketRepairFloors.blocking_of(club_id, competition_id)
	if blocking != "":
		out["blocks"].append({"k": "note",
			"text": "BLOCKED BY %s  ·  %s" % [MarketDealCopy.reason(blocking).to_upper(),
				blocking_note(blocking)]})
	var projection: Dictionary = reading.get("projection", {})
	if int(projection.get("lapses", 0)) > 0:
		out["blocks"].append({"k": "note", "text": projection_line(reading)})
	var rows: Array = []
	var nations := WikiRegistration.nation_flags(club_id, competition_id)
	for row in MarketRegistration.roster(club_id, competition_id):
		var state_value: Variant = row.get("state", "")
		var state := "" if state_value == null else str(state_value)
		if state == "":
			state = MarketRegistration.REGISTERED
		var exempt: Variant = row.get("u21_exempt", 0)
		var flag := "U21" if exempt != null and int(exempt) == 1 else ""
		var reason_value: Variant = row.get("reason", "")
		if reason_value != null and str(reason_value) != "" and str(reason_value) != state:
			flag = str(reason_value)
		if str(row.get("permit_state", "")) == MarketRegistration.INELIGIBLE:
			flag = _permit_label(club_id, str(row.get("id", "")))
		if flag == "":
			flag = str(nations.get(str(row.get("id", "")), ""))
		rows.append({"cells": [str(row.get("pos", "")), str(row.get("name", "")),
			state.to_upper(), flag],
			"target": {"page": WikiModel.PLAYER, "id": str(row.get("id", ""))}})
	if not rows.is_empty():
		out["blocks"].append({"k": "table", "cols": ["POS", "PLAYER", "REGISTRATION", "FLAG"],
			"widths": [0.14, 0.48, 0.22, 0.16], "text_cols": [0, 1, 2, 3], "rows": rows})


static func _permit_label(club_id: String, player_id: String) -> String:
	var verdict := MarketRegistrationGate.permit(player_id, club_id)
	var floor := int(verdict.get("floor", 0))
	if floor > 0:
		return MarketDealCopy.permit(int(verdict.get("ovr", 0)), floor)
	return MarketDealCopy.reason(MarketRegistration.PERMIT)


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
		out.append({"k": "kv", "items": [
			["STATE", str(reading["state"]).to_upper(), true],
			["ASSOCIATION-TRAINED", "%d / %d" % [int(reading["trained"]),
				int(reading["trained_min"])], false],
		]})
		out.append({"k": "note", "text": SubsequentRegistration.line(club_id,
			str(competition_id))})
		var rows: Array = []
		for player in reading["players"]:
			var state := str(player["state"])
			var cells: Array = [str(player["name"]), str(player["pos"]).to_upper(),
				"YES" if bool(player["trained"]) else "NO",
				"UNDER 21" if bool(player["exempt"]) else state.to_upper()]
			rows.append({"cells": cells,
				"target": {"page": WikiModel.PLAYER, "id": str(player["id"])}})
		out.append({"k": "table", "cols": ["PLAYER", "POS", "TRAINED", "STATE"],
			"widths": [0.44, 0.16, 0.18, 0.22], "text_cols": [0, 1, 2, 3], "rows": rows})
	return out
