class_name LeagueDirectSwap
extends RefCounted


const DIRECT_FORMATS := ["", "argentina_apn"]


static func tiers() -> Array:
	var out: Array = []
	var all := LeaguePyramidLinks.chains()
	for key in all.keys():
		var chain_ids: Array = all[key]
		for i in range(chain_ids.size() - 1):
			var top := str(chain_ids[i])
			var bottom := str(chain_ids[i + 1])
			if swaps(LeagueRulesStore.declared(top), LeagueRulesStore.declared(bottom)):
				out.append([top, bottom])
	return out


static func swaps(top_rules: Dictionary, bottom_rules: Dictionary) -> bool:
	return DIRECT_FORMATS.has(str(bottom_rules.get("playoff_format", ""))) \
		and int(top_rules.get("relegation_playoff_places", 0)) == 0


static func runs(actives: Array) -> bool:
	for pair in tiers():
		if actives.has(str(pair[0])) and actives.has(str(pair[1])):
			return true
	return false


static func build(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {}
	if season.record.fixtures.unplayed() > 0:
		return {}
	return _build_links(season, null)


static func _build_links(season: LeagueSeason, only: Variant) -> Dictionary:
	var links: Array = []
	for pair in tiers():
		var top := str(pair[0])
		var bottom := str(pair[1])
		if not season.save.actives.has(top) or not season.save.actives.has(bottom):
			continue
		if only is Array and not (only as Array).has(top):
			continue
		var link := _link(season, top, bottom)
		if not link.is_empty():
			links.append(link)
	if links.is_empty():
		return {}
	return {"links": links, "applied": false}


static func _link(season: LeagueSeason, top: String, bottom: String) -> Dictionary:
	var top_rules := season.save.rules_for(top)
	var bottom_rules := season.save.rules_for(bottom)
	if str(bottom_rules.get("playoff_format", "")) != "" \
			and str(bottom_rules.get("playoff_format", "")) != "argentina_apn":
		return {}
	var down := int(top_rules.get("relegation_places", 0))
	var up := int(bottom_rules.get("promotion_places", 0))
	if down <= 0 or up <= 0:
		return {}
	var top_table: Array = _top_table(season, top)
	var bottom_table: Array = season.record.standings.table(bottom)
	if top_table.size() < down or bottom_table.size() < up:
		return {}
	var to_top: Array = []
	for row in bottom_table:
		if to_top.size() >= up:
			break
		if _is_filial(row):
			continue
		to_top.append(str((row as Dictionary)["club_id"]))
	if to_top.size() < up:
		return {}
	var to_bottom: Array = []
	for i in range(top_table.size() - down, top_table.size()):
		to_bottom.append(str((top_table[i] as Dictionary)["club_id"]))
	var move := mini(to_top.size(), to_bottom.size())
	return {
		"top": top, "bottom": bottom,
		"to_top": to_top.slice(0, move), "to_bottom": to_bottom.slice(0, move),
		"playoff": "",
	}


static func _is_filial(row: Variant) -> bool:
	if not row is Dictionary:
		return false
	if bool((row as Dictionary).get("filial", false)):
		return true
	return str((row as Dictionary).get("club_reserve_of", "")) != ""


static func _top_table(season: LeagueSeason, competition_id: String) -> Array:
	if int(season.save.rules_for(competition_id).get("promedio_years", 0)) > 0:
		return ArgentinaRelegation.rows(season, competition_id)
	return season.record.standings.table(competition_id)


static func apply(season: LeagueSeason, movers: Dictionary) -> bool:
	if season == null or season.record == null or movers.is_empty():
		return false
	var links: Array = movers.get("links", [])
	var moves: Array = []
	for link in links:
		for club_id in link["to_top"]:
			moves.append([str(club_id), str(link["top"])])
		for club_id in link["to_bottom"]:
			moves.append([str(club_id), str(link["bottom"])])
	var needed: Array = []
	for move in moves:
		if LeaguePyramid.competition_of(str(move[0])) != str(move[1]):
			needed.append(move)
	if needed.is_empty():
		movers["applied"] = false
		return true
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for move in needed:
		_move_keeping_cups(str(move[0]), str(move[1]))
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	movers["applied"] = true
	_settle_greek_drop(season, links, movers)
	return true


static func _move_keeping_cups(club_id: String, competition_id: String) -> void:
	PLDatabase.execute("DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ? "
		+ "AND competition_id NOT IN (SELECT id FROM competition "
		+ "WHERE json_extract(rules, '$.kind') IN ('cup', 'supercup'));", [club_id])
	PLDatabase.execute("INSERT OR REPLACE INTO competition_member (competition_id, member_kind, "
		+ "member_id, role) VALUES (?, 'club', ?, 'member');", [competition_id, club_id])
	PLDatabase.execute("UPDATE club SET competition_id = ? WHERE id = ?;", [competition_id, club_id])


static func _settle_greek_drop(season: LeagueSeason, links: Array, movers: Dictionary) -> void:
	for link in links:
		if str((link as Dictionary).get("top", "")) != GreeceBTeams.FIRST:
			continue
		var gre_drop := GreeceBTeams.resolve(season)
		if not gre_drop.is_empty():
			movers["gre_b_drop"] = gre_drop
