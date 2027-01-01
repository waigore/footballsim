class_name MarketSellerPricing
extends RefCounted


const FACTORS := ["homegrown_prospect", "prized_prospect", "key_star", "wealthy_seller",
	"domestic_rival"]

static var _squads := {}
static var _rankings := {}
static var _wealthy := {}


static func invalidate() -> void:
	_squads.clear()
	_rankings.clear()
	_wealthy.clear()


static func forget(club_id: String) -> void:
	if club_id == "":
		return
	var prefix := PLDatabase.current_path() + "|"
	_squads.erase(prefix + club_id)
	_wealthy.erase(prefix + club_id)


static func rules() -> Dictionary:
	var found: Variant = MarketRules.section("seller_pricing")
	return found if found is Dictionary else {}


static func listed(player_id: String) -> bool:
	if player_id == "" or not PLDatabase.table_exists("market_shed"):
		return false
	return not PLDatabase.row(
		"SELECT player_id FROM market_shed WHERE player_id = ? LIMIT 1;", [player_id]).is_empty()


static func is_wealthy_seller(seller_id: String) -> bool:
	if seller_id == "":
		return false
	var key := PLDatabase.current_path() + "|" + seller_id
	if _wealthy.has(key):
		return bool(_wealthy[key])
	var club := MarketFinance.club(seller_id)
	var rich := false
	if not club.is_empty() and int(club.get("in_arrears", 0)) == 0:
		if int(club.get("reputation", 0)) >= _int("wealthy_min_rep", 75):
			var floor := float(club.get("revenue_base", 0)) * _num("wealthy_cash_share", 0.15)
			rich = int(club.get("cash", 0)) >= int(round(floor))
	_wealthy[key] = rich
	return rich


static func is_domestic_rival(seller_id: String, buyer_id: String) -> bool:
	if seller_id == "" or buyer_id == "" or seller_id == buyer_id:
		return false
	var seller_comp := PLRepository.competition_of(seller_id)
	if seller_comp == "" or seller_comp != PLRepository.competition_of(buyer_id):
		return false
	if PreMatchCopy.derby(seller_id, buyer_id):
		return true
	var table := _rankings_of(seller_comp)
	var seller_row: Dictionary = table.get(seller_id, {})
	var buyer_row: Dictionary = table.get(buyer_id, {})
	if seller_row.is_empty() or buyer_row.is_empty():
		return false
	var top := _int("rival_top_rank", 6)
	if int(seller_row.get("rank", 0)) > top or int(buyer_row.get("rank", 0)) > top:
		return false
	var gap := absi(int(seller_row.get("reputation", 0)) - int(buyer_row.get("reputation", 0)))
	return gap <= _int("rival_rep_gap", 12)


static func evaluate(player: Dictionary, seller_id: String, buyer_id: String, worth: int,
		is_listed: bool = false, potential: int = -1) -> Dictionary:
	var group := MarketNeeds.group_of(str(player.get("pos", "")))
	var required := int(MarketNeeds.required().get(group, 0))
	var squad := _squad(seller_id)
	var group_list: Array = (squad.get("groups", {}) as Dictionary).get(group, [])
	var group_depth := group_list.size()
	var ovr := int(player.get("ovr", 0))
	var group_rank := _rank(group_list, ovr)
	var low := MarketRules.number("ai", "seller_floor_min", 0.75)
	var high := maxf(MarketRules.number("ai", "seller_floor_max", 1.15), low)
	if is_listed:
		var listed_mult := minf(MarketNeeds.seller_mult(group_depth, required, group_rank), 1.0)
		return {"ask": int(round(float(worth) * listed_mult)), "ask_mult": listed_mult,
			"refusal_floor": 0, "refusal_mult": 0.0, "factors": []}
	var age := int(player.get("age", 0))
	var pot := resolve_potential(player, potential)
	var squad_rank := _rank(squad.get("ovrs", []) as Array, ovr)
	var competition_id := PLRepository.competition_of(seller_id)
	var median := MarketNeeds.tier_median(competition_id)
	var factors: Array = []
	var prime := pot >= ovr + _int("prospect_min_gap", 6) \
		and (pot >= _int("prospect_min_pot", 82) \
			or (median > 0 and pot >= median + _int("prospect_median_gap", 6)))
	if age > 0 and age <= _int("prospect_max_age", 21) and prime:
		var home := str(player.get("homegrown_club_id", ""))
		factors.append("homegrown_prospect" if home != "" and home == seller_id \
			else "prized_prospect")
	if squad_rank <= _int("key_star_squad_rank", 5) \
			or (group_rank == 1 and median > 0 \
				and ovr >= median + _int("key_star_median_gap", 2)):
		factors.append("key_star")
	var wealthy := is_wealthy_seller(seller_id)
	if wealthy \
			and (not factors.is_empty() or squad_rank <= _int("wealthy_regular_rank", 11)):
		factors.append("wealthy_seller")
	if buyer_id != "" and is_domestic_rival(seller_id, buyer_id):
		factors.append("domestic_rival")
	var max_ask := maxf(_num("max_ask_mult", 2.0), low)
	var ask_mult := clampf(
		_base_mult(group_depth, required, group_rank, factors, wealthy, low, high)
		+ _bonus_sum(factors), low, max_ask)
	var refusal_mult := 0.0
	if factors.is_empty():
		refusal_mult = maxf(ask_mult - 0.12, low)
	else:
		refusal_mult = ask_mult * _num("refusal_ratio", 0.95)
		if factors.has("homegrown_prospect") or factors.has("domestic_rival"):
			refusal_mult = maxf(refusal_mult, _num("protected_refusal_floor", 1.30))
		refusal_mult = minf(refusal_mult, max_ask)
	return {
		"ask": int(round(float(worth) * ask_mult)),
		"ask_mult": ask_mult,
		"refusal_floor": int(round(float(worth) * refusal_mult)),
		"refusal_mult": refusal_mult,
		"factors": factors,
	}


static func resolve_potential(player: Dictionary, potential: int = -1) -> int:
	var pot := potential
	if pot <= 0:
		pot = int(player.get("potential", 0))
	if pot <= 0:
		pot = int(player.get("pot", 0))
	var ovr := int(player.get("ovr", 0))
	if pot <= 0:
		pot = DevelopmentView.potential(str(player.get("id", "")), ovr)
	return maxi(pot, ovr)


static func _base_mult(group_depth: int, required: int, group_rank: int, factors: Array,
		wealthy: bool, low: float, high: float) -> float:
	var rank_bonus := 0.0
	if group_rank <= 1:
		rank_bonus = 0.15
	elif group_rank == 2:
		rank_bonus = 0.07
	elif group_rank == 3:
		rank_bonus = 0.02
	var protected := factors.has("homegrown_prospect") or factors.has("prized_prospect") \
		or factors.has("key_star")
	if protected or factors.has("wealthy_seller"):
		return clampf(1.0 + rank_bonus, low, high)
	if wealthy:
		var surplus := maxf(float(group_depth - 1 - required), 0.0)
		return clampf(1.0 - 0.04 * minf(surplus, 2.0) + rank_bonus, low, high)
	return MarketNeeds.seller_mult(group_depth, required, group_rank)


static func _bonus_sum(factors: Array) -> float:
	var out := 0.0
	for raw in factors:
		var factor := str(raw)
		match factor:
			"homegrown_prospect":
				out += _num("homegrown_prospect_bonus", 0.40)
			"prized_prospect":
				out += _num("prized_prospect_bonus", 0.25)
			"key_star":
				out += _num("key_star_bonus", 0.25)
			"wealthy_seller":
				out += _num("wealthy_bonus", 0.15)
			"domestic_rival":
				out += _num("domestic_rival_bonus", 0.35)
	return out


static func _squad(club_id: String) -> Dictionary:
	if club_id == "":
		return {}
	var key := PLDatabase.current_path() + "|" + club_id
	if _squads.has(key):
		return _squads[key]
	var ovrs: Array = []
	var groups := {}
	for row in PLDatabase.rows(
			"SELECT ovr, pos FROM player WHERE club_id = ? AND id <> ''" + PlayerRoster.senior()
			+ " ORDER BY ovr DESC, id;", [club_id]):
		var ovr := int(row.get("ovr", 0))
		ovrs.append(ovr)
		var group := MarketNeeds.group_of(str(row.get("pos", "")))
		if not groups.has(group):
			groups[group] = []
		(groups[group] as Array).append(ovr)
	var out := {"ovrs": ovrs, "groups": groups}
	_squads[key] = out
	return out


static func _rankings_of(competition_id: String) -> Dictionary:
	var key := PLDatabase.current_path() + "|" + competition_id
	if _rankings.has(key):
		return _rankings[key]
	var out := {}
	var place := 0
	for row in PLDatabase.rows(
			"SELECT c.id AS id, COALESCE(f.reputation, 0) AS reputation FROM club c "
			+ "LEFT JOIN club_finance f ON f.club_id = c.id WHERE c.competition_id = ? "
			+ "AND c.stub = 0 ORDER BY reputation DESC, c.id ASC;", [competition_id]):
		place += 1
		out[str(row.get("id", ""))] = {"rank": place, "reputation": int(row.get("reputation", 0))}
	_rankings[key] = out
	return out


static func _rank(values: Array, ovr: int) -> int:
	var better := 0
	for raw in values:
		if int(raw) > ovr:
			better += 1
	return 1 + better


static func _num(key: String, fallback: float) -> float:
	return float(rules().get(key, fallback))


static func _int(key: String, fallback: int) -> int:
	return int(rules().get(key, fallback))
