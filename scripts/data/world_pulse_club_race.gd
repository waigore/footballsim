class_name WorldPulseClubRace
extends RefCounted


static func standings(ctx: Dictionary) -> Dictionary:
	var by_comp := {}
	for raw in ctx["played"]:
		var fx: Dictionary = raw
		var comp := str(fx.get("competition_id", ""))
		if not by_comp.has(comp):
			by_comp[comp] = []
		(by_comp[comp] as Array).append(fx)
	var out := {}
	for raw_comp in by_comp:
		var comp := str(raw_comp)
		var rows: Array = by_comp[comp]
		rows.sort_custom(func(left, right):
			var a: Dictionary = left
			var b: Dictionary = right
			var ma := int(a.get("matchday", 0))
			var mb := int(b.get("matchday", 0))
			if ma != mb:
				return ma < mb
			var ka := "%s|%s|%s" % [str(a.get("kickoff", "")),
				str(a.get("kickoff_time", "")), str(a.get("id", ""))]
			var kb := "%s|%s|%s" % [str(b.get("kickoff", "")),
				str(b.get("kickoff_time", "")), str(b.get("id", ""))]
			return ka < kb)
		out[comp] = _apply_matchdays(ctx, comp, rows)
	return out


static func _apply_matchdays(ctx: Dictionary, comp: String, rows: Array) -> Dictionary:
	var stats := {}
	for raw in ctx["club_ids"]:
		var club_id := str(raw)
		var club: Dictionary = (ctx["clubs"] as Dictionary).get(club_id, {})
		if str(club.get("competition_id", "")) == comp:
			stats[club_id] = {"points": 0, "gf": 0, "ga": 0,
				"name": str(club.get("name", club_id))}
	var result := {}
	var i := 0
	while i < rows.size():
		var md := int((rows[i] as Dictionary).get("matchday", 0))
		while i < rows.size() and int((rows[i] as Dictionary).get("matchday", 0)) == md:
			_apply_result(stats, rows[i] as Dictionary)
			i += 1
		result[md] = _rank(stats)
	return result


static func _apply_result(stats: Dictionary, fx: Dictionary) -> void:
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var hg := int(fx.get("home_goals", 0))
	var ag := int(fx.get("away_goals", 0))
	if stats.has(home):
		var hs: Dictionary = stats[home]
		hs["gf"] = int(hs["gf"]) + hg
		hs["ga"] = int(hs["ga"]) + ag
		hs["points"] = int(hs["points"]) + (3 if hg > ag else 1 if hg == ag else 0)
	if stats.has(away):
		var as_: Dictionary = stats[away]
		as_["gf"] = int(as_["gf"]) + ag
		as_["ga"] = int(as_["ga"]) + hg
		as_["points"] = int(as_["points"]) + (3 if ag > hg else 1 if ag == hg else 0)


static func _rank(stats: Dictionary) -> Dictionary:
	var ids: Array = stats.keys()
	ids.sort_custom(func(left, right):
		var a: Dictionary = stats[left]
		var b: Dictionary = stats[right]
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		var gda := int(a["gf"]) - int(a["ga"])
		var gdb := int(b["gf"]) - int(b["ga"])
		if gda != gdb:
			return gda > gdb
		if int(a["gf"]) != int(b["gf"]):
			return int(a["gf"]) > int(b["gf"])
		if str(a["name"]) != str(b["name"]):
			return str(a["name"]) < str(b["name"])
		return str(left) < str(right))
	var out := {}
	for i in range(ids.size()):
		out[str(ids[i])] = i + 1
	return out


static func arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	var by_comp := {}
	for raw in ctx["club_ids"]:
		var club_id := str(raw)
		var comp := str(((ctx["clubs"] as Dictionary)[club_id] as Dictionary).get(
			"competition_id", ""))
		if not by_comp.has(comp):
			by_comp[comp] = []
		(by_comp[comp] as Array).append(club_id)
	for raw_comp in by_comp:
		var comp := str(raw_comp)
		var ids: Array = by_comp[comp]
		if ids.size() < 4:
			continue
		var ordered := _ordered_table(ctx, ids)
		out.append_array(_title_arcs(ctx, ordered))
		out.append_array(_relegation_arcs(ctx, comp, ordered))
	return out


static func _ordered_table(ctx: Dictionary, ids: Array) -> Array:
	var out: Array = []
	for raw in ids:
		var club_id := str(raw)
		var row: Dictionary = (ctx["league"] as Dictionary).get(club_id, {})
		out.append({"club_id": club_id, "row": row})
	out.sort_custom(func(left, right):
		var a: Dictionary = left
		var b: Dictionary = right
		var pa := int((a["row"] as Dictionary).get("position", 0))
		var pb := int((b["row"] as Dictionary).get("position", 0))
		if pa != pb:
			return pa < pb
		return str(a["club_id"]) < str(b["club_id"]))
	return out


static func _remaining(ctx: Dictionary, club_id: String) -> int:
	return ((ctx["pending_by"] as Dictionary).get(club_id, []) as Array).size()


static func _title_arcs(ctx: Dictionary, ordered: Array) -> Array:
	var out: Array = []
	if ordered.size() < 2:
		return out
	var top: Dictionary = ordered[0]
	var second: Dictionary = ordered[1]
	var top_id := str(top["club_id"])
	var second_id := str(second["club_id"])
	var gap := int((top["row"] as Dictionary).get("points", 0)) \
		- int((second["row"] as Dictionary).get("points", 0))
	var left := _remaining(ctx, top_id)
	var left2 := _remaining(ctx, second_id)
	if gap > 3 or left <= 0 or left > 8 or left2 <= 0 or left2 > 8:
		return out
	var lead := "Level at the top · %d to play" % left if gap == 0 \
		else "Top by %d pts · %d to play" % [gap, left]
	out.append(_race_arc(ctx, top_id, "title_race", "%s HOLD THE LEAD"
		% str((ctx["clubs"] as Dictionary)[top_id]["name"]).to_upper(), lead))
	var chase := "Level on points · %d to play" % left2 if gap == 0 \
		else "Trail by %d pts · %d to play" % [gap, left2]
	out.append(_race_arc(ctx, second_id, "title_race", "%s CHASE THE TITLE"
		% str((ctx["clubs"] as Dictionary)[second_id]["name"]).to_upper(), chase))
	return out


static func _relegation_arcs(ctx: Dictionary, comp: String, ordered: Array) -> Array:
	var out: Array = []
	var rules: Dictionary = ctx["save"].rules_for(comp)
	var down := int(rules.get("relegation_places", 0))
	if down <= 0 or ordered.size() <= down:
		return out
	var safe_index := ordered.size() - down - 1
	if safe_index < 0 or safe_index + 1 >= ordered.size():
		return out
	var safe: Dictionary = ordered[safe_index]
	var drop: Dictionary = ordered[safe_index + 1]
	var safe_id := str(safe["club_id"])
	var drop_id := str(drop["club_id"])
	var gap := int((safe["row"] as Dictionary).get("points", 0)) \
		- int((drop["row"] as Dictionary).get("points", 0))
	var left_safe := _remaining(ctx, safe_id)
	var left_drop := _remaining(ctx, drop_id)
	if gap > 3 or left_safe <= 0 or left_safe > 8 or left_drop <= 0 or left_drop > 8:
		return out
	out.append(_race_arc(ctx, safe_id, "relegation_run_in", "%s LOOK OVER THEIR SHOULDER"
		% str((ctx["clubs"] as Dictionary)[safe_id]["name"]).to_upper(),
		"Safe by %d pts · %d to play" % [gap, left_safe]))
	out.append(_race_arc(ctx, drop_id, "relegation_run_in", "%s BATTLE THE DROP"
		% str((ctx["clubs"] as Dictionary)[drop_id]["name"]).to_upper(),
		"%d pts from safety · %d to play" % [gap, left_drop]))
	return out


static func _race_arc(ctx: Dictionary, club_id: String, severity: String,
		headline: String, subline: String) -> Dictionary:
	var info := WorldPulseClubs._club_info(ctx, club_id)
	var fixtures: Array = (ctx["played_by"] as Dictionary).get(club_id, [])
	var all_beats: Array = []
	for raw in fixtures:
		all_beats.append(WorldPulseBeats.result_beat(ctx, raw as Dictionary, club_id, 0))
	var all_capped := WorldPulseBeats.carry(all_beats)
	var arc := WorldPulseClubs._shell(ctx, info, "club", "clubs", severity, "watch", 2, "live", all_capped)
	arc["headline"] = headline
	arc["subline"] = subline
	arc["arc_key"] = "club|%s|%s" % [severity, club_id]
	return arc


