class_name LeagueSeasonSummary
extends RefCounted


static func build(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {}
	var cycle := SeasonHemisphere.finished_cycle(season)
	var comps := SeasonHemisphere.competitions(season, cycle) if cycle != "" else []
	if not comps.is_empty() and season.record.fixtures.unplayed() > 0:
		return SeasonHemisphere.scoped(season, comps, func() -> Dictionary:
			return _build(season))
	return _build(season)


static func _build(season: LeagueSeason) -> Dictionary:
	if season.record.fixtures.unplayed() > 0:
		return {}
	var sections: Array = []
	for cid in season.save.actives:
		var section := _section(season, str(cid))
		if not section.is_empty():
			sections.append(section)
	if sections.is_empty():
		return {}
	var out: Dictionary = (sections[0] as Dictionary).duplicate(true)
	out["competitions"] = sections
	out["cups"] = _cups(season)
	out["uefa"] = LeagueContinental.honours(season.save)
	out["one_podium"] = true
	var linked := SeasonSettle.read(season)
	for key in linked.keys():
		out[key] = linked[key]
	_mark_playouts(out)
	_mark_italy_playouts(out)
	return out


static func _mark_playouts(out: Dictionary) -> void:
	var ties: Variant = out.get("playout", {})
	if not ties is Dictionary or (ties as Dictionary).is_empty():
		return
	for section in (out.get("competitions", []) as Array):
		var row: Dictionary = section
		var tie: Variant = (ties as Dictionary).get(str(row.get("id", "")), {})
		if not tie is Dictionary or (tie as Dictionary).is_empty():
			continue
		var entry := {
			"position": int((tie as Dictionary).get("relegated_position", 0)),
			"club": str((tie as Dictionary).get("relegated_club", "")),
			"club_id": str((tie as Dictionary).get("relegated_club_id", "")),
		}
		var relegated: Array = row.get("relegated", [])
		var placed := false
		for i in range(relegated.size()):
			if int((relegated[i] as Dictionary)["position"]) > int(entry["position"]):
				relegated.insert(i, entry)
				placed = true
				break
		if not placed:
			relegated.append(entry)
		row["relegated"] = relegated


static func _mark_italy_playouts(out: Dictionary) -> void:
	var ties: Variant = out.get("serie_c_playouts", [])
	if not ties is Array or (ties as Array).is_empty():
		return
	for raw_section in (out.get("competitions", []) as Array):
		var section: Dictionary = raw_section
		if str(section.get("id", "")) != "SC3":
			continue
		var relegated: Array = section.get("relegated", [])
		var groups: Array = section.get("groups", [])
		for raw_tie in (ties as Array):
			var tie: Dictionary = raw_tie
			var gid := str(tie.get("group", ""))
			var entry := {"position": int(tie.get("relegated_position", 0)),
				"club": str(tie.get("relegated_club", "")),
				"club_id": str(tie.get("relegated_club_id", "")),
				"group": gid, "reason": "PLAY-OUT"}
			relegated.append(entry)
			for raw_group in groups:
				var group: Dictionary = raw_group
				if str(group.get("group", "")) != gid:
					continue
				var list: Array = group.get("relegated", [])
				list.append(entry.duplicate())
				_sorted_relegated(list)
				group["relegated"] = list
				break
		_sorted_relegated(relegated)
		section["relegated"] = relegated


static func _sorted_relegated(list: Array) -> void:
	list.sort_custom(func(a, b):
		var ga := str(a.get("group", ""))
		var gb := str(b.get("group", ""))
		if ga != gb:
			return ga < gb
		return int(a.get("position", 0)) < int(b.get("position", 0)))


static func _grouped_section(season: LeagueSeason, competition_id: String,
		comp_rules: Dictionary, rows: Array) -> Dictionary:
	var comp := PLRepository.shared().competition(competition_id)
	var places := LeagueRules.places(comp_rules)
	var group_ids: Array = []
	for raw in rows:
		var gid := str((raw as Dictionary).get("group", ""))
		if gid != "" and not group_ids.has(gid):
			group_ids.append(gid)
	var drop_band := maxi(int(places["relegation"]), int(comp_rules.get("floor_places", 0)))
	var automatic: Array = []
	if LeagueTiers.country_of(competition_id) == "Italy":
		automatic = LeagueItalyPyramid.automatic(season, competition_id, comp_rules)
	var groups: Array = []
	var relegated: Array = []
	for gid in group_ids:
		var group_rows: Array = []
		for raw in rows:
			if str((raw as Dictionary).get("group", "")) == gid:
				group_rows.append(raw)
		if group_rows.size() < 2:
			continue
		var group_relegated: Array = []
		for i in range(maxi(group_rows.size() - drop_band, 0), group_rows.size()):
			group_relegated.append(_relegated_entry(group_rows[i], i + 1, gid, comp_rules))
		var promoted := {}
		for raw in group_rows:
			var row: Dictionary = raw
			var club := str(row.get("club_id", ""))
			if automatic.has(club):
				promoted = {"club": str(row.get("club_name", "")), "club_id": club,
					"points": int(row.get("points", 0))}
				break
		var champion_row: Dictionary = group_rows[0]
		var runner_row: Dictionary = group_rows[1]
		groups.append({
			"group": gid,
			"champion": {"club": str(champion_row.get("club_name", "")),
				"club_id": str(champion_row.get("club_id", "")),
				"points": int(champion_row.get("points", 0))},
			"runner_up": {"club": str(runner_row.get("club_name", "")),
				"club_id": str(runner_row.get("club_id", "")),
				"points": int(runner_row.get("points", 0))},
			"promoted": promoted,
			"table": group_rows,
			"relegated": group_relegated,
		})
		relegated.append_array(group_relegated)
	_sorted_relegated(relegated)
	if groups.is_empty():
		return {}
	var top_champion: Dictionary = groups[0]["champion"]
	var top_runner: Dictionary = groups[0]["runner_up"]
	return {
		"id": competition_id,
		"name": str(comp.get("name", competition_id)),
		"short": str(comp.get("short_name", competition_id)),
		"champion": top_champion,
		"runner_up": top_runner,
		"europe": [],
		"relegated": relegated,
		"groups": groups,
		"places": places,
		"rules": comp_rules.duplicate(true),
		"table": rows,
		"top_scorers": season.record.report.top_scorers(5, competition_id),
		"prize": _prize(str(top_champion.get("club_id", "")), competition_id, "1"),
	}


static func _relegated_entry(row: Dictionary, position: int, group: String,
		comp_rules: Dictionary) -> Dictionary:
	var entry := {"position": position, "club": str(row.get("club_name", "")),
		"club_id": str(row.get("club_id", "")), "group": group}
	if int(comp_rules.get("floor_places", 0)) > 0 \
			and int(comp_rules.get("relegation_places", 0)) == 0:
		entry["reason"] = "CLOSED FLOOR"
	return entry


static func _prize(club_id: String, competition_id: String, where: String) -> int:
	var row := PLDatabase.row(
		"SELECT COALESCE(SUM(amount), 0) AS total FROM club_ledger WHERE club_id = ? "
		+ "AND kind = 'prize' AND counterparty = ?;",
		[club_id, competition_id + ":" + where])
	return int(row.get("total", 0))


static func _cups(season: LeagueSeason) -> Array:
	var out: Array = []
	for cid in LeagueCup.active_ids(season.save):
		var honour := LeagueCupState.honours(str(cid))
		if honour.is_empty():
			continue
		var comp := PLRepository.shared().competition(str(cid))
		honour["name"] = str(comp.get("name", str(cid)))
		honour["short"] = str(comp.get("short_name", str(cid)))
		honour["prize"] = _prize(str(honour.get("winner", "")), str(cid), "champion")
		out.append(honour)
	return out


static func _section(season: LeagueSeason, competition_id: String) -> Dictionary:
	var rows: Array = season.record.standings.table(competition_id)
	if rows.size() < 2:
		return {}
	var comp_rules := season.save.rules_for(competition_id)
	if LeagueGroups.grouped(comp_rules):
		return _grouped_section(season, competition_id, comp_rules, rows)
	var places := LeagueRules.places(comp_rules)
	var europe: Array = []
	for i in range(mini(int(places["europe"]), rows.size())):
		europe.append({"position": i + 1, "club": str(rows[i]["club_name"]),
			"zone": str(rows[i]["club_id"])})
	var relegated: Array = []
	var drop_band := maxi(int(places["relegation"]), int(comp_rules.get("floor_places", 0)))
	for i in range(rows.size() - drop_band, rows.size()):
		relegated.append({"position": i + 1, "club": str(rows[i]["club_name"]),
			"club_id": str(rows[i]["club_id"])})
	var slots := {}
	for entry in relegated:
		slots[str((entry as Dictionary).get("club_id", ""))] = entry
	for row in rows:
		var dropped := str(row.get("club_id", ""))
		var drop_reason := ReserveBTeams.reason_any(season.save, dropped)
		if drop_reason == "":
			continue
		if slots.has(dropped):
			(slots[dropped] as Dictionary)["reason"] = drop_reason
			continue
		var entry := {"position": int(row.get("position", 0)),
			"club": str(row.get("club_name", "")), "club_id": dropped,
			"reason": drop_reason}
		relegated.append(entry)
		slots[dropped] = entry
	relegated.sort_custom(func(a, b): return int(a["position"]) < int(b["position"]))
	var comp := PLRepository.shared().competition(competition_id)
	var champion_row: Dictionary = rows[0]
	if competition_id == "SSL":
		champion_row = SwissCrossBorder.swiss_champion(rows)
	var out := {
		"id": competition_id,
		"name": str(comp.get("name", competition_id)),
		"short": str(comp.get("short_name", competition_id)),
		"champion": {"club": str(champion_row["club_name"]),
			"club_id": str(champion_row["club_id"]),
			"points": int(champion_row["points"])},
		"runner_up": {"club": str(rows[1]["club_name"]), "club_id": str(rows[1]["club_id"]),
			"points": int(rows[1]["points"])},
		"europe": europe,
		"relegated": relegated,
		"places": places,
		"rules": comp_rules.duplicate(true),
		"table": rows,
		"top_scorers": season.record.report.top_scorers(5, competition_id),
	}
	if LeagueSegunda.format(comp_rules):
		out["promotion"] = LeagueSegunda.ladder(season, competition_id, comp_rules)
	if str(comp_rules.get("period_rounds", "")) != "":
		out["periods"] = DutchPeriods.honours(competition_id)
	out["prize"] = _prize(str(champion_row["club_id"]), competition_id, "1")
	LeagueFinalsSeries.decorate(season, competition_id, out)
	if CompetitionProjectionAsia.applies(competition_id):
		out["asia"] = CompetitionProjectionAsia.places(season, competition_id, rows)
	return out
