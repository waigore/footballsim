class_name MarketRationale
extends RefCounted


const VERSION := 1
const PROSPECT := "prospect"
const SQUAD_DEPTH := "squad_depth"
const QUALITY_UPGRADE := "quality_upgrade"
const FIRST_OPTION := "first_option"
const SHED_TARGET := "shed_target"
const DEV_LOAN := "dev_loan"
const OPTION_EXERCISE := "option_exercise"
const FREE_AGENT_TOPUP := "free_agent_topup"
const TRACKS := [PROSPECT, SQUAD_DEPTH, QUALITY_UPGRADE, FIRST_OPTION, SHED_TARGET, DEV_LOAN,
	OPTION_EXERCISE, FREE_AGENT_TOPUP]
const WEIGHT_KINDS := ["multi_club", "affiliation", "scouting_pact", "corridor", "base"]
const PRICING_TRACKS := [PROSPECT, SHED_TARGET, SQUAD_DEPTH, QUALITY_UPGRADE]


static func build(track: String, club_id: String, player_id: String, day: String, fee: int,
		weekly_wage: int, extra: Dictionary = {}) -> String:
	if not TRACKS.has(track) or club_id == "" or player_id == "":
		return "{}"
	var player := PLRepository.shared().player(player_id)
	if player.is_empty():
		player = PLDatabase.row(
			"SELECT id, name, pos, age, ovr, club_id, homegrown_club_id FROM player "
			+ "WHERE id = ?;", [player_id])
	if player.is_empty():
		return "{}"
	var pos := str(player.get("pos", ""))
	var group := MarketNeeds.group_of(pos)
	var ovr := int(player.get("ovr", 0))
	var age := int(player.get("age", 0))
	var pot := DevelopmentView.potential(player_id, ovr)
	if pot <= 0:
		pot = ovr
	var contract := MarketDealRecords.active_contract(player_id)
	var value := MarketValuation.value(player, contract, day, pot)
	var ask := int(extra.get("ask", -1))
	if ask < 0:
		ask = ask_of(player, contract, day)
	var profile := MarketNeeds.profile(club_id)
	var league_median := int(profile.get("median", 0))
	if league_median <= 0:
		league_median = MarketNeeds.tier_median(PLRepository.competition_of(club_id))
	var row: Dictionary = (profile.get("groups", {}) as Dictionary).get(group, {})
	var depth := int(row.get("depth", 0))
	var required := int(row.get("required", MarketNeeds.required().get(group, 0)))
	var best := int(row.get("best", 0))
	var severity := float(row.get("severity", 0.0))
	var budget_before := maxi(MarketNeeds.budget(club_id), 0)
	var snap := {
		"v": VERSION,
		"track": track,
		"player": {
			"pos": pos, "group": group, "age": age, "ovr": ovr, "pot": pot, "value": value,
			"ask": ask, "listed": _listed(player_id),
		},
		"buyer_group": {
			"group": group, "league_median": league_median, "depth": depth,
			"required": required, "best_ovr": best, "severity": _round3(severity),
			"incumbents": _incumbents(club_id, group, player_id),
		},
		"finance": {
			"budget_before": budget_before, "fee": fee,
			"budget_share_pct": _share_pct(fee, budget_before),
			"wage_room_before": MarketDealRules.wage_headroom(club_id, player_id),
			"weekly_wage": weekly_wage,
		},
	}
	if track == PROSPECT:
		var source := prospect_source(club_id, str(player.get("club_id", "")))
		snap["prospect"] = {"pot_gap": pot - league_median,
			"weight_kind": str(source.get("weight_kind", "base")),
			"weight": float(source.get("weight", 1.0))}
	if track == DEV_LOAN or track == OPTION_EXERCISE:
		snap["loan"] = _loan_block(track, extra)
	var clause := int(extra.get("release_clause", 0))
	if clause > 0:
		snap["release_clause"] = {"amount": clause, "met": fee >= clause,
			"capped": bool(extra.get("clause_capped", false))}
	if PRICING_TRACKS.has(track):
		snap["pricing"] = _pricing(player, contract, day, pot, _listed(player_id), club_id,
			extra)
	return JSON.stringify(snap)


static func shortlist_track(profile: Dictionary, group: String, shed_marked: bool) -> String:
	if shed_marked:
		return SHED_TARGET
	var row: Dictionary = (profile.get("groups", {}) as Dictionary).get(group, {})
	var depth := int(row.get("depth", 0))
	var need := int(row.get("required", 0))
	var best := int(row.get("best", 0))
	var median := int(profile.get("median", 0))
	var short := 0.0
	if need > 0 and depth < need:
		short = float(need - depth) / float(need)
	var quality := 0.0
	var gap := float(maxi(MarketRules.count("need", "quality_gap", 3), 1))
	if depth <= 0:
		quality = 1.0
	elif median > 0 and best < median:
		quality = clampf(float(median - best) / gap, 0.0, 1.0)
	if depth < need and short * 0.6 >= quality * 0.4:
		return SQUAD_DEPTH
	return QUALITY_UPGRADE


static func prospect_source(buyer_id: String, seller_id: String) -> Dictionary:
	var buyer_country := _country(buyer_id)
	var seller_country := _country(seller_id)
	var link_kind := ""
	for link in ClubLinks.for_club(buyer_id):
		var row: Dictionary = link
		if str(row.get("parent_club_id", "")) == buyer_id \
				and str(row.get("feeder_club_id", "")) == seller_id:
			link_kind = str(row.get("kind", ""))
			break
	var kind := "base"
	if ["multi_club", "affiliation", "scouting_pact"].has(link_kind):
		kind = link_kind
	elif MarketProspects.corridor(seller_country, buyer_country):
		kind = "corridor"
	return {"weight_kind": kind,
		"weight": MarketProspects.weight_of(seller_country, buyer_country, link_kind)}


static func ask_of(player: Dictionary, contract: Dictionary, day: String) -> int:
	var player_id := str(player.get("id", ""))
	var pot := DevelopmentView.potential(player_id, int(player.get("ovr", 0)))
	var worth := MarketValuation.value(player, contract, day, pot)
	var pricing := MarketSellerPricing.evaluate(player, str(player.get("club_id", "")), "",
		worth, _listed(player_id), pot)
	return int(pricing.get("ask", 0))


static func _pricing(player: Dictionary, contract: Dictionary, day: String, pot: int,
		is_listed: bool, buyer_id: String, extra: Dictionary) -> Dictionary:
	var supplied: Variant = extra.get("pricing", null)
	if supplied is Dictionary and not (supplied as Dictionary).is_empty():
		return _normalize_pricing(supplied)
	var breakdown := MarketValuation.breakdown(player, contract, day, pot)
	var worth := int(breakdown.get("value", 0))
	var pricing := MarketSellerPricing.evaluate(player, str(player.get("club_id", "")),
		buyer_id, worth, is_listed, pot)
	return {
		"base_value": int(breakdown.get("base_value", 0)),
		"potential_mult": float(breakdown.get("potential_mult", 1.0)),
		"ask_mult": float(pricing.get("ask_mult", 0.0)),
		"refusal_floor": int(pricing.get("refusal_floor", 0)),
		"factors": pricing.get("factors", []),
	}


static func _normalize_pricing(raw: Dictionary) -> Dictionary:
	var factors: Array = []
	var raw_factors: Variant = raw.get("factors", [])
	if raw_factors is Array:
		for item in raw_factors:
			factors.append(str(item))
	return {
		"base_value": int(raw.get("base_value", 0)),
		"potential_mult": float(raw.get("potential_mult", 1.0)),
		"ask_mult": float(raw.get("ask_mult", 0.0)),
		"refusal_floor": int(raw.get("refusal_floor", 0)),
		"factors": factors,
	}


static func parse(raw: String) -> Dictionary:
	if raw.strip_edges() == "" or raw.strip_edges() == "{}":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return {}
	var snap: Dictionary = parsed
	if not _is_v1(snap):
		return {}
	return snap


static func track_of(raw: String) -> String:
	return str(parse(raw).get("track", ""))


static func normalize(raw: Variant) -> String:
	if raw == null:
		return "{}"
	var text := str(raw).strip_edges()
	if text == "" or text == "{}":
		return "{}"
	return text


static func is_empty(raw: Variant) -> bool:
	return normalize(raw) == "{}"


static func _is_v1(snap: Dictionary) -> bool:
	var version: Variant = snap.get("v", 0)
	if not (version is int or version is float):
		return false
	if float(version) != float(VERSION):
		return false
	return TRACKS.has(str(snap.get("track", "")))


static func _listed(player_id: String) -> bool:
	return MarketSellerPricing.listed(player_id)


static func _incumbents(club_id: String, group: String, exclude_id: String) -> Array:
	var picks: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name, pos, age, ovr FROM player WHERE club_id = ?" + PlayerRoster.senior()
			+ " AND id <> ?;", [club_id, exclude_id]):
		var pos := str(row.get("pos", ""))
		if MarketNeeds.group_of(pos) != group:
			continue
		picks.append({"id": str(row.get("id", "")), "name": str(row.get("name", "")),
			"pos": pos, "age": int(row.get("age", 0)), "ovr": int(row.get("ovr", 0))})
	picks.sort_custom(func(a, b):
		var left: Dictionary = a
		var right: Dictionary = b
		if int(left["ovr"]) != int(right["ovr"]):
			return int(left["ovr"]) > int(right["ovr"])
		if int(left["age"]) != int(right["age"]):
			return int(left["age"]) < int(right["age"])
		return str(left["id"]) < str(right["id"]))
	return picks.slice(0, mini(picks.size(), 4))


static func _loan_block(track: String, extra: Dictionary) -> Dictionary:
	if track == DEV_LOAN:
		return {"why": str(extra.get("why", "surplus")),
			"parent_median": int(extra.get("parent_median", 0)),
			"linked_feeder": bool(extra.get("linked_feeder", false))}
	return {"kind": str(extra.get("kind", "option")),
		"trigger_kind": str(extra.get("trigger_kind", ""))}


static func _share_pct(fee: int, budget: int) -> int:
	if fee <= 0:
		return 0
	if budget <= 0:
		return 999
	return clampi(int(round(float(fee) * 100.0 / float(budget))), 0, 999)


static func _round3(value: float) -> float:
	return float(int(round(value * 1000.0))) / 1000.0


static func _country(club_id: String) -> String:
	return str(MarketDealRules.club_row(club_id).get("country", ""))
