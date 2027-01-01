class_name ConstraintSellerPricing
extends RefCounted


const SAMPLE := 120


static func ids() -> Array:
	return ["C-SELL-01"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _bundle_breaches(bundle)
	if str(ctx.get("scope", "")) != "world":
		return []
	var out: Array = []
	out.append_array(_stored_bids())
	out.append_array(_stored_deals())
	out.append_array(_live())
	return out


static func _bundle_breaches(bundle: Dictionary) -> Array:
	var deal: Dictionary = bundle.get("deal", {})
	if deal.is_empty():
		return []
	if str(deal.get("kind", "")) != "permanent":
		return []
	if str(deal.get("god", "")) == "force":
		return []
	return _row_breaches(deal, str(deal.get("id", "")))


static func _stored_bids() -> Array:
	var out: Array = []
	if not PLDatabase.table_exists("market_bid") or not PLDatabase.table_exists("market_war"):
		return out
	var sql := "SELECT b.id AS id, b.fee AS fee, b.clause_met AS clause_met, "
	sql += "b.rationale AS rationale, w.player_id AS player_id, "
	sql += "w.from_club_id AS from_club_id, w.opens_on AS opened_on FROM market_bid b "
	sql += "JOIN market_war w ON w.id = b.war_id WHERE w.kind = 'permanent' "
	sql += "AND COALESCE(w.god, '') <> 'force' AND b.rationale LIKE '%\"pricing\"%' "
	sql += "ORDER BY b.id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		out.append_array(_row_breaches(row, str(row.get("id", ""))))
	return out


static func _stored_deals() -> Array:
	var out: Array = []
	if not PLDatabase.table_exists("deal"):
		return out
	var sql := "SELECT id, fee, player_id, from_club_id, opened_on, deal_terms, rationale "
	sql += "FROM deal WHERE kind = 'permanent' AND COALESCE(god, '') <> 'force' "
	sql += "AND rationale LIKE '%\"pricing\"%' ORDER BY id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		out.append_array(_row_breaches(row, str(row.get("id", ""))))
	return out


static func _row_breaches(row: Dictionary, target: String) -> Array:
	var snap := MarketRationale.parse(str(row.get("rationale", "")))
	if snap.is_empty():
		return []
	var pricing: Variant = snap.get("pricing", null)
	if not pricing is Dictionary:
		return []
	var block: Dictionary = pricing
	var player: Dictionary = snap.get("player", {})
	var out: Array = []
	var factors: Array = []
	var raw_factors: Variant = block.get("factors", [])
	if raw_factors is Array:
		factors = raw_factors
	if bool(player.get("listed", false)):
		if not factors.is_empty():
			out.append(ConstraintCommon.breach("C-SELL-01",
				"a listed player carries pricing factors", target))
		if int(block.get("refusal_floor", 0)) != 0:
			out.append(ConstraintCommon.breach("C-SELL-01",
				"a listed player carries a refusal floor", target))
		if float(block.get("ask_mult", 0.0)) > 1.0:
			out.append(ConstraintCommon.breach("C-SELL-01",
				"a listed player asks above worth", target))
		return out
	var seen := {}
	var last := -1
	for raw in factors:
		var code := str(raw)
		if not MarketSellerPricing.FACTORS.has(code):
			out.append(ConstraintCommon.breach("C-SELL-01",
				"an unknown pricing factor %s was stored" % code, target))
			continue
		if seen.has(code):
			out.append(ConstraintCommon.breach("C-SELL-01",
				"the pricing factor %s was stored twice" % code, target))
			continue
		seen[code] = true
		var place := MarketSellerPricing.FACTORS.find(code)
		if place < last:
			out.append(ConstraintCommon.breach("C-SELL-01",
				"the pricing factors are out of canonical order", target))
		last = place
	if seen.has("homegrown_prospect") and seen.has("prized_prospect"):
		out.append(ConstraintCommon.breach("C-SELL-01",
			"a player was credited as both homegrown and prized prospect", target))
	var protected_active := seen.has("homegrown_prospect") or seen.has("prized_prospect") \
		or seen.has("key_star") or seen.has("wealthy_seller")
	if protected_active and float(block.get("ask_mult", 0.0)) < 1.0:
		out.append(ConstraintCommon.breach("C-SELL-01",
			"a protected player was discounted below worth", target))
	var floor_value := int(block.get("refusal_floor", 0))
	var player_value := int(player.get("value", 0))
	var protected_floor := MarketRules.number("seller_pricing", "protected_refusal_floor", 1.30)
	if (seen.has("homegrown_prospect") or seen.has("domestic_rival")) and player_value > 0:
		if float(floor_value) < float(player_value) * protected_floor - 0.5:
			out.append(ConstraintCommon.breach("C-SELL-01",
				"a protected refusal floor sits below %.2fx player value" % protected_floor,
				target))
	if floor_value <= 0 or _clause_met(row, snap):
		return out
	if int(row.get("fee", 0)) < floor_value:
		out.append(ConstraintCommon.breach("C-SELL-01",
			"a fee of %d sits below the refusal floor of %d" % [
				int(row.get("fee", 0)), floor_value], target))
	var finance: Variant = snap.get("finance", null)
	if finance is Dictionary:
		var opening := int((finance as Dictionary).get("fee", 0))
		if opening < floor_value:
			out.append(ConstraintCommon.breach("C-SELL-01",
				"the opening finance fee of %d sits below the refusal floor of %d" % [
					opening, floor_value], target))
	return out


static func _clause_met(row: Dictionary, snap: Dictionary) -> bool:
	if int(row.get("clause_met", 0)) == 1:
		return true
	var clause: Variant = snap.get("release_clause", null)
	if clause is Dictionary and bool((clause as Dictionary).get("met", false)):
		return true
	var terms: Variant = JSON.parse_string(str(row.get("deal_terms", "{}")))
	if terms is Dictionary and int((terms as Dictionary).get("clause_met", 0)) == 1:
		return true
	var fee := int(row.get("fee", 0))
	var player_id := str(row.get("player_id", ""))
	var seller := str(row.get("from_club_id", ""))
	var opened := str(row.get("opened_on", ""))
	if fee <= 0 or player_id == "" or seller == "" or opened == "":
		return false
	if not PLDatabase.table_exists("player_contract"):
		return false
	var historical := int(PLDatabase.row(
		"SELECT COALESCE(MAX(release_clause), 0) AS n FROM player_contract "
		+ "WHERE player_id = ? AND club_id = ? AND start_date <= ? AND end_date >= ?;",
		[player_id, seller, opened, opened]).get("n", 0))
	return historical > 0 and fee >= historical


static func _contracts(picks: Array) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_contract"):
		return out
	var ids: Array = []
	for raw in picks:
		ids.append(str((raw as Dictionary).get("id", "")))
	for raw in PLDatabase.select_in(
			"SELECT player_id, end_date FROM player_contract WHERE status = 'active' AND",
			"player_id", ids, " ORDER BY player_id, start_date DESC;"):
		var row: Dictionary = raw
		var pid := str(row.get("player_id", ""))
		if pid != "" and not out.has(pid):
			out[pid] = {"end_date": str(row.get("end_date", ""))}
	return out


static func _live() -> Array:
	var out: Array = []
	var picks := _sample_players()
	if picks.is_empty():
		return out
	var date := ""
	if LeagueSave.current != null:
		date = LeagueSave.current.current_date()
	var contracts := _contracts(picks)
	var rivals := _rival_map()
	var checked_pairs := {}
	for raw in picks:
		var player: Dictionary = raw
		var seller := str(player.get("club_id", ""))
		var contract: Dictionary = contracts.get(str(player.get("id", "")), {})
		var pot := MarketSellerPricing.resolve_potential(player, -1)
		var worth := MarketValuation.value(player, contract, date, pot)
		out.append_array(_live_row(player, seller, "", worth, pot, false))
		out.append_array(_live_row(player, seller, "", worth, pot, true))
		var rival := str(rivals.get(seller, ""))
		if rival == "":
			continue
		out.append_array(_live_row(player, seller, rival, worth, pot, false))
		var key := "%s|%s" % [seller, rival]
		if not checked_pairs.has(key):
			checked_pairs[key] = true
			out.append_array(_symmetry(seller, rival))
	return out


static func _live_row(player: Dictionary, seller: String, buyer: String, worth: int, pot: int,
		is_listed: bool) -> Array:
	var out: Array = []
	var pricing := MarketSellerPricing.evaluate(player, seller, buyer, worth, is_listed, pot)
	var label := "%s at %s" % [str(player.get("id", "")), seller]
	if is_listed:
		var listed_factors: Array = pricing.get("factors", [])
		if not listed_factors.is_empty():
			out.append(ConstraintCommon.breach("C-SELL-01",
				"the listed player %s carries seller factors" % label))
		if int(pricing.get("refusal_floor", -1)) != 0:
			out.append(ConstraintCommon.breach("C-SELL-01",
				"the listed player %s carries a refusal floor" % label))
		if float(pricing.get("ask_mult", 2.0)) > 1.0:
			out.append(ConstraintCommon.breach("C-SELL-01",
				"the listed player %s asks above worth" % label))
		return out
	var factors: Array = pricing.get("factors", [])
	var seen := {}
	var last := -1
	for raw in factors:
		var code := str(raw)
		if not MarketSellerPricing.FACTORS.has(code):
			out.append(ConstraintCommon.breach("C-SELL-01",
				"%s carries the unknown factor %s" % [label, code]))
			continue
		if seen.has(code):
			out.append(ConstraintCommon.breach("C-SELL-01",
				"%s repeats the factor %s" % [label, code]))
			continue
		seen[code] = true
		var place := MarketSellerPricing.FACTORS.find(code)
		if place < last:
			out.append(ConstraintCommon.breach("C-SELL-01",
				"%s lists its factors out of order" % label))
		last = place
	if seen.has("homegrown_prospect") and seen.has("prized_prospect"):
		out.append(ConstraintCommon.breach("C-SELL-01",
			"%s carries both prospect factor codes" % label))
	var protected_active := seen.has("homegrown_prospect") or seen.has("prized_prospect") \
		or seen.has("key_star") or seen.has("wealthy_seller")
	var ask_mult := float(pricing.get("ask_mult", 0.0))
	if protected_active and ask_mult < 1.0:
		out.append(ConstraintCommon.breach("C-SELL-01",
			"the protected player %s is priced below worth" % label))
	var low := MarketRules.number("ai", "seller_floor_min", 0.75)
	var max_ask := float(MarketSellerPricing.rules().get("max_ask_mult", 2.0))
	if ask_mult < low or ask_mult > max_ask + 0.0001:
		out.append(ConstraintCommon.breach("C-SELL-01",
			"%s prices outside the configured band" % label))
	var refusal_mult := float(pricing.get("refusal_mult", 0.0))
	if refusal_mult < low or refusal_mult > max_ask + 0.0001:
		out.append(ConstraintCommon.breach("C-SELL-01",
			"%s refuses outside the configured band" % label))
	var expected_floor := int(round(float(worth) * refusal_mult))
	if int(pricing.get("refusal_floor", -1)) != expected_floor:
		out.append(ConstraintCommon.breach("C-SELL-01",
			"%s holds a refusal floor that disagrees with its multiplier" % label))
	if buyer != "" and seen.has("domestic_rival") \
			!= MarketSellerPricing.is_domestic_rival(seller, buyer):
		out.append(ConstraintCommon.breach("C-SELL-01",
			"%s misreads its domestic rival surcharge" % label))
	return out


static func _symmetry(seller: String, buyer: String) -> Array:
	if MarketSellerPricing.is_domestic_rival(seller, buyer) \
			== MarketSellerPricing.is_domestic_rival(buyer, seller):
		return []
	return [ConstraintCommon.breach("C-SELL-01",
		"the domestic rival test is not symmetric for %s and %s" % [seller, buyer])]


static func _sample_players() -> Array:
	var ids: Array = []
	var seen := {}
	_add_ids(ids, seen, "SELECT id FROM player WHERE club_id <> '' AND id <> ''"
		+ PlayerRoster.senior() + " ORDER BY id LIMIT ?;", [SAMPLE])
	_add_ids(ids, seen, "SELECT id FROM player WHERE club_id <> '' AND id <> ''"
		+ PlayerRoster.senior() + " ORDER BY ovr DESC, id LIMIT ?;", [40])
	if PLDatabase.table_exists("market_shed"):
		_add_ids(ids, seen, "SELECT player_id AS id FROM market_shed ORDER BY player_id LIMIT ?;",
			[40])
	if DevelopmentView.available():
		_add_ids(ids, seen, "SELECT p.id AS id FROM player p JOIN player_development d "
			+ "ON d.player_id = p.id "
			+ "WHERE p.club_id <> ''" + PlayerRoster.senior()
			+ " AND d.potential >= p.ovr + 6 ORDER BY d.potential DESC, p.id LIMIT ?;", [40])
	var out: Array = []
	if ids.is_empty():
		return out
	for row in PLDatabase.select_in(
			"SELECT id, age, ovr, pos, club_id, homegrown_club_id FROM player WHERE",
			"id", ids):
		out.append(row)
	return out


static func _add_ids(ids: Array, seen: Dictionary, sql: String, binds: Array) -> void:
	for row in PLDatabase.rows(sql, binds):
		var id := str(row.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		ids.append(id)


static func _rival_map() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club"):
		return out
	var sql := "SELECT c.id AS id, c.competition_id AS competition_id, "
	sql += "COALESCE(f.reputation, 0) AS reputation FROM club c "
	sql += "LEFT JOIN club_finance f ON f.club_id = c.id "
	sql += "WHERE c.stub = 0 AND c.competition_id <> '' "
	sql += "ORDER BY c.competition_id, reputation DESC, c.id ASC;"
	var by_comp := {}
	for row in PLDatabase.rows(sql):
		var comp := str(row.get("competition_id", ""))
		if not by_comp.has(comp):
			by_comp[comp] = []
		(by_comp[comp] as Array).append(str(row.get("id", "")))
	for comp in by_comp:
		var list: Array = by_comp[comp]
		if list.size() < 2:
			continue
		if MarketSellerPricing.is_domestic_rival(str(list[0]), str(list[1])):
			out[str(list[0])] = str(list[1])
	return out
