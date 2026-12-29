class_name WikiPlayerRadar
extends RefCounted


static func blocks(p: Dictionary, club: Dictionary, state: WikiRadarState) -> Array:
	var player_id := str(p.get("id", ""))
	var role := str(p.get("role", ""))
	var mode := state.mode_value()
	var profile := StatRadar.shared().profile(player_id, mode)
	if profile.is_empty():
		return []
	var club_id := str(p.get("club_id", ""))
	var competition_id := str(club.get("competition_id", "")) if club_id != "" else ""
	var squad := StatRadar.shared().squad_average(club_id, role, mode)
	var league := StatRadar.shared().league_average(competition_id, role, mode)
	var compare_id := str(state.compare_id)
	var compared := {} if compare_id == "" else StatRadar.shared().profile(compare_id, mode, role)
	if compare_id != "" and compared.is_empty():
		compare_id = ""
	var polygons: Array = [{"id": "you", "values": profile["values"]}]
	var legend: Array = [{"id": "you", "label": "YOU"}]
	if state.squad and not squad.is_empty():
		polygons.append({"id": "squad", "values": squad["values"]})
		legend.append({"id": "squad", "label": "SQUAD AVG"})
	if state.league and not league.is_empty():
		polygons.append({"id": "league", "values": league["values"]})
		legend.append({"id": "league", "label": "LEAGUE AVG"})
	var compare_name := ""
	if compare_id != "":
		compare_name = _name(compare_id)
		polygons.append({"id": "compare", "values": compared["values"]})
		legend.append({"id": "compare", "label": "vs " + compare_name})
	var out: Array = []
	out.append({"k": "door", "lane": "radar", "items": [
		{"text": "FACE STATS", "id": "radar:FACE", "on": mode == StatRadar.FACE},
		{"text": "SUB-STAT GROUPS", "id": "radar:GROUPS", "on": mode == StatRadar.GROUPS},
	]})
	out.append({"k": "radar", "lane": "radar", "mode": mode,
		"labels": profile["labels"], "values": profile["values"],
		"polygons": polygons, "legend": legend, "height": WikiAttrsLayout.RADAR_H})
	var actions: Array = []
	if not squad.is_empty():
		actions.append({"text": "SQUAD AVG", "id": "radar:SQUAD", "on": bool(state.squad)})
	if not league.is_empty():
		actions.append({"text": "LEAGUE AVG", "id": "radar:LEAGUE", "on": bool(state.league)})
	var compare_text := "COMPARE PLAYER" if compare_id == "" else "COMPARE: " + compare_name
	actions.append({"text": compare_text, "id": "radar:COMPARE"})
	out.append({"k": "door", "lane": "radar", "items": actions})
	if compare_id != "":
		out.append({"k": "door", "lane": "radar", "items": [
			{"text": "COMPARE: " + compare_name, "id": "radar:COMPARE", "weight": 0.85},
			{"text": "✕", "id": "radar:COMPARE_CLEAR", "weight": 0.15},
		]})
	out.append({"k": "radarlegend", "lane": "radar", "legend": legend})
	return out


static func _name(player_id: String) -> String:
	var p := WikiModel.repo().player(player_id)
	return str(p.get("name", "")).to_upper()
