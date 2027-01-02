class_name WikiTeamAcademy
extends RefCounted


static func append_academy(out: Dictionary, club_id: String, club: Dictionary) -> void:
	if club_id == "" or int(club.get("stub", 0)) == 1:
		return
	if not DevelopmentView.academy_available():
		return
	var row := DevelopmentView.grades(club_id)
	if row.is_empty():
		return
	var youth := WikiModel.repo().academy(club_id)
	var heading := "ACADEMY"
	if not youth.is_empty():
		heading = "ACADEMY  ·  %d YOUTH" % youth.size()
	out["blocks"].append({"k": "section", "text": heading,
		"action": {"text": "? EXAMPLES", "short": "?", "id": "dev_examples:open"}})
	var grades: Array = []
	for key in AcademyGradeEffects.AXES:
		grades.append([str(key).to_upper(),
			AcademyGradeEffects.dashboard_value(row, str(key)), true,
			AcademyGradeEffects.description(str(key))])
	grades = WikiStatCues.attach_kv(grades, ["club.academy_facilities",
		"club.academy_coaching", "club.academy_mentoring"], club_id)
	out["blocks"].append({"k": "kv", "wrap": true, "stack_compact": true, "items": grades})
	var day := ""
	if LeagueSave.current != null:
		day = LeagueSave.current.current_date()
	var players := DevelopmentView.club_players(club_id)
	var facts: Array = []
	for raw in AcademyGradeEffects.effect_rows(row, players, false, day):
		var effect: Dictionary = raw
		facts.append({"label": str(effect["label"]).to_upper(),
			"value": str(effect["value"])})
	out["blocks"].append({"k": "facts", "items": facts})
	out["blocks"].append({"k": "note", "text": AcademyGradeEffects.mentor_note(false)})
	out["blocks"].append({"k": "note", "text": AcademyGradeEffects.what_changes()})
	if youth.is_empty():
		out["blocks"].append({"k": "note",
			"text": "NO ACADEMY PLAYERS — NEXT INTAKE AT SEASON ROLLOVER"})
		return
	out["blocks"].append_array(_table(youth, club))


static func _table(youth: Array, club: Dictionary) -> Array:
	var accent := WikiModel.hex(club.get("color", Color.WHITE))
	var sorted := youth.duplicate()
	sorted.sort_custom(func(a, b):
		var pa := int(a.get("potential", int(a.get("ovr", 0))))
		var pb := int(b.get("potential", int(b.get("ovr", 0))))
		if pa != pb:
			return pa > pb
		var oa := int(a.get("ovr", 0))
		var ob := int(b.get("ovr", 0))
		if oa != ob:
			return oa > ob
		var aa := int(a.get("age", 0))
		var ab := int(b.get("age", 0))
		if aa != ab:
			return aa < ab
		return str(a.get("id", "")) < str(b.get("id", "")))
	var show_condition := SeasonCondition.enabled()
	var head := ["PLAYER", "ROLE", "AGE", "OVR", "POT"]
	var widths := [0.34, 0.16, 0.12, 0.12, 0.12]
	if show_condition:
		head = ["PLAYER", "ROLE", "AGE", "OVR", "POT"]
		widths = [0.32, 0.14, 0.11, 0.11, 0.11]
	head.append("PHASE")
	head.append("ACTION")
	widths.append(0.12)
	widths.append(0.20)
	var rows: Array = []
	for p in sorted:
		var player_id := str(p.get("id", ""))
		var potential := _potential(player_id, int(p.get("ovr", 0)))
		var phase := _phase(player_id)
		var role := str(p.get("role", ""))
		var age := int(p.get("age", 0))
		var ovr := int(p.get("ovr", 0))
		var verdict := AcademyPromotion.can_promote(player_id, "god")
		var enabled := bool(verdict.get("ok", false))
		rows.append({
			"cells": [str(p.get("name", "")), role, str(age),
				str(ovr), str(potential), phase, ""],
			"sort_keys": [str(p.get("name", "")), WikiTableSort.pos_rank(role), age, ovr,
				potential, _phase_rank(phase), null],
			"target": {"page": WikiModel.PLAYER, "id": player_id},
			"action": {
				"text": "PROMOTE" if enabled else _blocked_label(verdict),
				"id": "promote:%s" % player_id if enabled else "",
				"enabled": enabled, "accent": accent,
			},
		})
	return [{
		"k": "table", "table_id": "team.academy",
		"cols": head, "col_ids": ["player", "role", "age", "ovr", "pot", "phase", "action"],
		"sortable": [true, true, true, true, true, true, false],
		"sort_dirs": {"role": "asc", "phase": "asc"},
		"widths": widths, "text_cols": [0, 1, 5], "rows": rows,
	}]


static func _phase_rank(phase: String) -> Variant:
	match phase:
		"GROW":
			return 0
		"PEAK":
			return 1
		"DECL":
			return 2
	return null


static func _potential(player_id: String, fallback: int) -> int:
	return DevelopmentView.potential(player_id, fallback)


static func _phase(player_id: String) -> String:
	if not DevelopmentView.available():
		return "—"
	var peak := DevelopmentView.peak_age(player_id, 0.0)
	if peak <= 0.0:
		return "—"
	var player := DevelopmentView.player_facts(player_id)
	var band := DevelopmentCurve.band(_age(player), peak)
	if band == "GROWING":
		return "GROW"
	if band == "DECLINING":
		return "DECL"
	return "PEAK"


static func _age(player: Dictionary) -> float:
	var dob := str(player.get("date_of_birth", ""))
	var day := ""
	if LeagueSave.current != null:
		day = LeagueSave.current.current_date()
	if dob != "" and day != "":
		return float(FixtureCalendar.days_from(day) - FixtureCalendar.days_from(dob)) / 365.25
	return float(int(player.get("age", 24)))


static func _blocked_label(verdict: Dictionary) -> String:
	match str(verdict.get("code", "")):
		AcademyPromotion.LIST_FULL:
			return "LIST FULL"
		AcademyPromotion.TOO_YOUNG:
			return "TOO YOUNG"
		AcademyPromotion.NO_CLUB:
			return "NO CLUB"
	return "PROMOTE"
