class_name WorldPulseClubs
extends RefCounted


const URGENCY_RANK := {"critical": 0, "high": 1, "watch": 2}


static func arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	out.append_array(_run_arcs(ctx))
	out.append_array(_swing_arcs(ctx))
	out.append_array(WorldPulseClubRace.arcs(ctx))
	out.append_array(WorldPulseClubCrisis.arcs(ctx))
	return out


static func _club_info(ctx: Dictionary, club_id: String) -> Dictionary:
	var bands: Dictionary = ctx.get("bands", {})
	if bands.has(club_id):
		return bands[club_id] as Dictionary
	var club: Dictionary = (ctx["clubs"] as Dictionary).get(club_id, {})
	var row: Dictionary = (ctx["league"] as Dictionary).get(club_id, {})
	return {
		"club_id": club_id, "club_name": str(club.get("name", club_id)),
		"club_abbr": str(club.get("abbr", club_id)),
		"competition_id": str(club.get("competition_id", "")),
		"competition_name": str(club.get("competition_name", "")),
		"position": int(row.get("position", 0)), "target": int(row.get("target", 0)),
		"next_fixture": WorldPulseBeats.next_fixture(ctx, club_id),
	}


static func _run_arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	for raw in ctx["club_ids"]:
		var club_id := str(raw)
		var fixtures: Array = (ctx["played_by"] as Dictionary).get(club_id, [])
		if fixtures.size() < 5:
			continue
		var info := _club_info(ctx, club_id)
		var winless := _trailing(fixtures, club_id, false)
		if winless["length"] >= 5:
			out.append(_run_arc(ctx, info, fixtures, winless, "winless_run"))
			continue
		var unbeaten := _trailing(fixtures, club_id, true)
		if bool(unbeaten["has_win"]) and unbeaten["length"] >= 5:
			out.append(_run_arc(ctx, info, fixtures, unbeaten, "unbeaten_run"))
	return out


static func _trailing(fixtures: Array, club_id: String, unbeaten: bool) -> Dictionary:
	var length := 0
	var has_win := false
	for i in range(fixtures.size() - 1, -1, -1):
		var side := WorldPulseBeats.opposing(fixtures[i] as Dictionary, club_id)
		var scored := int(side["scored"])
		var conceded := int(side["conceded"])
		if unbeaten:
			if scored < conceded:
				break
			if scored > conceded:
				has_win = true
		else:
			if scored > conceded:
				break
		length += 1
	return {"length": length, "has_win": has_win}


static func _run_arc(ctx: Dictionary, info: Dictionary, fixtures: Array,
		run: Dictionary, severity: String) -> Dictionary:
	var club_id := str(info["club_id"])
	var length := int(run["length"])
	var all_beats: Array = []
	var start := fixtures.size() - length
	for i in range(start, fixtures.size()):
		var position := int(info["position"]) if i == fixtures.size() - 1 else 0
		all_beats.append(WorldPulseBeats.result_beat(ctx, fixtures[i] as Dictionary,
			club_id, position))
	var carried := WorldPulseBeats.carry(all_beats)
	var high := severity == "winless_run" and length >= 6
	var urgency := "high" if high else "watch"
	var severity_rank := 3 if severity == "winless_run" and length >= 6 else 2
	var tone := "gold" if high else "live"
	var arc := _shell(ctx, info, "club", "clubs", severity, urgency, severity_rank, tone,
		carried)
	var club_name := str(info["club_name"]).to_upper()
	if severity == "winless_run":
		arc["headline"] = "%s %d WINLESS" % [club_name, length]
		arc["subline"] = "Without a win in %d league matches" % length
	else:
		arc["headline"] = "%s %d UNBEATEN" % [club_name, length]
		arc["subline"] = "Unbeaten in %d league matches · %s" % [
			length, WorldPulseCopy.ordinal(int(info["position"])).to_lower()]
	arc["arc_key"] = "club|%s|%s" % [severity, club_id]
	return arc


static func _swing_arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	var standings := WorldPulseClubRace.standings(ctx)
	for raw_comp in standings:
		var comp := str(raw_comp)
		var by_md: Dictionary = standings[comp]
		var current_md := int((ctx["max_played_md"] as Dictionary).get(comp, 0))
		var cutoff_md := current_md - 5
		if cutoff_md < 1 or not by_md.has(cutoff_md) or not by_md.has(current_md):
			continue
		var past: Dictionary = by_md[cutoff_md]
		var now: Dictionary = by_md[current_md]
		for raw in ctx["club_ids"]:
			var club_id := str(raw)
			var club: Dictionary = (ctx["clubs"] as Dictionary).get(club_id, {})
			if str(club.get("competition_id", "")) != comp:
				continue
			if not past.has(club_id) or not now.has(club_id):
				continue
			var delta := int(past[club_id]) - int(now[club_id])
			if absi(delta) < 5:
				continue
			var arc := _swing_arc(ctx, comp, club_id, delta, cutoff_md, now, by_md)
			if not arc.is_empty():
				out.append(arc)
	return out


static func _swing_arc(ctx: Dictionary, comp: String, club_id: String, delta: int,
		cutoff_md: int, now: Dictionary, by_md: Dictionary) -> Dictionary:
	var info := _club_info(ctx, club_id)
	var fixtures: Array = (ctx["played_by"] as Dictionary).get(club_id, [])
	var first_pos := int(now[club_id]) + delta
	var all_beats: Array = []
	var up := delta > 0
	for raw in fixtures:
		var fx: Dictionary = raw
		if int(fx.get("matchday", 0)) <= cutoff_md:
			continue
		var md := int(fx.get("matchday", 0))
		var position := 0
		if by_md.has(md):
			position = int((by_md[md] as Dictionary).get(club_id, 0))
		all_beats.append(WorldPulseBeats.result_beat(ctx, fx, club_id, position,
			"up" if up else "down"))
	if all_beats.size() < 5:
		return {}
	var carried := WorldPulseBeats.carry(all_beats)
	var places := absi(delta)
	var high := delta <= -6
	var urgency := "high" if high else "watch"
	var severity_rank := 3 if high else 2
	var tone := "gold" if high else "live"
	var severity := "table_climb" if up else "table_plunge"
	var arc := _shell(ctx, info, "club", "clubs", severity, urgency, severity_rank, tone,
		carried)
	arc["headline"] = "%s %s %d PLACE%s" % [
		str(info["club_name"]).to_upper(), "CLIMB" if up else "PLUNGE", places,
		"" if places == 1 else "S"]
	arc["subline"] = "Climbed %s -> %s in 5 matchdays" % [
		WorldPulseCopy.ordinal(first_pos).to_lower(),
		WorldPulseCopy.ordinal(int(now[club_id])).to_lower()] if up \
		else "Slumped %s -> %s in 5 matchdays" % [
			WorldPulseCopy.ordinal(first_pos).to_lower(),
			WorldPulseCopy.ordinal(int(now[club_id])).to_lower()]
	arc["arc_key"] = "club|%s|%s" % [severity, club_id]
	return arc



static func _shell(ctx: Dictionary, info: Dictionary, family: String, category: String,
		severity: String, urgency: String, severity_rank: int, tone: String,
		carried: Dictionary) -> Dictionary:
	var beats: Array = carried["beats"]
	var date := str(ctx["date"])
	if not beats.is_empty():
		date = str((beats[beats.size() - 1] as Dictionary).get("date", date))
	return {
		"arc_key": "", "family": family, "category": category, "severity": severity,
		"severity_label": WorldPulseCopy.severity_label(severity),
		"severity_rank": severity_rank, "urgency": urgency, "tone": tone,
		"urgency_rank": int(URGENCY_RANK.get(urgency, 2)),
		"club_id": str(info["club_id"]), "club_name": str(info["club_name"]),
		"club_abbr": str(info["club_abbr"]),
		"competition_id": str(info["competition_id"]),
		"competition_name": str(info["competition_name"]),
		"club_ids": [str(info["club_id"])], "manager_id": "", "manager_name": "",
		"player_id": "", "player_name": "",
		"headline": "", "subline": "", "badge": "",
		"next_fixture": (info.get("next_fixture", {}) as Dictionary).duplicate(true),
		"beats": beats, "earlier": int(carried["earlier"]),
		"beat_total": int(carried["beat_total"]), "date": date,
	}
