class_name MarketPipeline
extends RefCounted


static func south_american(country: String) -> bool:
	return _list("south_america").has(country)


static func european(country: String) -> bool:
	return _list("europe").has(country)


static func upward(seller_country: String, buyer_country: String) -> bool:
	return south_american(seller_country) and european(buyer_country)


static func sell_on(seller: String, buyer: String, player: Dictionary, seed_value: int,
		day: String) -> float:
	if seller == "" or buyer == "" or seller == buyer:
		return 0.0
	var age := int(player.get("age", 0))
	if age <= 0 or age > MarketRules.count("pipeline", "sell_on_max_age", 22):
		return 0.0
	var link := ClubLinks.between(seller, buyer)
	if not link.is_empty() and str(link.get("feeder_club_id", "")) == seller:
		return clampf(float(link.get("sell_on_rate", 0.0)), 0.0, 0.5)
	if not link.is_empty():
		return 0.0
	if not upward(_country(seller), _country(buyer)):
		return 0.0
	return unlinked_rate(seed_value, day, str(player.get("id", "")))


static func unlinked_rate(seed_value: int, day: String, player_id: String) -> float:
	var low := MarketRules.number("pipeline", "sell_on_unlinked_min", 0.10)
	var high := maxf(MarketRules.number("pipeline", "sell_on_unlinked_max", 0.20), low)
	var step := maxf(MarketRules.number("pipeline", "sell_on_step", 0.05), 0.01)
	var steps := int(round((high - low) / step))
	var pick := MarketSeed.mix(seed_value, "sell_on|%s|%s" % [day, player_id], 21) % (steps + 1)
	return snappedf(low + float(pick) * step, 0.01)


static func _country(club_id: String) -> String:
	return str(MarketDealRules.club_row(club_id).get("country", ""))


static func _list(key: String) -> Array:
	var found: Variant = MarketRules.section("pipeline").get(key, [])
	return found if found is Array else []
