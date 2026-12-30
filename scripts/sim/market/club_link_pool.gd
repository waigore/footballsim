class_name ClubLinkPool
extends RefCounted


static func cfg() -> Dictionary:
	var feeder := MarketRules.section("feeder")
	var pipeline := MarketRules.section("pipeline")
	var kinds: Variant = feeder.get("kinds", {})
	var affiliation: Variant = (kinds as Dictionary).get("affiliation", {}) \
		if kinds is Dictionary else {}
	var fee := int((affiliation as Dictionary).get("annual_fee", 0)) \
		if affiliation is Dictionary else 0
	return {
		"new_per_season": MarketRules.count("feeder", "ai_new_per_season", 2),
		"min_reputation": MarketRules.count("feeder", "ai_min_reputation", 60),
		"max_parent": MarketRules.count("feeder", "ai_max_parent_links", 2),
		"max_feeder": MarketRules.count("feeder", "ai_max_feeder_parents", 1),
		"min_gap": MarketRules.count("feeder", "ai_min_reputation_gap", 12),
		"cooldown_days": MarketRules.count("feeder", "ai_cooldown_days", 1095),
		"cooldown_penalty": MarketRules.number("feeder", "ai_cooldown_penalty", 20.0),
		"second_link_penalty": MarketRules.number("feeder", "ai_second_link_penalty", 25.0),
		"fit_corridor": MarketRules.number("feeder", "ai_score_fit_corridor", 40.0),
		"fit_bridge": MarketRules.number("feeder", "ai_score_fit_bridge", 30.0),
		"fit_domestic": MarketRules.number("feeder", "ai_score_fit_domestic", 35.0),
		"rep_gap_weight": MarketRules.number("feeder", "ai_score_rep_gap_weight", 0.5),
		"rep_gap_cap": MarketRules.number("feeder", "ai_score_rep_gap_cap", 40.0),
		"headroom_weight": MarketRules.number("feeder", "ai_score_parent_headroom_weight", 1.0),
		"headroom_cap": MarketRules.number("feeder", "ai_score_parent_headroom_cap", 12.0),
		"need_weight": MarketRules.number("feeder", "ai_score_parent_need_weight", 1.0),
		"young_target": MarketRules.number("feeder", "ai_parent_young_target", 4.0),
		"youth_weight": MarketRules.number("feeder", "ai_score_feeder_youth_weight", 2.0),
		"youth_cap": MarketRules.number("feeder", "ai_feeder_youth_cap", 5.0),
		"cash_weight": MarketRules.number("feeder", "ai_score_feeder_cash_weight", 0.5),
		"cash_cap": MarketRules.number("feeder", "ai_score_feeder_cash_cap", 12.0),
		"affiliation_score": MarketRules.number("feeder", "ai_affiliation_score", 60.0),
		"pact_score": MarketRules.number("feeder", "ai_pact_score", 35.0),
		"affiliation_cash_multiple": MarketRules.number("feeder",
			"ai_affiliation_cash_multiple", 2.0),
		"parent_shortlist": MarketRules.count("feeder", "ai_parent_shortlist", 12),
		"affiliation_fee": fee,
		"prospect_max_age": MarketRules.count("pipeline", "prospect_max_age", 21),
		"south_america": _strings(pipeline.get("south_america", [])),
		"europe": _strings(pipeline.get("europe", [])),
		"bridge_leagues": _strings(pipeline.get("bridge_leagues", [])),
		"corridors": pipeline.get("corridors", {}) if pipeline.get("corridors", {}) \
			is Dictionary else {},
	}


static func pipeline() -> Dictionary:
	return MarketRules.section("pipeline")


static func tier_of(competition_id: String) -> int:
	return LeagueTiers.tier_of(competition_id)


static func _strings(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item in raw:
			out.append(str(item))
	return out


static func news_kind(kind: String, formed: bool) -> String:
	if kind == ClubLinks.AFFILIATION:
		return MarketNews.LINK_AFFILIATION_FORMED if formed \
			else MarketNews.LINK_AFFILIATION_ENDED
	return MarketNews.LINK_PACT_FORMED if formed else MarketNews.LINK_PACT_ENDED


static func contexts(ids: Array, save: LeagueSave = null) -> Dictionary:
	var unique: Array = []
	for raw in ids:
		var id := str(raw)
		if id != "" and not unique.has(id):
			unique.append(id)
	if unique.is_empty():
		return {}
	var clubs := _club_rows(unique)
	var finance := _finance_map()
	var active_save: LeagueSave = save if save != null else LeagueSave.current
	var out := {}
	for id in unique:
		var row: Dictionary = clubs.get(id, {})
		if row.is_empty():
			continue
		out[id] = _context(id, row, finance.get(id, {}), active_save)
	return out


static func reputation(club_id: String, save: LeagueSave = null) -> int:
	var found := contexts([club_id], save)
	return int((found.get(club_id, {}) as Dictionary).get("reputation", 0))


static func _club_rows(ids: Array) -> Dictionary:
	var out := {}
	if PLDatabase.get_db() == null or not PLDatabase.table_exists("club"):
		return out
	for row in PLDatabase.rows(
			"SELECT id, country, competition_id, capacity FROM club ORDER BY id;"):
		var id := str(row.get("id", ""))
		if ids.has(id):
			out[id] = row
	return out


static func _finance_map() -> Dictionary:
	var out := {}
	if PLDatabase.get_db() == null or not PLDatabase.table_exists("club_finance"):
		return out
	for row in PLDatabase.rows("SELECT club_id, cash, reputation FROM club_finance;"):
		out[str(row.get("club_id", ""))] = row
	return out


static func _context(id: String, row: Dictionary, finance: Dictionary,
		save: LeagueSave) -> Dictionary:
	var competition := str(row.get("competition_id", ""))
	var has_finance := not finance.is_empty()
	var rep := 0
	var cash := 0
	if has_finance:
		rep = int(finance.get("reputation", 0))
		cash = int(finance.get("cash", 0))
	else:
		var revenue := MarketWages.revenue_anchor(row)
		var clubs := 20
		if save != null:
			clubs = int(save.rules_for(competition).get("clubs", 20))
		rep = MarketPurse.reputation(revenue, 0, clubs)
		cash = MarketPurse.opening(revenue, competition, clubs)
	return {"id": id, "country": str(row.get("country", "")),
		"competition_id": competition, "tier": LeagueTiers.tier_of(competition),
		"reputation": rep, "cash": cash, "has_finance": has_finance, "young": 0,
		"parent_links": 0, "feeder_links": 0, "cooling": false}

