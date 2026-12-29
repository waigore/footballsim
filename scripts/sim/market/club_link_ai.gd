class_name ClubLinkAi
extends RefCounted


const SEED_SALT := 61
const SEED_PREFIX := "club_link"


static func form(save: LeagueSave, season_index: int, date: String) -> int:
	if save == null or not ClubLinks.available() or date == "":
		return 0
	var config := ClubLinkPool.cfg()
	var quota := int(config["new_per_season"]) - _formed_today(date)
	if quota <= 0:
		return 0
	var pool := _pool(save, date, config)
	var candidates := _candidates(save, season_index, pool, config)
	if candidates.is_empty():
		return 0
	var parent_counts := _counts(pool["clubs"], "parent_links")
	var feeder_counts := _counts(pool["clubs"], "feeder_links")
	var available_cash := {}
	for id in pool["clubs"].keys():
		var club: Dictionary = (pool["clubs"] as Dictionary)[id]
		available_cash[id] = float(club.get("cash", 0))
	var formed := 0
	for raw in candidates:
		if formed >= quota:
			break
		var pair: Dictionary = raw
		var parent_id := str(pair["parent_id"])
		var feeder_id := str(pair["feeder_id"])
		if int(parent_counts.get(parent_id, 0)) >= int(config["max_parent"]):
			continue
		if int(feeder_counts.get(feeder_id, 0)) >= int(config["max_feeder"]):
			continue
		var parent: Dictionary = (pool["clubs"] as Dictionary).get(parent_id, {})
		var feeder: Dictionary = (pool["clubs"] as Dictionary).get(feeder_id, {})
		var kind := _pick_kind(float(pair["base"]), parent, feeder,
			float(available_cash.get(parent_id, 0)), config)
		if kind == "":
			continue
		var out := ClubLinks.forge(parent_id, feeder_id, kind, {}, date, "ai")
		if not bool(out.get("ok", false)):
			continue
		parent_counts[parent_id] = int(parent_counts.get(parent_id, 0)) + 1
		feeder_counts[feeder_id] = int(feeder_counts.get(feeder_id, 0)) + 1
		if kind == ClubLinks.AFFILIATION:
			available_cash[parent_id] = float(available_cash.get(parent_id, 0)) \
				- float(config["affiliation_fee"])
		MarketNewsWrite.club_link(ClubLinkPool.news_kind(kind, true), parent_id, feeder_id, date)
		formed += 1
	return formed


static func _formed_today(date: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_link WHERE origin = 'ai' AND created_on = ?;",
		[date]).get("n", 0))


static func _counts(clubs: Dictionary, key: String) -> Dictionary:
	var out := {}
	for id in clubs.keys():
		out[id] = int((clubs[id] as Dictionary).get(key, 0))
	return out


static func _pool(save: LeagueSave, date: String, config: Dictionary) -> Dictionary:
	var active_comps := {}
	for cid in save.actives:
		active_comps[str(cid)] = true
	var finance := ClubLinkPool._finance_map()
	var clubs := {}
	for row in PLDatabase.rows(
			"SELECT id, country, competition_id, capacity FROM club "
			+ "WHERE stub = 0 ORDER BY id;"):
		var comp := str(row.get("competition_id", ""))
		if not active_comps.has(comp):
			continue
		var id := str(row.get("id", ""))
		clubs[id] = ClubLinkPool._context(id, row, finance.get(id, {}), save)
	_attach_links(clubs)
	var cooldown_pairs := _attach_cooldown(clubs, date, config)
	_attach_youth(clubs, config)
	var pairs := {}
	if ClubLinks.available():
		for row in ClubLinks.active():
			pairs[ClubLinks.pair_key(str(row.get("parent_club_id", "")),
				str(row.get("feeder_club_id", "")))] = true
	return {"clubs": clubs, "pairs": pairs, "cooldown_pairs": cooldown_pairs}


static func _attach_links(clubs: Dictionary) -> void:
	if not ClubLinks.available():
		return
	for row in ClubLinks.active():
		var parent := str(row.get("parent_club_id", ""))
		var feeder := str(row.get("feeder_club_id", ""))
		if clubs.has(parent):
			(clubs[parent] as Dictionary)["parent_links"] = \
				int((clubs[parent] as Dictionary)["parent_links"]) + 1
		if clubs.has(feeder):
			(clubs[feeder] as Dictionary)["feeder_links"] = \
				int((clubs[feeder] as Dictionary)["feeder_links"]) + 1


static func _attach_cooldown(clubs: Dictionary, date: String, config: Dictionary) -> Dictionary:
	var pairs := {}
	if not ClubLinks.available():
		return pairs
	var threshold := FixtureCalendar.add_days(date, -int(config["cooldown_days"]))
	for row in PLDatabase.rows(
			"SELECT parent_club_id, feeder_club_id FROM club_link "
			+ "WHERE status = 'ended' AND origin = 'ai' AND ended_on >= ?;", [threshold]):
		var parent := str(row.get("parent_club_id", ""))
		var feeder := str(row.get("feeder_club_id", ""))
		pairs[ClubLinks.pair_key(parent, feeder)] = true
		for id in [parent, feeder]:
			if clubs.has(id):
				(clubs[id] as Dictionary)["cooling"] = true
	return pairs


static func _attach_youth(clubs: Dictionary, config: Dictionary) -> void:
	var max_age := int(config["prospect_max_age"])
	var seen := {}
	for id in clubs.keys():
		seen[str((clubs[id] as Dictionary).get("competition_id", ""))] = true
	var competitions: Array = seen.keys()
	if competitions.is_empty():
		return
	var medians := {}
	for raw in competitions:
		medians[str(raw)] = MarketNeeds.tier_median(str(raw))
	var marks := ",".join(PackedStringArray(competitions.map(
		func(_c) -> String: return "?")))
	var args: Array = competitions.duplicate()
	args.append(max_age)
	var counts := {}
	for row in PLDatabase.rows(
			"SELECT p.club_id AS club_id, p.ovr AS ovr, c.competition_id AS competition_id "
			+ "FROM player p JOIN club c ON c.id = p.club_id WHERE c.stub = 0 "
			+ "AND c.competition_id IN (%s) AND p.age BETWEEN 1 AND ?" % marks
			+ PlayerRoster.senior() + ";", args):
		var id := str(row.get("club_id", ""))
		if not clubs.has(id):
			continue
		var competition := str(row.get("competition_id", ""))
		if int(row.get("ovr", 0)) < int(medians.get(competition, 0)):
			continue
		counts[id] = int(counts.get(id, 0)) + 1
	for id in counts.keys():
		if clubs.has(id):
			(clubs[id] as Dictionary)["young"] = int(counts[id])


static func _candidates(save: LeagueSave, season_index: int, pool: Dictionary,
		config: Dictionary) -> Array:
	var clubs: Dictionary = pool["clubs"]
	var parents_by_country := {}
	var feeders: Array = []
	for id in clubs.keys():
		var club: Dictionary = clubs[id]
		if int(club.get("feeder_links", 0)) < int(config["max_feeder"]):
			feeders.append(club)
		if int(club.get("reputation", 0)) >= int(config["min_reputation"]) \
				and int(club.get("parent_links", 0)) < int(config["max_parent"]):
			var country := str(club.get("country", ""))
			var bucket: Array = parents_by_country.get(country, [])
			bucket.append(club)
			parents_by_country[country] = bucket
	var seed_value := absi(int(str(save.meta.get("seed", "0"))))
	var ranked: Array = []
	for raw in feeders:
		var feeder: Dictionary = raw
		var shortlist := _shortlist(feeder, parents_by_country, config, pool)
		for item in shortlist:
			var parent: Dictionary = (item as Dictionary)["parent"]
			var pre := float((item as Dictionary)["pre"])
			var base := _base(feeder, pre, config)
			if _pick_kind(base, parent, feeder, float(parent.get("cash", 0)), config) == "":
				continue
			var key := "%s|%d|%s|%s" % [SEED_PREFIX, season_index, str(parent["id"]),
				str(feeder["id"])]
			ranked.append({"parent_id": str(parent["id"]), "feeder_id": str(feeder["id"]),
				"parent_rep": int(parent.get("reputation", 0)),
				"feeder_rep": int(feeder.get("reputation", 0)), "base": base,
				"rank": base + MarketSeed.unit(seed_value, key, SEED_SALT)})
	ranked.sort_custom(_rank_first)
	return ranked


static func _shortlist(feeder: Dictionary, parents_by_country: Dictionary,
		config: Dictionary, pool: Dictionary) -> Array:
	var fits := _fit_parents(feeder, parents_by_country, config)
	var out: Array = []
	for raw in fits:
		var parent: Dictionary = raw
		var gap := int(parent.get("reputation", 0)) - int(feeder.get("reputation", 0))
		if int(parent.get("reputation", 0)) < int(config["min_reputation"]) \
				or gap < int(config["min_gap"]):
			continue
		var pair_key := ClubLinks.pair_key(str(parent["id"]), str(feeder["id"]))
		if (pool["pairs"] as Dictionary).has(pair_key) \
				or (pool["cooldown_pairs"] as Dictionary).has(pair_key):
			continue
		var pre := _pre(parent, feeder, str(parent.get("fit", "")), gap, config)
		out.append({"parent": parent, "pre": pre})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := float(a.get("pre", 0.0))
		var right := float(b.get("pre", 0.0))
		if left != right:
			return left > right
		var lp := int((a.get("parent", {}) as Dictionary).get("reputation", 0))
		var rp := int((b.get("parent", {}) as Dictionary).get("reputation", 0))
		if lp != rp:
			return lp > rp
		return str((a.get("parent", {}) as Dictionary).get("id", "")) \
			< str((b.get("parent", {}) as Dictionary).get("id", "")))
	return out.slice(0, int(config["parent_shortlist"]))


static func _fit_parents(feeder: Dictionary, parents_by_country: Dictionary,
		config: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	var feeder_country := str(feeder.get("country", ""))
	var feeder_comp := str(feeder.get("competition_id", ""))
	var feeder_tier := int(feeder.get("tier", -1))
	if feeder_tier >= 0:
		for raw in parents_by_country.get(feeder_country, []):
			var parent: Dictionary = (raw as Dictionary).duplicate()
			if int(parent.get("tier", -1)) < 0 or int(parent.get("tier", -1)) >= feeder_tier:
				continue
			parent["fit"] = "domestic"
			seen[str(parent["id"])] = true
			out.append(parent)
	if (config["south_america"] as Array).has(feeder_country):
		var lanes: Variant = (config["corridors"] as Dictionary).get(feeder_country, [])
		for country in ClubLinkPool._strings(lanes):
			for raw in parents_by_country.get(country, []):
				var parent: Dictionary = (raw as Dictionary).duplicate()
				if seen.has(str(parent["id"])):
					continue
				parent["fit"] = "corridor"
				seen[str(parent["id"])] = true
				out.append(parent)
	if (config["bridge_leagues"] as Array).has(feeder_comp):
		for country in config["europe"] as Array:
			if str(country) == feeder_country:
				continue
			for raw in parents_by_country.get(str(country), []):
				var parent: Dictionary = (raw as Dictionary).duplicate()
				if seen.has(str(parent["id"])):
					continue
				parent["fit"] = "bridge"
				seen[str(parent["id"])] = true
				out.append(parent)
	return out


static func _pre(parent: Dictionary, feeder: Dictionary, fit: String, gap: int,
		config: Dictionary) -> float:
	var weight := 0.0
	match fit:
		"domestic":
			weight = float(config["fit_domestic"])
		"corridor":
			weight = float(config["fit_corridor"])
		"bridge":
			weight = float(config["fit_bridge"])
	var rep_term := minf(float(gap), float(config["rep_gap_cap"])) \
		* float(config["rep_gap_weight"])
	var headroom_term := minf(floor(float(parent.get("cash", 0)) / 1000000.0),
		float(config["headroom_cap"])) * float(config["headroom_weight"])
	var need := clampf(float(config["young_target"]) - float(parent.get("young", 0)), 0.0,
		float(config["young_target"]))
	var need_term := need * float(config["need_weight"])
	var penalty := 0.0
	if int(parent.get("parent_links", 0)) >= 1:
		penalty += float(config["second_link_penalty"])
	if bool(parent.get("cooling", false)):
		penalty += float(config["cooldown_penalty"])
	return weight + rep_term + headroom_term + need_term - penalty


static func _base(feeder: Dictionary, pre: float, config: Dictionary) -> float:
	var youth := minf(float(feeder.get("young", 0)), float(config["youth_cap"])) \
		* float(config["youth_weight"])
	var fee := maxf(float(config["affiliation_fee"]) * 2.0, 1.0)
	var ratio := clampf((fee - float(feeder.get("cash", 0))) / fee, 0.0, 1.0)
	var cash_need := clampf(roundf(ratio * float(config["cash_cap"])), 0.0,
		float(config["cash_cap"]))
	var cash_term := cash_need * float(config["cash_weight"])
	var penalty := float(config["cooldown_penalty"]) if bool(feeder.get("cooling", false)) \
		else 0.0
	return pre + youth + cash_term - penalty


static func _pick_kind(base: float, parent: Dictionary, feeder: Dictionary,
		available_cash: float, config: Dictionary) -> String:
	if base >= float(config["affiliation_score"]) and bool(parent.get("has_finance", false)) \
			and bool(feeder.get("has_finance", false)) \
			and available_cash >= float(config["affiliation_fee"]) \
			* float(config["affiliation_cash_multiple"]):
		return ClubLinks.AFFILIATION
	if base >= float(config["pact_score"]):
		return ClubLinks.PACT
	return ""


static func _rank_first(a: Dictionary, b: Dictionary) -> bool:
	var left := float(a.get("rank", 0.0))
	var right := float(b.get("rank", 0.0))
	if left != right:
		return left > right
	if int(a.get("parent_rep", 0)) != int(b.get("parent_rep", 0)):
		return int(a.get("parent_rep", 0)) > int(b.get("parent_rep", 0))
	if int(a.get("feeder_rep", 0)) != int(b.get("feeder_rep", 0)):
		return int(a.get("feeder_rep", 0)) > int(b.get("feeder_rep", 0))
	if str(a.get("parent_id", "")) != str(b.get("parent_id", "")):
		return str(a.get("parent_id", "")) < str(b.get("parent_id", ""))
	return str(a.get("feeder_id", "")) < str(b.get("feeder_id", ""))
