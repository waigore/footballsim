class_name LeagueItalyPyramid
extends RefCounted


const ITA_META := "ita_dropped"
const ITA_LABEL := "SENIOR ENTERED THE TIER"
const SA := "SA"
const SB := "SB"
const SC3 := "SC3"
const SD := "SD"


static func eligible(club_id: String, target: String, parent_tier: String = "") -> bool:
	if not ReserveBTeams.is_filial(club_id):
		return true
	if target == SA:
		return false
	if parent_tier == "":
		var senior := ReserveBTeams.senior_of(club_id)
		if senior == "":
			return false
		parent_tier = _current_tier(senior)
	return _rank(parent_tier) >= 0 and _rank(parent_tier) < _rank(target)


static func promotion_block_reason(club_id: String, parent_tier: String = "") -> String:
	var senior := ReserveBTeams.senior_of(club_id)
	var tier := parent_tier
	if tier == "" and senior != "":
		tier = _current_tier(senior)
	var label := tier
	if tier != "":
		var row := PLRepository.shared().competition(tier)
		label = str(row.get("short_name", row.get("name", tier))).to_upper()
	return ("U23 · %s CANNOT PROMOTE WHILE ITS PARENT %s IS IN %s "
		+ "· THE PLACE PASSES TO THE NEXT ELIGIBLE CLUB") % [
		LeagueUefa.club_name(club_id).to_upper(), LeagueUefa.club_name(senior).to_upper(),
		label]


static func _rank(tier: String) -> int:
	if tier == "" or LeagueTiers.country_of(tier) != "Italy":
		return -1
	return LeagueTiers.tier_of(tier)


static func group_eligible(season: LeagueSeason, competition_id: String, rules: Dictionary,
		parent_tiers: Dictionary) -> Array:
	var target := LeagueTiers.above(competition_id)
	var out: Array = []
	for group in LeagueGroups.groups_of(competition_id):
		var table := LeagueGroups.table(competition_id, str(group))
		var slot := 0
		for raw in table:
			var row: Dictionary = raw
			var club := str(row["club_id"])
			var parent_tier := ""
			if ReserveBTeams.is_filial(club) and not parent_tiers.is_empty():
				var senior := ReserveBTeams.senior_of(club)
				if parent_tiers.has(senior):
					parent_tier = str(parent_tiers[senior])
			if not eligible(club, target, parent_tier):
				continue
			out.append({
				"club_id": club, "name": str(row.get("club_name", "")),
				"points": int(row.get("points", 0)), "gf": int(row.get("gf", 0)),
				"ga": int(row.get("ga", 0)), "group": str(group),
				"group_position": int(row.get("position", 0)), "slot": slot,
			})
			slot += 1
	return out


static func automatic(season: LeagueSeason, competition_id: String, rules: Dictionary,
		parent_tiers: Dictionary = {}) -> Array:
	var out: Array = []
	if season == null or season.save == null or not LeagueGroups.grouped(rules):
		return out
	if parent_tiers.is_empty():
		parent_tiers = base_parent_tiers(season, season.save.actives)
	var up := int(rules.get("promotion_places", 1))
	for raw in group_eligible(season, competition_id, rules, parent_tiers):
		var seed: Dictionary = raw
		if int(seed["slot"]) < up:
			out.append(str(seed["club_id"]))
	return out


static func base_parent_tiers(season: LeagueSeason, active: Array) -> Dictionary:
	var out := {}
	if season == null or season.save == null or season.record == null:
		return out
	var sa_rules := season.save.rules_for(SA)
	var sa_down := _bottom(season, SA, int(sa_rules.get("relegation_places", 0)))
	for raw in _single(season, SA):
		var club := str((raw as Dictionary)["club_id"])
		if PLRepository.competition_of(club) != SA:
			continue
		out[club] = SB if sa_down.has(club) else SA
	if not active.has(SB):
		return out
	var sb_up := _sb_promotions(season, active)
	var sb_down := _sb_relegations(season, active)
	for raw in _single(season, SB):
		var club := str((raw as Dictionary)["club_id"])
		if PLRepository.competition_of(club) != SB:
			continue
		if sb_up.has(club):
			out[club] = SA
		elif sb_down.has(club):
			out[club] = SC3
		else:
			out[club] = SB
	return out


static func parent_tiers(season: LeagueSeason, active: Array,
		playouts: Array = []) -> Dictionary:
	var base := base_parent_tiers(season, active)
	if not active.has(SC3):
		return base
	var play: Array = playouts if not playouts.is_empty() \
		else LeagueItalyLadder.playouts(season)
	return _apply_sc3_next(base, _sc3_moves(season, active, base, play))


static func _apply_sc3_next(base: Dictionary, sc3: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	var up: Array = sc3.get("up", [])
	var down: Array = sc3.get("down", [])
	for group in LeagueGroups.groups_of(SC3):
		for raw in LeagueGroups.table(SC3, str(group)):
			var club := str((raw as Dictionary)["club_id"])
			if up.has(club):
				out[club] = SB
			elif down.has(club):
				out[club] = SD
			else:
				out[club] = SC3
	return out


static func links(season: LeagueSeason, active: Array, playouts: Array = []) -> Array:
	var out: Array = []
	if season == null or season.save == null or season.record == null:
		return out
	if season.record.fixtures.unplayed() > 0:
		return out
	var play: Array = playouts if not playouts.is_empty() \
		else LeagueItalyLadder.playouts(season)
	var base := base_parent_tiers(season, active)
	var sc3 := {}
	var full := base
	if active.has(SC3):
		sc3 = _sc3_moves(season, active, base, play)
		full = _apply_sc3_next(base, sc3)
	if active.has(SB) and active.has(SC3):
		_add_link(out, SB, SC3, sc3.get("up", []), _sb_relegations(season, active),
			str(sc3.get("winner", "")))
	if active.has(SC3) and active.has(SD):
		var sd_up := automatic(season, SD, season.save.rules_for(SD), full)
		_add_link(out, SC3, SD, sd_up, sc3.get("down", []), "")
	return out


static func _sc3_moves(season: LeagueSeason, active: Array, parent_tiers: Dictionary,
		playouts: Array) -> Dictionary:
	var out := {"up": [], "down": [], "winner": ""}
	if not active.has(SC3):
		return out
	var rules := season.save.rules_for(SC3)
	var up: Array = automatic(season, SC3, rules, parent_tiers)
	var bracket := {}
	if LeagueItalyLadder.format(rules):
		bracket = LeagueItalyLadder.build(season, SC3, rules, parent_tiers)
	var winner := str(bracket.get("winner_club_id", ""))
	if winner != "" and not up.has(winner):
		up.append(winner)
	var down: Array = _group_bottom(season, SC3, rules)
	for raw in playouts:
		var loser := str((raw as Dictionary).get("relegated_club_id", ""))
		if loser != "" and not down.has(loser):
			down.append(loser)
	out["up"] = up
	out["down"] = down
	out["winner"] = winner
	return out


static func _sb_promotions(season: LeagueSeason, active: Array) -> Array:
	var out: Array = []
	if not active.has(SA) or not active.has(SB):
		return out
	var rules := season.save.rules_for(SB)
	var up := int(rules.get("promotion_places", 0))
	for raw in _single(season, SB):
		if out.size() >= up:
			break
		var club := str((raw as Dictionary)["club_id"])
		if not eligible(club, SA):
			continue
		out.append(club)
	var bracket := LeaguePlayoffs.build(season, SB)
	if not bracket.is_empty():
		var winner := str(bracket.get("winner_club_id", ""))
		if winner != "" and not out.has(winner):
			out.append(winner)
	return out


static func _sb_relegations(season: LeagueSeason, active: Array) -> Array:
	var out: Array = []
	if not active.has(SB) or not active.has(SC3):
		return out
	var rules := season.save.rules_for(SB)
	var rows := _single(season, SB)
	var down := int(rules.get("relegation_places", 0))
	for i in range(maxi(rows.size() - down, 0), rows.size()):
		out.append(str((rows[i] as Dictionary)["club_id"]))
	var tie := LeagueSerieB.playout(season, SB, rules)
	var loser := str(tie.get("relegated_club_id", ""))
	if loser != "" and not out.has(loser):
		out.append(loser)
	return out


static func _group_bottom(season: LeagueSeason, competition_id: String,
		rules: Dictionary) -> Array:
	var out: Array = []
	var down := int(rules.get("relegation_places", 0))
	for group in LeagueGroups.groups_of(competition_id):
		var table := LeagueGroups.table(competition_id, str(group))
		for i in range(maxi(table.size() - down, 0), table.size()):
			out.append(str((table[i] as Dictionary)["club_id"]))
	return out


static func _single(season: LeagueSeason, competition_id: String) -> Array:
	return season.record.standings.table(competition_id)


static func _bottom(season: LeagueSeason, competition_id: String, count: int) -> Array:
	var out: Array = []
	if count <= 0:
		return out
	var rows := _single(season, competition_id)
	for i in range(maxi(rows.size() - count, 0), rows.size()):
		out.append(str((rows[i] as Dictionary)["club_id"]))
	return out


static func _add_link(out: Array, top: String, bottom: String, to_top: Array,
		to_bottom: Array, playoff: String) -> void:
	if to_top.is_empty() or to_bottom.is_empty():
		return
	var move := mini(to_top.size(), to_bottom.size())
	out.append({
		"top": top, "bottom": bottom, "to_top": to_top.slice(0, move),
		"to_bottom": to_bottom.slice(0, move), "playoff": playoff,
	})


static func resolve_filials(season: LeagueSeason) -> Array:
	var found: Array = []
	if season == null or season.save == null or season.record == null:
		return found
	if not season.save.ensure_open() or season.record.fixtures.unplayed() > 0:
		return found
	var actives: Array = season.save.actives
	var rows: Array = PLDatabase.rows(
		"SELECT id, competition_id, reserve_of, region FROM club "
		+ "WHERE reserve_of <> '' AND stub = 0 ORDER BY id;", [])
	var meta_names: Array = str(season.save.meta.get(ITA_META, "")).split(",", false)
	var changed := false
	var expelled: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var filial := str(row["id"])
		var tier := str(row["competition_id"])
		if not actives.has(tier) or LeagueTiers.country_of(tier) != "Italy":
			continue
		var senior := str(row["reserve_of"])
		if senior == "" or _current_tier(senior) != tier:
			continue
		var below := LeagueTiers.below(tier)
		var entry := {"club": filial, "senior": senior, "from": tier, "reason": ITA_LABEL}
		if tier == SD:
			LeagueMembership.clear_club(filial)
			var stub := _activate_stub(str(row.get("region", "")))
			expelled.append([filial])
			entry["to"] = SD
			entry["activated"] = stub
			found.append(entry)
			changed = true
		elif below != "" and actives.has(below):
			var replacement := _best_replacement(season, below, tier)
			LeagueMembership.move_club(filial, below)
			if replacement != "":
				LeagueMembership.move_club(replacement, tier)
			entry["to"] = below
			entry["replacement"] = replacement
			found.append(entry)
			changed = true
		else:
			continue
		if not meta_names.has(filial):
			meta_names.append(filial)
	if not expelled.is_empty():
		PLDatabase.update_many("UPDATE club SET stub = 1 WHERE id = ?;", expelled)
	if changed:
		season.save.put_meta(ITA_META, ",".join(PackedStringArray(meta_names)))
		PLRepository.shared().invalidate()
	return found


static func _best_replacement(season: LeagueSeason, below: String, upper: String) -> String:
	var pool: Array = []
	for raw in _candidate_rows(season, below):
		var row: Dictionary = raw
		var club := str(row["club_id"])
		if _current_tier(club) != below:
			continue
		pool.append(row)
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("points", 0)) != int(b.get("points", 0)):
			return int(a.get("points", 0)) > int(b.get("points", 0))
		var gd_a := int(a.get("gf", 0)) - int(a.get("ga", 0))
		var gd_b := int(b.get("gf", 0)) - int(b.get("ga", 0))
		if gd_a != gd_b:
			return gd_a > gd_b
		if int(a.get("gf", 0)) != int(b.get("gf", 0)):
			return int(a.get("gf", 0)) > int(b.get("gf", 0))
		if str(a.get("group", "")) != str(b.get("group", "")):
			return str(a.get("group", "")) < str(b.get("group", ""))
		return str(a["club_id"]) < str(b["club_id"])
	)
	for raw in pool:
		var club := str((raw as Dictionary)["club_id"])
		if eligible(club, upper):
			return club
	return ""


static func _candidate_rows(season: LeagueSeason, competition_id: String) -> Array:
	var out: Array = []
	var rules := season.save.rules_for(competition_id)
	if LeagueGroups.grouped(rules):
		for group in LeagueGroups.groups_of(competition_id):
			for raw in LeagueGroups.table(competition_id, str(group)):
				var cell: Dictionary = (raw as Dictionary).duplicate()
				cell["group"] = str(group)
				out.append(cell)
		return out
	for raw in season.record.standings.table(competition_id):
		var cell: Dictionary = (raw as Dictionary).duplicate()
		cell["group"] = str(cell.get("group", ""))
		out.append(cell)
	return out


static func _activate_stub(region: String) -> String:
	var rows: Array = PLDatabase.rows(
		"SELECT id, region FROM club WHERE competition_id = 'SD' AND stub = 1 "
		+ "AND reserve_of = '' ORDER BY id;", [])
	var pick := ""
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("region", "")) == region:
			pick = str(row["id"])
			break
	if pick == "" and not rows.is_empty():
		pick = str((rows[0] as Dictionary)["id"])
	if pick == "":
		return ""
	PLDatabase.execute("UPDATE club SET stub = 0, tier = 0 WHERE id = ?;", [pick])
	LeagueMembership.add_roles([[SD, pick, "member"]], false)
	return pick


static func _current_tier(club_id: String) -> String:
	return PLRepository.competition_of(club_id)
