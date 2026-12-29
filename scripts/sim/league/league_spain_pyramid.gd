class_name LeagueSpainPyramid
extends RefCounted


const TOP := "LL2"
const MID := "LL3"
const LOW := "LL4"


static func grouped_tier(competition_id: String) -> bool:
	return competition_id == MID or competition_id == LOW


static func is_filial(club_id: String) -> bool:
	return ReserveBTeams.is_filial(club_id)


static func links(season: LeagueSeason, active: Array) -> Array:
	var out: Array = []
	for pair in [[TOP, MID], [MID, LOW]]:
		var top := str(pair[0])
		var bottom := str(pair[1])
		if not active.has(top) or not active.has(bottom):
			continue
		var link := _link(season, top, bottom)
		if not link.is_empty():
			out.append(link)
	return out


static func _link(season: LeagueSeason, top: String, bottom: String) -> Dictionary:
	if season == null or season.record == null or season.save == null:
		return {}
	var lower_rules := season.save.rules_for(bottom)
	var up := automatic(bottom, lower_rules)
	var bracket := LeagueSpainLadder.build(season, bottom, lower_rules)
	var winners: Array = bracket.get("promoted", []) if not bracket.is_empty() else []
	for club_id in winners:
		if not up.has(str(club_id)):
			up.append(str(club_id))
	var down := relegated(top, season.save.rules_for(top))
	if up.is_empty() and down.is_empty():
		return {}
	var move := mini(up.size(), down.size())
	return {
		"top": top, "bottom": bottom,
		"to_top": up.slice(0, move), "to_bottom": down.slice(0, move),
		"playoff": str(winners[0]) if not winners.is_empty() else "",
	}


static func automatic(competition_id: String, rules: Dictionary) -> Array:
	var out: Array = []
	var up := int(rules.get("promotion_places", 1))
	if LeagueGroups.grouped(rules):
		for group_id in LeagueGroups.groups_of(competition_id):
			var table := LeagueGroups.table(competition_id, str(group_id))
			var taken := 0
			var index := 0
			while taken < up and index < table.size():
				var row: Dictionary = table[index]
				index += 1
				if is_filial(str(row["club_id"])):
					continue
				taken += 1
				out.append(str(row["club_id"]))
		return out
	var table := _single(competition_id)
	var taken := 0
	for row in table:
		if taken >= up:
			break
		if is_filial(str(row["club_id"])):
			continue
		taken += 1
		out.append(str(row["club_id"]))
	return out


static func relegated(competition_id: String, rules: Dictionary) -> Array:
	var out: Array = []
	var down := int(rules.get("relegation_places", 0))
	if down <= 0:
		return out
	if LeagueGroups.grouped(rules):
		for group_id in LeagueGroups.groups_of(competition_id):
			var table := LeagueGroups.table(competition_id, str(group_id))
			for i in range(maxi(table.size() - down, 0), table.size()):
				out.append(str((table[i] as Dictionary)["club_id"]))
		return out
	var table := _single(competition_id)
	for i in range(maxi(table.size() - down, 0), table.size()):
		out.append(str((table[i] as Dictionary)["club_id"]))
	return out


static func _single(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT t.club_id AS club_id, t.points AS points, t.gf AS gf, t.ga AS ga, "
			+ "c.name AS club_name, c.reserve_of AS reserve_of FROM league_table t "
			+ "JOIN club c ON c.id = t.club_id WHERE t.competition_id = ? "
			+ "ORDER BY t.points DESC, (t.gf - t.ga) DESC, t.gf DESC, c.name ASC;",
			[competition_id]):
		(out as Array).append({"club_id": str(row["club_id"]),
			"club_name": str(row["club_name"]),
			"filial": str(row.get("reserve_of", "")) != ""})
	return out


static func filial_clashes(_actives: Array) -> Array:
	var filials := {}
	for row in PLDatabase.rows(
			"SELECT id, competition_id, reserve_of FROM club WHERE reserve_of <> '';", []):
		var tier := str(row["competition_id"])
		if LeagueTiers.country_of(tier) != "Spain":
			continue
		filials[str(row["id"])] = {"senior": str(row["reserve_of"]),
			"tier": tier}
	var out: Array = []
	for filial_id in filials.keys():
		var info: Dictionary = filials[filial_id]
		var senior_id := str(info["senior"])
		if _tier_of(senior_id) == str(info["tier"]):
			out.append({"filial": str(filial_id), "senior": senior_id,
				"tier": str(info["tier"])})
	return out


static func _tier_of(club_id: String) -> String:
	return PLRepository.competition_of(club_id)


static func auto_drop(season: LeagueSeason) -> Array:
	var dropped: Array = []
	var clashes := filial_clashes(season.save.actives if season != null and season.save != null else [])
	for clash in clashes:
		var filial_id := str((clash as Dictionary)["filial"])
		var tier := str((clash as Dictionary)["tier"])
		var below := LeagueTiers.below(tier)
		if below == "":
			continue
		LeaguePyramid.move_club(filial_id, below)
		dropped.append({"club": filial_id, "from": tier, "to": below})
	if not dropped.is_empty():
		PLRepository.shared().invalidate()
	return dropped
