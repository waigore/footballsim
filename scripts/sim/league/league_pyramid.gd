class_name LeaguePyramid
extends RefCounted


static func movers(season: LeagueSeason, brackets: Dictionary) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {}
	if season.record.fixtures.unplayed() > 0 or brackets.is_empty():
		return {}
	var links: Array = []
	for pair in LeagueTiers.pairs(season.save.actives):
		var top := str(pair[0])
		var bottom := str(pair[1])
		if LeagueGroups.grouped(season.save.rules_for(bottom)):
			continue
		var lower_rules := season.save.rules_for(bottom)
		if str(lower_rules.get("playoff_format", "")) == "":
			continue
		var bracket: Dictionary = brackets.get(bottom, {})
		if bracket.is_empty():
			continue
		if DutchNacompetitie.format(lower_rules) or FrenchLigue2Ladder.format(lower_rules) \
				or PortugalPlayoff.format(lower_rules) or BelgiumPlayoff.format(lower_rules) \
				or LeagueLadderPlayoff.format(lower_rules) or CzechBarrage.format(lower_rules) \
				or KoreaPlayoff.format(lower_rules):
			var linked := _conditional_link(season, top, bottom, bracket, lower_rules)
			if not linked.is_empty():
				links.append(linked)
			continue
		var up := int(lower_rules.get("promotion_places", 0))
		var down := int(season.save.rules_for(top).get("relegation_places", 0))
		var top_table: Array = season.record.standings.table(top)
		var bottom_table: Array = season.record.standings.table(bottom)
		if top_table.size() < down or bottom_table.size() < up + 1:
			continue
		var to_top: Array = _automatic(season, bottom, lower_rules, up)
		if to_top.size() < up:
			continue
		var winner := str(bracket.get("winner_club_id", ""))
		if winner != "":
			to_top.append(winner)
		var to_bottom: Array = []
		for i in range(top_table.size() - down, top_table.size()):
			to_bottom.append(str((top_table[i] as Dictionary)["club_id"]))


		var move := mini(to_top.size(), to_bottom.size())
		links.append({
			"top": top, "bottom": bottom,
			"to_top": to_top.slice(0, move), "to_bottom": to_bottom.slice(0, move),
			"playoff": winner,
		})
	if links.is_empty():
		return {}
	return {"links": links, "applied": false}


static func _conditional_link(season: LeagueSeason, top: String, bottom: String,
		bracket: Dictionary, lower_rules: Dictionary) -> Dictionary:
	var top_table: Array = season.record.standings.table(top)
	var auto := int(lower_rules.get("promotion_places", 0))
	var down := int(season.save.rules_for(top).get("relegation_places", 0))
	var promoted := mover_ids(bracket, "promoted_club_ids", "promoted_club_id")
	var to_top: Array = _conditional_automatic(season, bottom, auto)
	for club_id in promoted:
		if not to_top.has(club_id):
			to_top.append(club_id)
	var to_bottom: Array = []
	for i in range(maxi(0, top_table.size() - down), top_table.size()):
		to_bottom.append(str((top_table[i] as Dictionary)["club_id"]))
	for club_id in mover_ids(bracket, "relegated_club_ids", "relegated_club_id"):
		if not to_bottom.has(club_id):
			to_bottom.append(club_id)
	if to_top.size() != to_bottom.size():
		return {}
	return {
		"top": top, "bottom": bottom,
		"to_top": to_top, "to_bottom": to_bottom,
		"playoff": str(promoted[0]) if not promoted.is_empty() else "",
	}


static func mover_ids(bracket: Dictionary, many_key: String, one_key: String) -> Array:
	var out: Array = []
	var many: Variant = bracket.get(many_key, null)
	for club_id in (many if many is Array else [bracket.get(one_key, "")]):
		if str(club_id) != "":
			out.append(str(club_id))
	return out


static func _conditional_automatic(season: LeagueSeason, competition_id: String,
		up: int) -> Array:
	var table: Array = season.record.standings.table(competition_id)
	var out: Array = []
	for row in table:
		if out.size() >= up:
			break
		var club := str((row as Dictionary)["club_id"])
		if str(PLRepository.shared().club(club).get("reserve_of", "")) != "":
			continue
		out.append(club)
	return out


static func _automatic(season: LeagueSeason, competition_id: String, rules: Dictionary,
		up: int) -> Array:
	if LeagueSegunda.format(rules):
		return LeagueSegunda.automatic(season, competition_id, rules)
	var table: Array = season.record.standings.table(competition_id)
	var out: Array = []
	for i in range(mini(up, table.size())):
		out.append(str((table[i] as Dictionary)["club_id"]))
	return out


static func apply(season: LeagueSeason, movers: Dictionary) -> bool:
	if season == null or season.record == null or movers.is_empty():
		return false
	var links: Array = movers.get("links", [])
	if links.is_empty():
		return false
	var moves: Array = []
	for link in links:
		for club_id in link["to_top"]:
			moves.append([str(club_id), str(link["top"])])
		for club_id in link["to_bottom"]:
			moves.append([str(club_id), str(link["bottom"])])
	var needed: Array = []
	for move in moves:
		if competition_of(str(move[0])) != str(move[1]):
			needed.append(move)
	if needed.is_empty():
		movers["applied"] = false
		return true
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for move in needed:
		move_club(str(move[0]), str(move[1]))
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	movers["applied"] = true
	return true


static func competition_of(club_id: String) -> String:
	return PLRepository.competition_of(club_id)


static func move_club(club_id: String, competition_id: String) -> void:
	PLDatabase.execute("DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
		[club_id])
	PLDatabase.execute("INSERT OR REPLACE INTO competition_member (competition_id, member_kind, "
		+ "member_id, role) VALUES (?, 'club', ?, 'member');", [competition_id, club_id])
	PLDatabase.execute("UPDATE club SET competition_id = ? WHERE id = ?;", [competition_id, club_id])
