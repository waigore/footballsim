class_name MarketProspects
extends RefCounted


static var _key := ""
static var _pool: Array = []


static func reset() -> void:
	_key = ""
	_pool = []


static func wants(club_id: String, seed_value: int, day: String) -> bool:
	if not eligible_buyer(club_id):
		return false
	var share := MarketRules.number("pipeline", "prospect_share", 0.25)
	return MarketSeed.unit(seed_value, "prospect|%s|%s" % [day, club_id], 31) < share


static func eligible_buyer(club_id: String) -> bool:
	if club_id == "":
		return false
	var row := MarketDealRules.club_row(club_id)
	var country := str(row.get("country", ""))
	if int(row.get("stub", 1)) != 0 or not MarketPipeline.european(country):
		return false
	var tier := LeagueTiers.tier_of(str(row.get("competition_id", ""))) + 1
	if tier <= 0:
		return false
	if tier == 1:
		return true
	var bridge: Variant = MarketRules.section("pipeline").get("bridge_tiers", {})
	if not bridge is Dictionary:
		return false
	var tiers: Variant = (bridge as Dictionary).get(country, [])
	if not tiers is Array:
		return false
	for allowed in tiers:
		if int(allowed) == tier:
			return true
	return false


static func candidates(day: String, club_id: String, median: int, seed_value: int) -> Array:
	if club_id == "" or day == "":
		return []
	var floor_potential := median + MarketRules.count("pipeline", "prospect_potential_gap", 3)
	var buyer_country := _country(club_id)
	var linked := _linked_feeders(club_id)
	var scored: Array = []
	for entry in pool(day):
		var seller := str(entry["club_id"])
		if seller == club_id or int(entry["potential"]) < floor_potential:
			continue
		var weight := weight_of(str(entry["country"]), buyer_country, str(linked.get(seller, "")))
		var score := float(int(entry["potential"]) - median) * weight
		score += MarketSeed.unit(seed_value, "prospect|%s|%s|%s" % [day, club_id,
			str(entry["id"])], 32)
		scored.append({"id": str(entry["id"]), "score": score})
	scored.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
	var cap := maxi(MarketRules.count("ai", "shortlist_cap", 50), 1)
	if scored.size() > cap:
		scored.resize(cap)
	var out: Array = []
	for entry in scored:
		out.append(str(entry["id"]))
	return out


static func weight_of(seller_country: String, buyer_country: String, link_kind: String) -> float:
	var weights: Variant = MarketRules.section("pipeline").get("prospect_weights", {})
	var table: Dictionary = weights if weights is Dictionary else {}
	if link_kind != "":
		return float(table.get(link_kind, 3.0))
	if corridor(seller_country, buyer_country):
		return float(table.get("corridor", 1.5))
	return float(table.get("base", 1.0))


static func corridor(seller_country: String, buyer_country: String) -> bool:
	var corridors: Variant = MarketRules.section("pipeline").get("corridors", {})
	if not corridors is Dictionary:
		return false
	var targets: Variant = (corridors as Dictionary).get(seller_country, [])
	return targets is Array and (targets as Array).has(buyer_country)


static func pool(day: String) -> Array:
	var key := "%s#%s" % [PLDatabase.current_path(), day]
	if key == _key:
		return _pool
	_key = key
	_pool = []
	if not DevelopmentView.available():
		return _pool
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id, p.age, d.potential, c.country FROM player p "
			+ "JOIN player_development d ON d.player_id = p.id "
			+ "JOIN club c ON c.id = p.club_id WHERE c.stub = 0 AND p.age > 0 AND p.age <= ?"
			+ PlayerRoster.senior() + " ORDER BY d.potential DESC, p.id;",
			[MarketRules.count("pipeline", "prospect_max_age", 21)]):
		_pool.append({
			"id": str(row.get("id", "")), "club_id": str(row.get("club_id", "")),
			"potential": int(row.get("potential", 0)), "country": str(row.get("country", "")),
		})
	return _pool


static func _linked_feeders(club_id: String) -> Dictionary:
	var out := {}
	for link in ClubLinks.for_club(club_id):
		if str(link.get("parent_club_id", "")) == club_id:
			out[str(link.get("feeder_club_id", ""))] = str(link.get("kind", ""))
	return out


static func _country(club_id: String) -> String:
	return str(MarketDealRules.club_row(club_id).get("country", ""))
