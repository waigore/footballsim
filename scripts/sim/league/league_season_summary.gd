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
	out["uefa"] = LeagueEurope.honours(season.save)
	out["one_podium"] = true
	var linked := SeasonSettle.read(season)
	for key in linked.keys():
		out[key] = linked[key]
	_mark_playouts(out)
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
	for row in rows:
		var dropped := str(row.get("club_id", ""))
		var drop_reason := PortugalBTeams.reason(season.save, dropped)
		if drop_reason == "":
			drop_reason = ReserveBTeams.reason(season.save, dropped, BelgiumBTeams.META,
				BelgiumBTeams.DROP_REASON)
		if drop_reason == "":
			drop_reason = GreeceBTeams.reason(season.save, dropped)
		if drop_reason == "":
			drop_reason = ReserveFloor.reason_any(season.save, dropped)
		if drop_reason == "":
			continue
		var present := false
		for entry in relegated:
			if str((entry as Dictionary).get("club_id", "")) == dropped:
				present = true
				break
		if not present:
			relegated.append({"position": int(row.get("position", 0)),
				"club": str(row.get("club_name", "")), "club_id": dropped,
				"reason": drop_reason})
	relegated.sort_custom(func(a, b): return int(a["position"]) < int(b["position"]))
	var comp := PLRepository.shared().competition(competition_id)
	var out := {
		"id": competition_id,
		"name": str(comp.get("name", competition_id)),
		"short": str(comp.get("short_name", competition_id)),
		"champion": {"club": str(rows[0]["club_name"]), "club_id": str(rows[0]["club_id"]),
			"points": int(rows[0]["points"])},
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
	for row in relegated:
		var reason := PortugalBTeams.reason(season.save, str(row.get("club_id", "")))
		if reason != "":
			row["reason"] = reason
		var bel_reason := ReserveBTeams.reason(season.save, str(row.get("club_id", "")),
			BelgiumBTeams.META, BelgiumBTeams.DROP_REASON)
		if bel_reason != "":
			row["reason"] = bel_reason
		var gre_reason := GreeceBTeams.reason(season.save, str(row.get("club_id", "")))
		if gre_reason == "":
			gre_reason = ReserveFloor.reason_any(season.save, str(row.get("club_id", "")))
		if gre_reason != "":
			row["reason"] = gre_reason
	out["prize"] = _prize(str(out["champion"]["club_id"]), competition_id, "1")
	LeagueFinalsSeries.decorate(season, competition_id, out)
	if CompetitionProjectionAfc.applies(competition_id):
		out["asia"] = CompetitionProjectionAfc.places(season, rows)
	elif CompetitionProjectionJapan.applies(competition_id):
		out["asia"] = CompetitionProjectionAsia.listed(
			CompetitionProjectionJapan.entries(season, rows), rows)
	elif CompetitionProjectionKorea.applies(competition_id):
		out["asia"] = CompetitionProjectionAsia.listed(
			CompetitionProjectionKorea.entries(season, rows), rows)
	return out
