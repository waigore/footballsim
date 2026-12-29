class_name WikiManager
extends RefCounted


const CHARACTER_LABELS := [
	["reactive", "REACTIVE"], ["stubborn", "STUBBORN"], ["risk", "RISK"],
	["patience", "PATIENCE"], ["sub_style", "SUB STYLE"],
]

const LEVER_LABELS := {
	"mentality": "MENTALITY", "press": "PRESS", "formation": "FORMATION",
	"width": "WIDTH", "tempo": "TEMPO", "line": "LINE",
	"set_piece": "SET PIECES", "time_wasting": "TIME-WASTING",
	"press_trigger": "PRESS TRIGGER", "marking": "MARKING",
}

const GAMES_PER_SEASON := 38


static func page(manager_id: String) -> Dictionary:
	var manager := JobPeople.manager(manager_id)
	if manager.is_empty():
		return _fallback(manager_id)
	var club_id := JobSeat.club_of(manager_id)
	var club := WikiModel.repo().club(club_id) if club_id != "" else {}
	var profile := JobPersona.for_manager(manager_id)
	var status := str(manager.get("status", "unemployed"))
	var age := JobPeople.age_on(str(manager.get("date_of_birth", "")),
		_today())
	var out := _page_shell(manager_id, manager, club, status, age)
	var band := _band_info(club_id)
	_seat_blocks(out, status, manager, club, profile, band)
	_append_profile(out, profile)
	_career(out, manager_id, manager, status)
	_spells(out, manager_id)
	_trophies(out, manager_id)
	return out


static func _seat_blocks(out: Dictionary, status: String, manager: Dictionary,
		club: Dictionary, profile: Dictionary, band: Dictionary) -> void:
	if not club.is_empty():
		out["blocks"].append(WikiCompetitions.link(str(club.get("competition", ""))))
	var chips: Array = [_seat_chip(status, club, manager)]
	if bool(band.get("seated", false)):
		chips.append({
			"text": str(band.get("band_label", "")), "target": {},
			"accent": WikiModel.hex(UiTheme.color(
				StringName(str(band.get("band_tone", "soft"))))),
		})
	out["blocks"].append({"k": "chips", "items": chips})
	out["blocks"].append({"k": "kv", "items": _identity(status, manager, club, profile,
		band), "card": true})


static func _page_shell(manager_id: String, manager: Dictionary, club: Dictionary,
		status: String, age: int) -> Dictionary:
	return {
		"page": WikiModel.MANAGER, "id": manager_id,
		"title": str(manager.get("name", "The manager")).to_upper(),
		"eyebrow": _eyebrow(status, club),
		"subtitle": "%s  ·  AGE %d" % [str(manager.get("association", "")).to_upper(), age],
		"accent": club.get("color", Color.WHITE) if not club.is_empty() else UiTheme.color(&"gold"),
		"palette": WikiClubPalette.from_club(club) if not club.is_empty() else WikiClubPalette.neutral(),
		"blocks": [],
	}


static func _append_profile(out: Dictionary, profile: Dictionary) -> void:
	out["blocks"].append({"k": "section", "text": "TEMPERAMENT"})
	var bars: Array = []
	for pair in CHARACTER_LABELS:
		var key := str(pair[0])
		var label := str(pair[1])
		var value := float(profile.get(key, 0.5))
		var tag := ManagerProfileCopy.tag(key, value).to_upper()
		var ends := ManagerProfileCopy.slider_ends(key)
		bars.append({
			"label": label, "value": value, "tag": tag,
			"low": str(ends[0]), "high": str(ends[1]),
			"slot_key": "manager:" + key,
			"detail": ManagerProfileCopy.encyclopedia_note(key, profile),
			"header": "%s · %s · %d" % [label, tag, roundi(value * 100.0)],
		})
	out["blocks"].append({"k": "bars", "items": bars})
	out["blocks"].append({"k": "note", "text": str(profile.get("trait", "")).to_upper()})
	out["blocks"].append({"k": "section", "text": "PREFERRED LEVERS"})
	out["blocks"].append({"k": "note", "text": lever_line(profile.get("levers", []))})


static func _identity(status: String, manager: Dictionary, club: Dictionary,
		profile: Dictionary, band: Dictionary) -> Array:
	var items: Array = []
	items.append(["STATUS", status.replace("_", " ").to_upper(), true])
	items.append(["ASSOCIATION", str(manager.get("association", "")).to_upper(), false])
	if not club.is_empty():
		items.append(["CLUB", str(club.get("name", "")).to_upper(), true])
		items.append(["DIVISION", str(club.get("competition_short", "")).to_upper(), false])
	items.append(["PREFERRED", str(profile.get("preferred_formation", "")), true])
	if not club.is_empty():
		items.append(["TODAY", str(club.get("formation", "")), false])
	if not club.is_empty():
		items.append(["BOARD", _patience_label(str(club.get("id", ""))), false])
	if bool(band.get("seated", false)):
		items.append(["SEAT", str(band.get("band_label", "")), false])
		items.append(["TABLE", WorldPulseCopy.position_label(
			int(band.get("position", 0)), int(band.get("target", 0))), false])
	items.append(["MENTALITY", str(profile.get("mentality", "")).replace("_", " ").to_upper(),
		true])
	return items


static func _band_info(club_id: String) -> Dictionary:
	if club_id == "" or LeagueSave.current == null or not JobSeat.available():
		return {}
	var save := LeagueSave.current
	if not save.ensure_open():
		return {}
	return WorldPulse.band_of(save, club_id)


static func _career(out: Dictionary, manager_id: String, _manager: Dictionary,
		status: String) -> void:
	var career := JobPeople.career(manager_id)
	if career.is_empty() and status == "retired":
		return
	out["blocks"].append({"k": "section", "text": "CAREER"})
	var games := int(career.get("games", 0))
	var points := int(career.get("points", 0))
	var ppg := float(points) / float(maxi(games, 1))
	out["blocks"].append({"k": "kv", "items": [
		["SEASONS", str(int(career.get("seasons", 0))), true],
		["GAMES", str(games), true],
		["WON", str(int(career.get("won", 0))), false],
		["DRAWN", str(int(career.get("drawn", 0))), false],
		["LOST", str(int(career.get("lost", 0))), false],
		["GOALS FOR", str(int(career.get("gf", 0))), false],
		["GOALS AGAINST", str(int(career.get("ga", 0))), false],
		["POINTS", str(points), false],
		["PPG", "%.2f" % ppg, true],
		["PACE", "%.1f" % (ppg * float(GAMES_PER_SEASON)), false],
		["TROPHIES", str(int(career.get("trophies", 0))), true],
	]})


static func _spells(out: Dictionary, manager_id: String) -> void:
	var rows := JobPeople.spells(manager_id)
	if rows.is_empty():
		return
	out["blocks"].append({"k": "section", "text": "SPELLS"})
	var body: Array = []
	for row in rows:
		var ended := str(row.get("ended_on", ""))
		var club_text := str(row.get("club_name", row.get("club_id", "")))
		var started := str(row.get("started_on", ""))
		var dates_text := "%s – %s" % [started, ended if ended != "" else "NOW"]
		var role_text := str(row.get("role", "")).to_upper()
		var games := int(row.get("games", 0))
		var won := int(row.get("won", 0))
		var drawn := int(row.get("drawn", 0))
		var lost := int(row.get("lost", 0))
		var points := int(row.get("points", 0))
		var trophies := int(row.get("trophies", 0))
		body.append({"cells": [
			club_text, dates_text, role_text, str(games), str(won), str(drawn),
			str(lost), str(points), str(trophies),
		], "sort_keys": [
			club_text, started, role_text, games, won, drawn, lost, points, trophies,
		]})
	out["blocks"].append({
		"k": "table", "table_id": "manager.spells",
		"cols": ["CLUB", "DATES", "ROLE", "G", "W", "D", "L", "PTS", "TRO"],
		"col_ids": ["club", "dates", "role", "games", "won", "drawn", "lost", "points",
			"trophies"],
		"sortable": [true, true, true, true, true, true, true, true, true],
		"widths": [0.26, 0.24, 0.12, 0.06, 0.06, 0.06, 0.06, 0.07, 0.07],
		"text_cols": [0], "rows": body,
	})


static func _trophies(out: Dictionary, manager_id: String) -> void:
	var career := JobPeople.career(manager_id)
	var parsed: Variant = JSON.parse_string(str(career.get("trophy_json", "{}")))
	if not parsed is Dictionary:
		return
	var marks: Dictionary = parsed
	if marks.is_empty():
		return
	var parts: Array = []
	for competition_id in marks:
		parts.append("%s × %d" % [
			WikiModel.repo().competition_name(str(competition_id)), int(marks[competition_id])])
	out["blocks"].append({"k": "section", "text": "HONOURS"})
	out["blocks"].append({"k": "note", "text": "  ·  ".join(PackedStringArray(parts))})


static func _seat_chip(status: String, club: Dictionary, manager: Dictionary) -> Dictionary:
	if not club.is_empty():
		return {"text": str(club.get("name", "")).to_upper(),
			"target": {"page": WikiModel.TEAM, "id": str(club.get("id", ""))},
			"accent": WikiModel.hex(club.get("color", Color.WHITE))}
	return {"text": status.replace("_", " ").to_upper(), "target": {},
		"accent": WikiModel.hex(UiTheme.color(&"gold"))}


static func _eyebrow(status: String, club: Dictionary) -> String:
	if club.is_empty():
		return status.replace("_", " ").to_upper()
	return "%s  ·  %s" % [str(club.get("abbr", club.get("id", ""))).to_upper(),
		str(club.get("competition_short", "")).to_upper()]


static func _patience_label(club_id: String) -> String:
	if club_id == "" or not JobSeat.available():
		return "—"
	return "%d%%" % int(round(JobSeat.board_patience(club_id) * 100.0))


static func _fallback(club_id: String) -> Dictionary:
	var club := WikiModel.repo().club(club_id)
	if club.is_empty():
		return WikiLeague.page()
	var prof := ManagerData.profile(club_id)
	var out := {
		"page": WikiModel.MANAGER, "id": club_id,
		"title": str(prof.get("name", "The manager")).to_upper(),
		"eyebrow": str(club.get("abbr", club_id)),
		"subtitle": "%s  ·  %s  ·  %s" % [
			str(club.get("name", "")).to_upper(), str(club.get("stadium", "")).to_upper(),
			str(club.get("city", "")).to_upper()],
		"accent": club.get("color", Color.WHITE),
		"palette": WikiClubPalette.from_club(club), "blocks": [],
	}
	out["blocks"].append(WikiCompetitions.link(str(club.get("competition", ""))))
	out["blocks"].append({"k": "kv", "items": _fallback_items(club, prof), "card": true})
	if ManagerData.has_persona(club_id):
		_append_profile(out, prof)
	else:
		out["blocks"].append({"k": "note",
			"text": "NO TEMPERAMENT RECORDED  ·  THIS CLUB PLAYS THE LEAGUE'S DEFAULT"})
	out["blocks"].append({"k": "chips", "items": [{
		"text": str(club.get("name", "")).to_upper(),
		"target": {"page": WikiModel.TEAM, "id": club_id},
		"accent": WikiModel.hex(club.get("color", Color.WHITE)),
	}]})
	return out


static func _fallback_items(club: Dictionary, prof: Dictionary) -> Array:
	var items: Array = [["CLUB", str(club.get("name", "")).to_upper(), true]]
	items.append(["PREFERRED", str(prof.get("preferred_formation", "")), true])
	items.append(["MENTALITY", str(prof.get("mentality", "")).to_upper(), true])
	return items


static func lever_line(levers: Array) -> String:
	var out: Array = []
	for lever in levers:
		var key := str(lever)
		out.append(str(LEVER_LABELS.get(key, key.replace("_", " ").to_upper())))
	return "  ·  ".join(PackedStringArray(out))


static func _today() -> String:
	if LeagueSave.current != null:
		return LeagueSave.current.current_date()
	return Time.get_date_string_from_system()
