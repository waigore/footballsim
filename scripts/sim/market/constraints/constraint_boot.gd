class_name ConstraintBoot
extends RefCounted


static func ids() -> Array:
	return ["C-BOOT-01", "C-DATA-01"]


static func check(_ctx: Dictionary) -> Array:
	if not MarketFinance.available():
		return []
	var out: Array = []
	out.append_array(_opening_finance())
	out.append_array(_market_rows())
	return out


static func _opening_finance() -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT * FROM club_finance ORDER BY club_id LIMIT 400;"):
		var club_id := str(row.get("club_id", ""))
		var cash := int(row.get("cash", 0))
		if cash < 0:
			out.append(ConstraintCommon.breach("C-BOOT-01",
				"%s opens with %d in cash" % [club_id, cash]))
		if int(row.get("wage_budget", 0)) > 0 \
				and MarketFinance.annual_wages(club_id) > int(row.get("wage_budget", 0)):
			out.append(ConstraintCommon.breach("C-BOOT-01",
				"%s opens over its wage budget" % club_id))
		if MarketFFPMeasure.headroom(club_id, 0) < 0:
			out.append(ConstraintCommon.breach("C-BOOT-01",
				"%s opens with negative FFP headroom" % club_id))
	return out


static func _market_rows() -> Array:
	var out: Array = []
	var revenue := MarketRules.section("revenue")
	var prize := MarketRules.section("prize")
	var multipliers: Dictionary = revenue.get("multiplier", {})
	var prices: Dictionary = revenue.get("ticket_price", {})
	var pools: Dictionary = prize.get("pool", {})
	var cups: Dictionary = prize.get("cup", {})
	var supers: Dictionary = prize.get("supercup", {})
	for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY id LIMIT 400;"):
		var cid := str(row.get("id", ""))
		if CustomCompetitionSchema.custom_id(cid) != "":
			continue
		var parsed: Variant = JSON.parse_string(str(row.get("rules", "{}")))
		var rules: Dictionary = parsed if parsed is Dictionary else {}
		var kind := str(rules.get("kind", ""))
		if kind == "continental" or kind == "friendly":
			continue
		if kind == "cup":
			if not cups.has(cid):
				out.append(ConstraintCommon.breach("C-DATA-01",
					"%s has no cup prize row" % cid))
			continue
		if kind == "supercup":
			if not supers.has(cid):
				out.append(ConstraintCommon.breach("C-DATA-01",
					"%s has no supercup prize row" % cid))
			continue
		if not multipliers.has(cid):
			out.append(ConstraintCommon.breach("C-DATA-01",
				"%s has no revenue multiplier" % cid))
		if not prices.has(cid):
			out.append(ConstraintCommon.breach("C-DATA-01",
				"%s has no ticket price" % cid))
		if not pools.has(cid):
			out.append(ConstraintCommon.breach("C-DATA-01",
				"%s has no league prize pool" % cid))
	return out
