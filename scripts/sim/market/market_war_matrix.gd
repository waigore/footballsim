class_name MarketWarMatrix
extends RefCounted


static func weights(side: String) -> Dictionary:
	var found: Variant = MarketRules.section("war").get(side, {})
	return found if found is Dictionary else {}


static func min_fee() -> int:
	return MarketRules.count("war", "min_fee", 5_000_000)


static func top_reputation() -> int:
	return MarketRules.count("war", "top_reputation", 6)


static func meaningful(terms: Dictionary, buyer_id: String, _player_id: String) -> bool:
	if buyer_id == "":
		return false
	if int(terms.get("fee", 0)) >= min_fee():
		return true
	if bool(terms.get("clause_met", false)) or int(terms.get("clause_met", 0)) == 1:
		return true
	if str(terms.get("kind", "permanent")) == "loan" \
			and str(terms.get("obligation_kind", "none")) not in ["", "none"]:
		return true
	var top: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM club_finance ORDER BY reputation DESC, club_id LIMIT ?;",
			[top_reputation()]):
		top.append(str(row.get("club_id", "")))
	return top.has(buyer_id)


static func bidder_score(war: Dictionary, bid: Dictionary) -> float:
	var weight := weights("bidder")
	var buyer := str(bid.get("buyer_id", ""))
	var seller := str(war.get("from_club_id", ""))
	var player_id := str(war.get("player_id", ""))
	var day := str(bid.get("updated_on", ""))
	var group := MarketNeeds.group_of(str(_player(player_id).get("pos", "")))
	var worth := float(_value(player_id, day))
	var fee_term := _clamp(float(_bid_fee(war, bid)) / maxf(worth, 1.0), 0.0, 1.5) / 1.5
	var wage_term := 1.0 - _clamp(float(int(bid.get("wage", 0)) * 52)
		/ maxf(float(MarketFinance.wage_budget(buyer)), 1.0), 0.0, 1.0)
	var rep_term := _clamp(float(MarketFinance.reputation(buyer)) / 100.0, 0.0, 1.0)
	var domestic := 1.0 if _domestic(seller, buyer) else 0.0
	var derby := 1.0 if _derby(seller, buyer) else 0.0
	return float(weight.get("need", 0.30)) * _need(buyer, group) \
		+ float(weight.get("fee", 0.25)) * fee_term \
		+ float(weight.get("wage", 0.15)) * wage_term \
		+ float(weight.get("reputation", 0.12)) * rep_term \
		+ float(weight.get("domestic", 0.08)) * domestic \
		+ float(weight.get("derby", 0.10)) * derby


static func seller_score(war: Dictionary, bid: Dictionary) -> float:
	var weight := weights("seller")
	var buyer := str(bid.get("buyer_id", ""))
	var seller := str(war.get("from_club_id", ""))
	var fee_term := _clamp(float(_bid_fee(war, bid)) / maxf(float(war.get("ask", 0)), 1.0),
		0.0, 2.0)
	var rep_term := _clamp(float(MarketFinance.reputation(buyer)) / 100.0, 0.0, 1.0)
	var domestic := 1.0 if _domestic(seller, buyer) else 0.0
	var rival := 1.0 if MarketSellerPricing.is_domestic_rival(seller, buyer) else 0.0
	var rival_penalty := float(weight.get("domestic_rival_penalty", weight.get("derby", -0.10)))
	return float(weight.get("fee", 0.60)) * fee_term \
		+ float(weight.get("reputation", 0.15)) * rep_term \
		+ float(weight.get("domestic", 0.15)) * domestic \
		+ rival_penalty * rival


static func rank(war: Dictionary, bids: Array, holder_known: Variant = null) -> Array:
	var rows: Array = []
	for bid in bids:
		if str((bid as Dictionary).get("state", "")) != "active":
			continue
		var copy: Dictionary = (bid as Dictionary).duplicate(true)
		copy["seller_score"] = seller_score(war, bid)
		rows.append(copy)
	rows.sort_custom(func(a, b):
		var left := float(a.get("seller_score", 0.0))
		var right := float(b.get("seller_score", 0.0))
		if not is_equal_approx(left, right):
			return left > right
		if int(a.get("fee", 0)) != int(b.get("fee", 0)):
			return int(a.get("fee", 0)) > int(b.get("fee", 0))
		if str(a.get("opened_on", "")) != str(b.get("opened_on", "")):
			return str(a.get("opened_on", "")) < str(b.get("opened_on", ""))
		return str(a.get("id", "")) < str(b.get("id", "")))
	return ClubLinkWars.prioritise(war, rows, holder_known)


static func _need(buyer_id: String, group: String) -> float:
	var profile := MarketNeeds.profile(buyer_id)
	var groups: Dictionary = profile.get("groups", {})
	var row: Dictionary = groups.get(group, {})
	return _clamp(float(row.get("severity", 0.0)), 0.0, 1.0)


static func _domestic(seller: String, buyer: String) -> bool:
	if seller == "" or buyer == "":
		return seller == buyer
	return _country(seller) == _country(buyer) and _country(seller) != ""


static func _derby(seller: String, buyer: String) -> bool:
	if seller == "" or buyer == "":
		return false
	return PreMatchCopy.derby(seller, buyer)


static func _country(club_id: String) -> String:
	var club := MarketDealRules.club_row(club_id)
	if club.is_empty():
		return ""
	return MarketWindows.country_of_club(club)


static func _bid_fee(war: Dictionary, bid: Dictionary) -> int:
	if str(war.get("kind", "permanent")) != "loan":
		return int(bid.get("fee", 0))
	if str(bid.get("obligation_kind", "none")) == "obligation":
		return int(bid.get("buy_fee", 0))
	return int(bid.get("loan_fee", 0))


static func _player(player_id: String) -> Dictionary:
	if player_id == "":
		return {}
	return PLRepository.shared().player(player_id)


static func _value(player_id: String, day: String) -> int:
	var player := _player(player_id)
	if player.is_empty():
		return 0
	var contract := MarketDealRecords.active_contract(player_id)
	var pot := DevelopmentView.potential(player_id, int(player.get("ovr", 0)))
	return MarketValuation.value(player, contract, day, pot)


static func _clamp(value: float, low: float, high: float) -> float:
	return clampf(value, low, high)
