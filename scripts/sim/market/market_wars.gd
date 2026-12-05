class_name MarketWars
extends RefCounted


const WAR := "market_war"
const BID := "market_bid"
const OPEN := "open"
const SETTLED := "settled"
const COLLAPSED := "collapsed"
const BLOCKED := "blocked"
const EXPIRED := "expired"
const ACTIVE := "active"
const WITHDRAWN := "withdrawn"
const LOST := "lost"
const WON := "won"

static var _due_key := ""


static func available() -> bool:
	return MarketWarRecords.available()


static func load_war(war_id: String) -> Dictionary:
	return MarketWarRecords.load(war_id)


static func bids(war_id: String, only_active: bool = false) -> Array:
	return MarketWarRecords.bids(war_id, only_active)


static func events(war_id: String) -> Array:
	return MarketWarRecords.events(war_id)


static func live_for(player_id: String) -> Dictionary:
	return MarketWarRecords.live_for(player_id)


static func open_for_club(club_id: String) -> Array:
	return MarketWarRecords.open_for_club(club_id)


static func blocked(player_id: String, window_id: String) -> bool:
	return MarketWarRecords.blocked(player_id, window_id)


static func committed(club_id: String) -> int:
	return MarketNeeds.committed(club_id)


static func open(save: LeagueSave, buyer_id: String, player_id: String, terms: Dictionary,
		date: String) -> Dictionary:
	return MarketWarBids.open(save, buyer_id, player_id, terms, date)


static func join(war_id: String, buyer_id: String, terms: Dictionary, date: String) -> Dictionary:
	return MarketWarBids.join(war_id, buyer_id, terms, date)


static func raise(war_id: String, buyer_id: String, terms: Dictionary, date: String) -> Dictionary:
	return MarketWarBids.raise(war_id, buyer_id, terms, date)


static func withdraw(war_id: String, buyer_id: String, date: String,
		reason: String = "") -> Dictionary:
	return MarketWarBids.withdraw(war_id, buyer_id, date, reason)


static func collapse(war_id: String, date: String, reason: String = "") -> Dictionary:
	return MarketWarBids.collapse(war_id, date, reason)


static func collapse_open(date: String, reason: String = "season_end") -> int:
	return MarketWarBids.collapse_open(date, reason)


static func block(war_id: String, date: String) -> Dictionary:
	return MarketWarBids.block(war_id, date)


static func force(war_id: String, bid_id: String, date: String) -> Dictionary:
	return MarketWarSettle.force(war_id, bid_id, date)


static func resolve(war_id: String, date: String) -> Dictionary:
	return MarketWarSettle.resolve(war_id, date)


static func due(save: LeagueSave, day: String) -> Dictionary:
	return MarketWarSettle.due(save, day)
