class_name ConstraintRationale
extends RefCounted


const GROUPS := ["GK", "DEF", "MID", "ATT"]


static func ids() -> Array:
	return ["C-RAT-01", "C-RAT-02", "C-RAT-03"]


static func check(ctx: Dictionary) -> Array:
	var out: Array = []
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		out.append_array(_bundle_validity(bundle))
		out.append_array(_bundle_coverage(bundle))
		out.append_array(_bundle_preservation(bundle))
		return out
	out.append_array(_validity())
	out.append_array(_coverage())
	out.append_array(_preservation())
	return out


static func problems(raw: String) -> Array:
	var text := MarketRationale.normalize(raw)
	if text == "{}":
		return []
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return ["the rationale is not valid JSON"]
	var snap: Dictionary = parsed
	var out: Array = []
	var version: Variant = snap.get("v", 0)
	if not _is_int(version) or int(version) != MarketRationale.VERSION:
		out.append("the rationale version is not v1")
	var track := str(snap.get("track", ""))
	if not MarketRationale.TRACKS.has(track):
		out.append("the track %s is unknown" % track)
	out.append_array(_player_problems(snap.get("player", null)))
	out.append_array(_group_problems(snap.get("buyer_group", null)))
	out.append_array(_finance_problems(snap.get("finance", null)))
	out.append_array(_track_problems(snap, track))
	out.append_array(_clause_problems(snap))
	out.append_array(_pricing_problems(snap))
	return out


static func _player_problems(value: Variant) -> Array:
	var out: Array = []
	if not value is Dictionary:
		return ["the player block is missing"]
	var player: Dictionary = value
	if str(player.get("pos", "")) == "":
		out.append("the player position is missing")
	if not GROUPS.has(str(player.get("group", ""))):
		out.append("the player group is unknown")
	for key in ["age", "ovr", "pot", "value", "ask"]:
		if not _is_int(player.get(key, null)):
			out.append("the player %s is not a whole number" % key)
		elif float(player[key]) < 0.0:
			out.append("the player %s is negative" % key)
	if not (player.get("listed", null) is bool):
		out.append("the player listed flag is not a boolean")
	return out


static func _group_problems(value: Variant) -> Array:
	var out: Array = []
	if not value is Dictionary:
		return ["the buyer group block is missing"]
	var group: Dictionary = value
	if not GROUPS.has(str(group.get("group", ""))):
		out.append("the buyer group is unknown")
	for key in ["league_median", "depth", "required", "best_ovr"]:
		if not _is_int(group.get(key, null)):
			out.append("the buyer group %s is not a whole number" % key)
		elif float(group[key]) < 0.0:
			out.append("the buyer group %s is negative" % key)
	var severity: Variant = group.get("severity", null)
	if not _is_number(severity):
		out.append("the buyer group severity is not a number")
	elif float(severity) < 0.0 or float(severity) > 1.0:
		out.append("the buyer group severity is out of range")
	var incumbents: Variant = group.get("incumbents", null)
	if not incumbents is Array:
		out.append("the buyer group incumbents are not a list")
	elif (incumbents as Array).size() > 4:
		out.append("the buyer group holds more than four incumbents")
	else:
		for raw in incumbents:
			out.append_array(_incumbent_problems(raw))
	return out


static func _incumbent_problems(value: Variant) -> Array:
	if not value is Dictionary:
		return ["an incumbent is not an object"]
	var row: Dictionary = value
	var out: Array = []
	for key in ["id", "name", "pos"]:
		if not (row.get(key, null) is String) or str(row.get(key, "")) == "":
			out.append("an incumbent %s is missing" % key)
	for key in ["age", "ovr"]:
		if not _is_int(row.get(key, null)) or float(row[key]) < 0.0:
			out.append("an incumbent %s is off its range" % key)
	return out


static func _finance_problems(value: Variant) -> Array:
	if not value is Dictionary:
		return ["the finance block is missing"]
	var finance: Dictionary = value
	var out: Array = []
	for key in ["budget_before", "fee", "budget_share_pct", "wage_room_before", "weekly_wage"]:
		if not _is_int(finance.get(key, null)):
			out.append("the finance %s is not a whole number" % key)
	if _is_int(finance.get("budget_before", null)) and float(finance["budget_before"]) < 0.0:
		out.append("the finance budget is negative")
	if _is_int(finance.get("fee", null)) and float(finance["fee"]) < 0.0:
		out.append("the finance fee is negative")
	if _is_int(finance.get("budget_share_pct", null)):
		var share := float(finance["budget_share_pct"])
		if share < 0.0 or share > 999.0:
			out.append("the budget share is out of range")
	if _is_int(finance.get("wage_room_before", null)) \
			and float(finance["wage_room_before"]) < -1.0:
		out.append("the wage room is below uncapped")
	if _is_int(finance.get("weekly_wage", null)) and float(finance["weekly_wage"]) < 0.0:
		out.append("the weekly wage is negative")
	return out


static func _track_problems(snap: Dictionary, track: String) -> Array:
	var out: Array = []
	var has_prospect := snap.has("prospect")
	if track == MarketRationale.PROSPECT:
		if not has_prospect or not snap["prospect"] is Dictionary:
			out.append("a prospect rationale has no prospect block")
		else:
			var block: Dictionary = snap["prospect"]
			if not _is_int(block.get("pot_gap", null)):
				out.append("the prospect gap is not a whole number")
			if not MarketRationale.WEIGHT_KINDS.has(str(block.get("weight_kind", ""))):
				out.append("the prospect scouting weight kind is unknown")
			if not _is_number(block.get("weight", null)) or float(block["weight"]) <= 0.0:
				out.append("the prospect weight is off its range")
	elif has_prospect:
		out.append("a non-prospect rationale carries a prospect block")
	var has_loan := snap.has("loan")
	if track == MarketRationale.DEV_LOAN:
		if not has_loan or not snap["loan"] is Dictionary:
			out.append("a development loan rationale has no loan block")
		else:
			var block: Dictionary = snap["loan"]
			if not ["surplus", "non_eu"].has(str(block.get("why", ""))):
				out.append("the development loan trigger is unknown")
			if not _is_int(block.get("parent_median", null)):
				out.append("the parent median is not a whole number")
			if not (block.get("linked_feeder", null) is bool):
				out.append("the linked feeder flag is not a boolean")
	elif track == MarketRationale.OPTION_EXERCISE:
		if not has_loan or not snap["loan"] is Dictionary:
			out.append("an option exercise rationale has no loan block")
		else:
			var block: Dictionary = snap["loan"]
			if not ["option", "obligation"].has(str(block.get("kind", ""))):
				out.append("the loan buy-out kind is unknown")
			if not (block.get("trigger_kind", null) is String):
				out.append("the loan buy-out trigger is not text")
	elif has_loan:
		out.append("a non-loan rationale carries a loan block")
	return out


static func _clause_problems(snap: Dictionary) -> Array:
	if not snap.has("release_clause"):
		return []
	var value: Variant = snap.get("release_clause", null)
	if not value is Dictionary:
		return ["the release clause block is not an object"]
	var block: Dictionary = value
	var out: Array = []
	var amount: Variant = block.get("amount", null)
	var amount_ok := _is_int(amount) and float(amount) > 0.0
	if not amount_ok:
		out.append("the release clause amount is not a positive whole number")
	var met: Variant = block.get("met", null)
	if not (met is bool):
		out.append("the release clause met flag is not a boolean")
	var capped: Variant = block.get("capped", null)
	if not (capped is bool):
		out.append("the release clause capped flag is not a boolean")
	var finance: Variant = snap.get("finance", null)
	if amount_ok and finance is Dictionary:
		var fee: Variant = (finance as Dictionary).get("fee", null)
		if _is_int(fee):
			var fee_int := int(fee)
			var amount_int := int(amount)
			if met is bool and bool(met) != (fee_int >= amount_int):
				out.append("the release clause met flag disagrees with the fee")
			if capped is bool and bool(capped) \
					and (fee_int != amount_int or not (met is bool and bool(met))):
				out.append("the release clause capped flag disagrees with the fee")
	return out


static func _pricing_problems(snap: Dictionary) -> Array:
	if not snap.has("pricing"):
		return []
	var value: Variant = snap.get("pricing", null)
	if not value is Dictionary:
		return ["the pricing block is not an object"]
	var block: Dictionary = value
	var out: Array = []
	var player: Variant = snap.get("player", null)
	var player_value := -1
	if player is Dictionary:
		var raw_value: Variant = (player as Dictionary).get("value", null)
		if _is_int(raw_value):
			player_value = int(raw_value)
	var base: Variant = block.get("base_value", null)
	if not _is_int(base) or float(base) < 0.0:
		out.append("the pricing base value is not a non-negative whole number")
	elif player_value >= 0 and int(base) > player_value:
		out.append("the pricing base value exceeds the player value")
	var potential: Dictionary = MarketRules.section("valuation").get("potential", {})
	var cap := float(potential.get("cap", 1.65))
	var mult: Variant = block.get("potential_mult", null)
	if not _is_number(mult) or float(mult) < 1.0 or float(mult) > cap + 0.0001:
		out.append("the pricing potential multiplier is off its range")
	var max_ask := float(MarketSellerPricing.rules().get("max_ask_mult", 2.0))
	var ask_mult: Variant = block.get("ask_mult", null)
	if not _is_number(ask_mult) or float(ask_mult) < 0.0 or float(ask_mult) > max_ask + 0.0001:
		out.append("the pricing ask multiplier is off its range")
	var floor_value: Variant = block.get("refusal_floor", null)
	if not _is_int(floor_value) or float(floor_value) < 0.0:
		out.append("the pricing refusal floor is not a non-negative whole number")
	var factors: Variant = block.get("factors", null)
	if not factors is Array:
		out.append("the pricing factors are not a list")
		return out
	var seen := {}
	var last := -1
	for raw in factors:
		if not raw is String or not MarketSellerPricing.FACTORS.has(str(raw)):
			out.append("a pricing factor is unknown")
			continue
		var code := str(raw)
		if seen.has(code):
			out.append("a pricing factor is repeated")
			continue
		seen[code] = true
		var place := MarketSellerPricing.FACTORS.find(code)
		if place < last:
			out.append("the pricing factors are out of canonical order")
		last = place
	if seen.has("homegrown_prospect") and seen.has("prized_prospect"):
		out.append("the pricing factors combine both prospect codes")
	if player is Dictionary and (player as Dictionary).get("listed", null) is bool \
			and bool((player as Dictionary)["listed"]):
		if not seen.is_empty():
			out.append("a listed player carries pricing factors")
		if _is_int(floor_value) and int(floor_value) != 0:
			out.append("a listed player carries a refusal floor")
	return out


static func _validity() -> Array:
	var out: Array = []
	_validate_table("market_bid", out)
	_validate_table("deal", out)
	_validate_table("player_loan", out)
	return out


static func _validate_table(name: String, out: Array) -> void:
	if not PLDatabase.table_exists(name):
		return
	var sql := "SELECT * FROM " + name + " WHERE rationale IS NOT NULL AND rationale <> '' "
	sql += "AND TRIM(rationale) <> '{}' ORDER BY id LIMIT 400;"
	for row in PLDatabase.rows(sql):
		var raw := str(row.get("rationale", ""))
		var found := problems(raw)
		if found.is_empty():
			continue
		var target := str(row.get("id", ""))
		if name == "player_loan":
			target = str(row.get("deal_id", target))
		out.append(ConstraintCommon.breach("C-RAT-01",
			"%s %s: %s" % [name, str(row.get("id", "")), str(found[0])], target))


static func _bundle_validity(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	if deal.is_empty():
		return out
	var found := problems(str(deal.get("rationale", "")))
	if not found.is_empty():
		out.append(ConstraintCommon.breach("C-RAT-01", "the deal rationale: %s" % str(found[0]),
			str(deal.get("id", ""))))
	return out


static func _coverage() -> Array:
	var out: Array = []
	if PLDatabase.table_exists("deal"):
		for row in PLDatabase.rows(
				"SELECT id, deal_terms, rationale FROM deal WHERE deal_terms LIKE '%\"ai\"%' "
				+ "ORDER BY id LIMIT 400;"):
			if not _ai_marked(row):
				continue
			if MarketRationale.is_empty(row.get("rationale", "")):
				out.append(ConstraintCommon.breach("C-RAT-02",
					"an AI deal carries no rationale", str(row.get("id", ""))))
	return out


static func _bundle_coverage(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	if deal.is_empty() or not _ai_marked(deal):
		return out
	if MarketRationale.is_empty(deal.get("rationale", "")):
		out.append(ConstraintCommon.breach("C-RAT-02", "an AI deal carries no rationale",
			str(deal.get("id", ""))))
	return out


static func _preservation() -> Array:
	var out: Array = []
	if not PLDatabase.table_exists("market_war") or not PLDatabase.table_exists("market_bid"):
		return out
	var sql := "SELECT w.id AS war_id, w.winner_deal_id, b.id AS bid_id, "
	sql += "b.rationale AS bid_rationale, COALESCE(d.rationale, l.rationale, NULL) AS result "
	sql += "FROM market_war w JOIN market_bid b ON b.id = w.winner_bid_id "
	sql += "LEFT JOIN deal d ON d.id = w.winner_deal_id "
	sql += "LEFT JOIN player_loan l ON l.id = w.winner_deal_id "
	sql += "WHERE w.state = 'settled' AND w.winner_deal_id <> '' ORDER BY w.id LIMIT 400;"
	for row in PLDatabase.rows(sql):
		if row.get("result", null) == null:
			continue
		var bid_text := MarketRationale.normalize(row.get("bid_rationale", ""))
		var result_text := MarketRationale.normalize(row.get("result", ""))
		if bid_text != result_text:
			out.append(ConstraintCommon.breach("C-RAT-03",
				"war %s kept a different rationale than its winning bid" % str(row.get("war_id", "")),
				str(row.get("winner_deal_id", ""))))
	return out


static func _bundle_preservation(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	var war_id := str(deal.get("war_id", ""))
	if deal.is_empty() or war_id == "" or not PLDatabase.table_exists("market_war"):
		return out
	var war := PLDatabase.row(
		"SELECT * FROM market_war WHERE id = ? AND state = 'settled' AND winner_deal_id = ?;",
		[war_id, str(deal.get("id", ""))])
	if war.is_empty():
		return out
	var bid := PLDatabase.row("SELECT * FROM market_bid WHERE id = ?;",
		[str(war.get("winner_bid_id", ""))])
	if bid.is_empty():
		return out
	if MarketRationale.normalize(bid.get("rationale", "")) \
			!= MarketRationale.normalize(deal.get("rationale", "")):
		out.append(ConstraintCommon.breach("C-RAT-03",
			"the deal rationale differs from its winning bid", str(deal.get("id", ""))))
	return out


static func _ai_marked(row: Dictionary) -> bool:
	var parsed: Variant = JSON.parse_string(str(row.get("deal_terms", "{}")))
	return parsed is Dictionary and bool((parsed as Dictionary).get("ai", false))


static func _is_int(value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	return absf(float(value) - round(float(value))) <= 0.000001


static func _is_number(value: Variant) -> bool:
	return value is int or value is float
