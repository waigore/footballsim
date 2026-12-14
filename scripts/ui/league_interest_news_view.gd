class_name LeagueInterestNewsView
extends RefCounted


const GROUPS := [
	{"id": "all", "label": "ALL"},
	{"id": "transfers", "label": "TRANSFERS"},
	{"id": "injuries", "label": "INJURIES"},
	{"id": "suspensions", "label": "SUSPENSIONS"},
	{"id": "jobs", "label": "JOBS"},
]

const TRANSFER_LABELS := {
	"signed": "SIGNED", "forced": "FORCED THROUGH", "war_resolved": "DEAL WON",
	"interest_open": "BID OPENED", "bid_raised": "BID RAISED", "bid_withdrawn": "BID WITHDRAWN",
	"failed": "DEAL FAILED", "blocked": "DEAL BLOCKED", "war_collapsed": "BIDDING COLLAPSED",
	"war_blocked": "BIDDING BLOCKED", "loan": "LOAN", "loan_converted": "LOAN MADE PERMANENT",
	"loan_option": "LOAN OPTION", "loan_recall": "LOAN RECALL", "loan_expiry": "LOAN EXPIRED",
	"unregistered": "UNREGISTERED", "shed": "SHED", "relisted": "RELISTED", "released": "RELEASED",
	"ffp_embargo": "FFP EMBARGO", "ffp_lift": "FFP EMBARGO LIFTED", "ffp_book": "FFP CHARGE",
	"ffp_clear": "FFP CLEARED", "rumour": "RUMOUR",
}


static func group_of(kind: String) -> String:
	match kind:
		LeagueInterestEvent.KIND_INJURY:
			return "injuries"
		LeagueInterestEvent.KIND_SUSPENSION:
			return "suspensions"
		LeagueInterestEvent.KIND_JOB:
			return "jobs"
	return "transfers"


static func build(screen: Object, state: Dictionary, season: LeagueSeason) -> Dictionary:
	var touch := bool(screen.touch)
	var filter := str(screen.get_meta("inews_filter", ""))
	var club := str(screen.get_meta("inews_club", ""))
	var view := {"events": [], "touch": touch, "date": "", "filter": filter, "club": club,
		"groups": GROUPS, "clubs": [], "counts": {}, "new_count": 0}
	if season == null or season.save == null:
		return view
	var date := str(season.save.current_date())
	view["date"] = date
	var all := LeagueInterestEvent.feed(season.save, 300)
	var counts := {"all": 0, "transfers": 0, "injuries": 0, "suspensions": 0, "jobs": 0}
	var clubs: Array = []
	var rows: Array = []
	for raw in all:
		var row: Dictionary = raw
		var group := group_of(str(row.get("kind", "")))
		counts["all"] = int(counts["all"]) + 1
		counts[group] = int(counts[group]) + 1
		var club_id := str(row.get("club_id", ""))
		if not clubs.has(club_id):
			clubs.append(club_id)
		if filter != "" and filter != group:
			continue
		if club != "" and club_id != club and str(row.get("other_club_id", "")) != club:
			continue
		rows.append(_decorate(row, group))
	view["events"] = rows
	view["counts"] = counts
	view["new_count"] = LeagueInterestEvent.count(season.save, 0)
	view["clubs"] = LeagueClubs.rows(clubs)
	return view


static func _decorate(row: Dictionary, group: String) -> Dictionary:
	var kind := str(row.get("kind", ""))
	var subkind := str(row.get("subkind", ""))
	var club_id := str(row.get("club_id", ""))
	var other_id := str(row.get("other_club_id", ""))
	var club_name := str(row.get("club_name", club_id))
	var other_name := str(row.get("other_name", other_id))
	var player_name := str(row.get("player_name", "")).to_upper()
	var manager_name := str(row.get("manager_name", "")).to_upper()
	var payload := _payload(str(row.get("payload", "")))
	var headline := ""
	var detail := ""
	match kind:
		LeagueInterestEvent.KIND_INJURY:
			headline = "%s INJURED · %s" % [player_name, subkind.to_upper()]
			detail = "%s · RETURNS %s" % [club_name, SeasonAvailability.recovery_label(
				int(payload.get("days", 0)))]
		LeagueInterestEvent.KIND_SUSPENSION:
			headline = "%s SUSPENDED · %s" % [player_name, _ban_reason(subkind)]
			detail = "%s · %s" % [club_name, _competition(str(payload.get("competition", "")))]
		LeagueInterestEvent.KIND_JOB:
			headline = JobNews.headline({"kind": subkind, "club_name": club_name,
				"manager_name": manager_name, "from_name": other_name,
				"detail": str(payload.get("detail", ""))})
			detail = "%s · %s" % [club_name, manager_name]
		_:
			headline = "%s · %s" % [str(TRANSFER_LABELS.get(subkind, subkind.to_upper())), player_name]
			detail = club_name if other_name == "" else "%s  →  %s" % [club_name, other_name]
	var door := _door(kind, row, club_id)
	return {"id": int(row.get("id", 0)), "kind": kind, "group": group,
		"badge": _badge(group), "date": str(row.get("date", "")),
		"club_id": club_id, "club_name": club_name, "headline": headline, "detail": detail,
		"new": int(row.get("viewed", 0)) == 0, "door": door}


static func _door(kind: String, row: Dictionary, club_id: String) -> String:
	if kind == LeagueInterestEvent.KIND_JOB:
		var news_id := str(row.get("ref_id", ""))
		return "jobnews:" + news_id if news_id != "" and news_id != "0" else "club:" + club_id
	if kind == LeagueInterestEvent.KIND_TRANSFER:
		var ref_id := str(row.get("ref_id", ""))
		var ref_kind := str(row.get("ref_kind", ""))
		if ref_kind == "war" and ref_id != "":
			return "war:" + ref_id
		if ref_kind == "deal" and ref_id != "":
			return "deal:" + ref_id
		return "club:" + club_id
	var player := str(row.get("player_id", ""))
	if player != "":
		return EntityLabel.player_door(player)
	return EntityLabel.club_door(club_id)


static func _badge(group: String) -> String:
	match group:
		"injuries":
			return "INJURY"
		"suspensions":
			return "SUSPENSION"
		"jobs":
			return "JOB"
	return "TRANSFER"


static func _ban_reason(reason: String) -> String:
	match reason:
		"red":
			return "RED CARD"
		"second_yellow":
			return "TWO YELLOWS"
		"yellow":
			return "YELLOW CARDS"
	return reason.to_upper()


static func _competition(competition_id: String) -> String:
	if competition_id == "":
		return "ALL COMPETITIONS"
	return str(PLRepository.shared().competition_name(competition_id)).to_upper()


static func _payload(text: String) -> Dictionary:
	if text == "":
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}
