class_name WikiPlayerDevelopment
extends RefCounted


static func blocks(player_id: String, club_id: String, view: String,
		club: Dictionary) -> Array:
	if not DevelopmentView.available():
		return []
	var row := DevelopmentView.row(player_id)
	if row.is_empty():
		return []
	var player := DevelopmentView.player_facts(player_id)
	if player.is_empty():
		return []
	var role := str(player.get("role", ""))
	var ovr := int(player.get("ovr", 0))
	var peak := float(row.get("peak_age", 27.0))
	var potential := int(row.get("potential", ovr))
	var age := _age(player)
	var phase := DevelopmentCurve.band(age, peak)
	var accent := WikiModel.hex(club.get("color", Color.WHITE))
	var academy := str(player.get("roster", "senior")) == PlayerRoster.ACADEMY
	var out: Array = [{"k": "section", "text": "DEVELOPMENT"}]
	var items: Array = [
		["CURRENT", str(ovr), true],
		["POTENTIAL", str(potential), true],
		["PHASE", _phase_label(phase), false],
		["PEAK AGE", "%.1f" % peak, false],
	]
	if academy:
		items.append(["ROSTER", "ACADEMY", false])
	out.append({"k": "kv", "items": items})
	out.append({"k": "door", "items": [
		{"text": "OVERVIEW", "id": "dev_view:OVERVIEW", "accent": accent,
			"on": view == "OVERVIEW"},
		{"text": "BY FAMILY", "id": "dev_view:FAMILY", "accent": accent,
			"on": view == "FAMILY"},
	]})
	if view == "FAMILY":
		out.append_array(_families(row, role, peak, age))
	else:
		out.append_array(_curve(row, role, ovr, potential, peak, age, club_id, accent))
	if academy:
		var verdict := AcademyPromotion.can_promote(player_id, "god")
		var enabled := bool(verdict.get("ok", false))
		out.append({"k": "door", "items": [{
			"text": "PROMOTE" if enabled else _blocked_label(verdict),
			"id": "promote:%s" % player_id if enabled else "",
			"accent": accent, "on": false,
		}]})
		out.append({"k": "note", "text": "PROMOTION CALLS HIM INTO THE SENIOR SQUAD."})
	return out


static func _curve(row: Dictionary, role: String, ovr: int, potential: int, peak: float,
		age: float, club_id: String, accent: String) -> Array:
	var history := _history(row)
	var history_ovr: Array = []
	for point in history:
		history_ovr.append(int((point as Dictionary).get("ovr", ovr)))
	var first_age := age
	if not history.is_empty():
		first_age = float((history[0] as Dictionary).get("age", age))
	var age_min := maxf(16.0, floorf(minf(first_age, age - 1.0)))
	var age_max := maxf(ceilf(peak + 6.0), ceilf(age) + 5.0)
	age_max = minf(age_max, 38.0)
	var low_ovr := ovr
	for value in history_ovr:
		low_ovr = mini(low_ovr, int(value))
	var high_ovr := maxi(potential, ovr)
	for value in history_ovr:
		high_ovr = maxi(high_ovr, int(value))
	var projection := _projection(row, role, club_id, age, age_max)
	var out: Array = []
	var label := ""
	if club_id == "":
		label = "NO CLUB ENVIRONMENT — PROJECTION ASSUMES NO GROWTH"
	out.append({
		"k": "curve", "history": history, "projection": projection,
		"current": [age, ovr], "peak": peak,
		"y_min": maxi(1, low_ovr - 3), "y_max": mini(99, high_ovr + 3),
		"age_min": age_min, "age_max": age_max, "accent": accent, "label": label,
	})
	return out


static func _families(row: Dictionary, role: String, peak: float, age: float) -> Array:
	var subs: Dictionary = _json(row.get("sub_exact"))
	if subs.is_empty():
		subs = _json(DevelopmentView.player_facts(str(row.get("player_id", ""))).get("subs"))
	var repeat := ["FAMILY", "AVG", "PEAK", "PHASE", "TREND"]
	var header: Array = []
	for cell in repeat:
		header.append(cell)
	var rows: Array = []
	for family in DevelopmentFamilies.families_for(role):
		var avg := DevelopmentFamilies.average(subs, str(family))
		var f_peak := DevelopmentCurve.family_peak(peak, str(family))
		var band := DevelopmentCurve.band(age, f_peak)
		var trend := "—"
		if band == "GROWING":
			trend = "▲"
		elif band == "DECLINING":
			trend = "▼"
		rows.append({"cells": [DevelopmentFamilies.LABEL[family], str(avg), "%.1f" % f_peak,
			_short_phase(band), trend]})
	var out: Array = [{
		"k": "table", "cols": header, "widths": [0.36, 0.14, 0.16, 0.18, 0.16],
		"text_cols": [0], "rows": rows,
	}]
	return out


static func _projection(row: Dictionary, role: String, club_id: String, from_age: float,
		to_age: float) -> Array:
	var subs: Dictionary = _json(row.get("sub_exact"))
	if subs.is_empty():
		return []
	var ceiling := _json(row.get("sub_ceiling"))
	var floor_map := _json(row.get("sub_floor"))
	var grades := DevelopmentBootstrap.grades(club_id)
	var raw := DevelopmentCurve.project(subs, ceiling, floor_map,
		float(row.get("peak_age", 27.0)), role, grades, false, from_age, to_age,
		int(row.get("curve_seed", 0)), str(row.get("player_id", "")),
		_save_seed())
	var out: Array = []
	for point in raw:
		var pd: Dictionary = point
		var card := FCRatings.card(pd.get("subs", {}), role, 1)
		out.append({"age": float(pd.get("age", from_age)), "ovr": int(card["ovr"])})
	return out


static func _history(row: Dictionary) -> Array:
	var out: Array = []
	for point in DevelopmentView.history(str(row.get("player_id", ""))):
		out.append({"age": float(point.get("age_years", 0.0)), "ovr": int(point.get("ovr", 0))})
	return out


static func _age(player: Dictionary) -> float:
	var dob := str(player.get("date_of_birth", ""))
	var day := ""
	if LeagueSave.current != null:
		day = LeagueSave.current.current_date()
	if dob != "" and day != "":
		return float(FixtureCalendar.days_from(day) - FixtureCalendar.days_from(dob)) / 365.25
	return float(int(player.get("age", 24)))


static func _save_seed() -> int:
	if LeagueSave.current == null:
		return 0
	return int(str(LeagueSave.current.meta.get("seed", "0")))


static func _phase_label(band: String) -> String:
	if band == "GROWING":
		return "GROWING"
	return band


static func _short_phase(band: String) -> String:
	if band == "GROWING":
		return "GROW"
	if band == "DECLINING":
		return "DECL"
	return "PEAK"


static func _blocked_label(verdict: Dictionary) -> String:
	match str(verdict.get("code", "")):
		AcademyPromotion.LIST_FULL:
			return "LIST FULL"
		AcademyPromotion.TOO_YOUNG:
			return "TOO YOUNG"
		AcademyPromotion.NO_CLUB:
			return "NO CLUB"
		AcademyPromotion.NOT_ACADEMY:
			return "NOT ACADEMY"
	return "PROMOTE"


static func _json(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	return parsed if parsed is Dictionary else {}
