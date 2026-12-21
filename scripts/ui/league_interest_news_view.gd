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

const FLAT_TRANSFER_KINDS := [
	"shed", "relisted", "released", "ffp_embargo", "ffp_lift", "ffp_book", "ffp_clear",
	"loan", "loan_converted", "loan_option", "loan_recall", "loan_expiry",
]


static func group_of(kind: String) -> String:
	match kind:
		LeagueInterestEvent.KIND_INJURY:
			return "injuries"
		LeagueInterestEvent.KIND_SUSPENSION:
			return "suspensions"
		LeagueInterestEvent.KIND_JOB:
			return "jobs"
	return "transfers"


static func build(screen: Object, _state: Dictionary, season: LeagueSeasonCore) -> Dictionary:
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
	var keys := _saga_keys(all)
	if not keys.is_empty():
		var known := {}
		for raw in all:
			known[int((raw as Dictionary).get("id", 0))] = true
		for raw in LeagueInterestEvent.sagas(season.save, keys):
			var row_id := int((raw as Dictionary).get("id", 0))
			if not known.has(row_id):
				all.append(raw)
				known[row_id] = true
	var context := LeagueInterestEvent.saga_context(keys) if not keys.is_empty() else {}
	var groups := {}
	var flat_cards: Array = []
	for raw in all:
		var row: Dictionary = raw
		var group := group_of(str(row.get("kind", "")))
		if _saga_eligible(row):
			var key := str(row.get("saga_key", ""))
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(row)
		else:
			flat_cards.append(_decorate(row, group))
	var cards: Array = flat_cards + LeagueInterestNewsSagas.build(groups, context)
	cards.sort_custom(_card_before)
	var counts := {"all": 0, "transfers": 0, "injuries": 0, "suspensions": 0, "jobs": 0}
	var clubs: Array = []
	var rows: Array = []
	var fresh := 0
	for raw in cards:
		var card: Dictionary = raw
		if club != "" and not _in_club(card, club):
			continue
		if club != "" and bool(card.get("saga", false)):
			card = card.duplicate()
			card["club_id"] = club
			card["club_name"] = _lens_name(raw, club)
		var group := str(card.get("group", "transfers"))
		counts["all"] = int(counts["all"]) + 1
		if counts.has(group):
			counts[group] = int(counts[group]) + 1
		if bool(card.get("new", false)):
			fresh += 1
		for id in _card_clubs(card):
			if not clubs.has(id):
				clubs.append(id)
		if filter != "" and filter != group:
			continue
		rows.append(card)
	view["events"] = rows
	view["counts"] = counts
	view["new_count"] = fresh
	view["clubs"] = LeagueClubs.rows(clubs)
	return view


static func _saga_keys(rows: Array) -> Array:
	var keys: Array = []
	for raw in rows:
		if not _saga_eligible(raw as Dictionary):
			continue
		var key := str((raw as Dictionary).get("saga_key", ""))
		if key != "" and not keys.has(key):
			keys.append(key)
	return keys


static func _saga_eligible(row: Dictionary) -> bool:
	if str(row.get("saga_key", "")) == "":
		return false
	var kind := str(row.get("kind", ""))
	if kind != LeagueInterestEvent.KIND_TRANSFER and not LeagueInterestEvent.is_transfer(kind):
		return false
	return not FLAT_TRANSFER_KINDS.has(str(row.get("subkind", "")))


static func _card_before(left: Dictionary, right: Dictionary) -> bool:
	var a := str(left.get("date", ""))
	var b := str(right.get("date", ""))
	if a != b:
		return a > b
	return str(left.get("sort_key", "")) > str(right.get("sort_key", ""))


static func _card_clubs(card: Dictionary) -> Array:
	var ids: Array = []
	for raw_id in card.get("club_ids", []):
		var id := str(raw_id)
		if id != "" and not ids.has(id):
			ids.append(id)
	for key in ["club_id", "other_club_id"]:
		var id := str(card.get(key, ""))
		if id != "" and not ids.has(id):
			ids.append(id)
	return ids


static func _in_club(card: Dictionary, club: String) -> bool:
	return _card_clubs(card).has(club)


static func _lens_name(card: Dictionary, club: String) -> String:
	if club == str(card.get("buyer_id", "")):
		return str(card.get("buyer_name", club))
	if club == str(card.get("seller_id", "")):
		return str(card.get("seller_name", club))
	return club


static func _decorate(row: Dictionary, group: String) -> Dictionary:
	var kind := str(row.get("kind", ""))
	var subkind := str(row.get("subkind", ""))
	var club_id := str(row.get("club_id", ""))
	var other_id := str(row.get("other_club_id", ""))
	var club_name := LeagueInterestNewsCopy.safe_text(row.get("club_name", ""))
	if club_name == "":
		club_name = club_id
	var other_name := LeagueInterestNewsCopy.safe_text(row.get("other_name", ""))
	if other_name == "" and other_id != "":
		other_name = other_id
	var player_name := LeagueInterestNewsCopy.safe_text(row.get("player_name", "")).to_upper()
	var manager_name := LeagueInterestNewsCopy.safe_text(row.get("manager_name", "")).to_upper()
	var payload := _payload(str(row.get("payload", "")))
	var headline := ""
	var detail := ""
	var outcome := ""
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
			var label := str(TRANSFER_LABELS.get(subkind, subkind.to_upper()))
			headline = "%s · %s" % [label, player_name] if player_name != "" else label
			outcome = LeagueInterestNewsCopy.outcome_line(subkind,
				str(payload.get("detail", "")), payload, club_name)
			if subkind == "unregistered":
				detail = outcome
			else:
				detail = LeagueInterestNewsCopy.detail_line(club_id, club_name, other_id,
					other_name)
	var door := _door(kind, row, club_id)
	var clubs: Array = []
	if club_id != "":
		clubs.append(club_id)
	if other_id != "" and not clubs.has(other_id):
		clubs.append(other_id)
	var row_id := int(row.get("id", 0))
	return {"id": row_id, "kind": kind, "group": group,
		"badge": _badge(group), "date": str(row.get("date", "")),
		"club_id": club_id, "club_name": club_name,
		"other_club_id": other_id, "other_club_name": other_name,
		"club_ids": clubs, "headline": headline, "detail": detail, "outcome": outcome,
		"new": int(row.get("viewed", 0)) == 0, "door": door, "saga": false,
		"sort_key": "flat:%08d" % row_id}


static func _door(kind: String, row: Dictionary, club_id: String) -> String:
	if kind == LeagueInterestEvent.KIND_JOB:
		var news_id := str(row.get("ref_id", ""))
		return "jobnews:" + news_id if news_id != "" and news_id != "0" else "club:" + club_id
	if kind == LeagueInterestEvent.KIND_TRANSFER or LeagueInterestEvent.is_transfer(kind):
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
	return LeagueInterestNewsCopy.payload_dict(text)
