class_name TestRationaleScreen
extends RefCounted


var season: Variant = null
var touch := false
var deal_id := ""
var war_id := ""
var state := LeagueUiState.new()
var refreshes := 0


func _init(owner: Variant = null) -> void:
	season = owner


func refresh() -> void:
	refreshes += 1


static func sign_deal(save: Variant, seller: String, buyer: String, player: String,
		rationale: String, date: String) -> String:
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var terms := {"fee": 5_000_000, "wage": maxi(wage, 5000), "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0, "rationale": rationale}
	var deal := str(MarketDeals.propose(save, seller, buyer, player, terms, date).get("deal", ""))
	if deal == "":
		return ""
	MarketDeals.force(deal, date)
	return deal
