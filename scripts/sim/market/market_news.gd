class_name MarketNews
extends RefCounted


const RUMOUR := "rumour"
const SIGNED := "signed"
const BLOCKED := "blocked"
const FAILED := "failed"
const FORCED := "forced"
const INTEREST_OPEN := "interest_open"
const BID_RAISED := "bid_raised"
const BID_WITHDRAWN := "bid_withdrawn"
const WAR_RESOLVED := "war_resolved"
const WAR_COLLAPSED := "war_collapsed"
const WAR_BLOCKED := "war_blocked"
const UNREGISTERED := "unregistered"
const SHED := "shed"
const RELISTED := "relisted"
const RELEASED := "released"
const FFP_EMBARGO := "ffp_embargo"
const FFP_LIFT := "ffp_lift"
const FFP_BOOK := "ffp_book"
const FFP_CLEAR := "ffp_clear"
const FFP_KINDS := [FFP_EMBARGO, FFP_LIFT, FFP_BOOK, FFP_CLEAR]
const LISTING_KINDS := [SHED, RELISTED, RELEASED]
const WAR_KINDS := [INTEREST_OPEN, BID_RAISED, BID_WITHDRAWN, WAR_RESOLVED, WAR_COLLAPSED,
	WAR_BLOCKED]
const WAR_LIVE := "war_live"

const CAP := 500
const DIGEST_ROWS := 12
const RUMOUR_FEE := 5_000_000
const RUMOUR_TOP := 6

static var _ready_path := ""
static var _ready := false


static func available() -> bool:
	var path := PLDatabase.current_path()
	if path == _ready_path and path != "":
		return _ready
	_ready_path = path
	_ready = path != "" and not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'market_news';").is_empty()
	return _ready


static func on_state(deal_id: String, state: String, date: String) -> void:
	MarketNewsWrite.on_state(deal_id, state, date)


static func create(kind: String, deal: Dictionary, date: String) -> bool:
	return MarketNewsWrite.create(kind, deal, date)


static func war(kind: String, war: Dictionary, date: String, bidder_id: String = "",
		detail: String = "") -> bool:
	return MarketNewsWrite.war(kind, war, date, bidder_id, detail)


static func registration(club_id: String, player_id: String, competition_id: String,
		code: String, date: String) -> bool:
	return MarketNewsWrite.registration(club_id, player_id, competition_id, code, date)


static func listing(kind: String, club_id: String, player_id: String, competition_id: String,
		date: String, detail: String = "") -> bool:
	return MarketNewsWrite.listing(kind, club_id, player_id, competition_id, date, detail)


static func ffp(kind: String, club_id: String, points: int, date: String,
		season: int = -1) -> bool:
	return MarketNewsWrite.ffp(kind, club_id, points, date, season)


static func count(season_index: int = -1) -> int:
	return MarketNewsFeed.count(season_index)


static func digest(date: String) -> Array:
	return MarketNewsFeed.digest(date)


static func _newest_first(a: Dictionary, b: Dictionary) -> bool:
	return MarketNewsFeed.newest_first(a, b)


static func _live(date: String, seen: Dictionary) -> Array:
	return MarketNewsFeed.live(date, seen)


static func feed(season_index: int = -1, limit: int = 50, date: String = "") -> Array:
	return MarketNewsFeed.feed(season_index, limit, date)


static func headline(item: Dictionary) -> String:
	return MarketNewsFeed.headline(item)


static func invalidate() -> void:
	_ready_path = ""
	_ready = false

