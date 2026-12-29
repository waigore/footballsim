class_name ItalianProjection
extends RefCounted


const BLOCK_MARKER := "NO PROMOTION"


static func rule_notes(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Italy":
		return []
	var out: Array = []
	if competition_id == "SC3":
		out.append("1ST OF EACH GROUP PROMOTED TO SERIE B · 3 UP")
		out.append("2ND–5TH OF EACH GROUP · 12-CLUB PLAY-OFF FOR 1 PLACE")
		if LeagueItalyLadder.format(rules):
			out.append("SEEDS 1–4 BYE TO QUARTER-FINALS · ROUND 1 5v12 6v11 7v10 8v9")
			out.append("TWO LEGS · HIGHER SEED HOSTS RETURN")
			out.append("LEVEL AGGREGATE → HIGHER SEED · NO PENALTIES")
		out.append("20TH OF EACH GROUP RELEGATED TO SERIE D · 3 DOWN")
		out.append("16TH V 19TH AND 17TH V 18TH PLAY-OUTS · TWO LEGS")
		out.append("2 LOSERS PER GROUP · 6 DOWN THROUGH THE PLAY-OUTS")
		out.append("U23 SIDES · NEVER SERIE A · NEVER THEIR PARENT'S TIER")
		out.append("U23 SIDES · EXCLUDED FROM COPPA ITALIA · PLACE PASSES DOWN")
		out.append("COPPA ITALIA PRELIMINARY · 4 LIVE SERIE C QUALIFIERS")
	if competition_id == "SD":
		out.append("1ST OF EACH GROUP PROMOTED TO SERIE C · 9 UP")
		out.append("CLOSED FLOOR · BOTTOM TWO OF EACH GROUP READ RELEGATED AND STAY")
		out.append("U23 SIDES · NEVER SERIE A · NEVER THEIR PARENT'S TIER")
		out.append("U23 SIDES · EXCLUDED FROM COPPA ITALIA")
	return out


static func table(season: LeagueSeason, competition_id: String, rows: Array,
		rules: Dictionary) -> Dictionary:
	var empty := {"zones": {}, "markers": {}, "notice": "", "blocked": []}
	if season == null or season.save == null \
			or LeagueTiers.country_of(competition_id) != "Italy" \
			or not LeagueGroups.grouped(rules):
		return empty
	var first := str((rows[0] as Dictionary).get("club_id", "")) if not rows.is_empty() else ""
	var last := str((rows[rows.size() - 1] as Dictionary).get("club_id", "")) \
		if not rows.is_empty() else ""
	var key := CompetitionProjectionMemo.key(season,
		"italian_table|%s|%d|%s|%s" % [competition_id, rows.size(), first, last])
	var found := CompetitionProjectionMemo.hit("italian_table", key)
	if not found.is_empty():
		return found
	return CompetitionProjectionMemo.keep("italian_table", key,
		_read(season, competition_id, rows, rules))


static func _read(season: LeagueSeason, competition_id: String, rows: Array,
		rules: Dictionary) -> Dictionary:
	var target := LeagueTiers.above(competition_id)
	var active := season.save.actives
	var parent_tiers := LeagueItalyPyramid.base_parent_tiers(season, active)
	if _needs_full_tiers(rows, parent_tiers):
		parent_tiers = LeagueItalyPyramid.parent_tiers(season, active)
	var zones := {}
	var markers := {}
	var blocked: Array = []
	var reasons: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		var zone := LeagueRules.zone(int(row.get("position", 0)), rules)
		if bool(row.get("filial", false)) or str(row.get("club_reserve_of", "")) != "":
			var parent_tier := str(parent_tiers.get(str(row.get("club_reserve_of", "")), ""))
			if not LeagueItalyPyramid.eligible(club, target, parent_tier):
				markers[club] = BLOCK_MARKER
				blocked.append(club)
				if zone == "promotion" or zone == "playoff" or zone == "barrage":
					zone = ""
				reasons.append(LeagueItalyPyramid.promotion_block_reason(club, parent_tier))
		zones[club] = zone
	return {"zones": zones, "markers": markers, "notice": " · ".join(
		PackedStringArray(reasons)), "blocked": blocked}


static func _needs_full_tiers(rows: Array, parent_tiers: Dictionary) -> bool:
	for raw in rows:
		var row: Dictionary = raw
		if bool(row.get("filial", false)) or str(row.get("club_reserve_of", "")) != "":
			if not parent_tiers.has(str(row.get("club_reserve_of", ""))):
				return true
	return false
