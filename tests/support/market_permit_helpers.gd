class_name TestMarketPermitHelpers
extends RefCounted


static func agreed_code() -> String:
	return MarketDealRecords.AGREED


static func signed_code() -> String:
	return MarketDealRecords.SIGNED


static func active_contract(player: String) -> Dictionary:
	return MarketDealRecords.active_contract(player)


static func propose(save, from_club: String, to_club: String, player: String,
		terms: Dictionary, date: String) -> Dictionary:
	return MarketDeals.propose(save, from_club, to_club, player, terms, date)


static func agree(deal: String, date: String, options: Dictionary = {}) -> Dictionary:
	return MarketDeals.agree(deal, date, options)


static func seal(deal: String, date: String, options: Dictionary = {}) -> Dictionary:
	return MarketDeals.seal(deal, date, options)


static func wiki_page(page: String, id: String) -> Dictionary:
	return WikiModel.page(page, id)


static func wiki_team() -> String:
	return WikiModel.TEAM


static func deal_mode() -> String:
	return LeagueModes.MODE_DEAL
