class_name LeagueInterestAlerts
extends RefCounted


const BIT_SIGNED := 1
const BIT_BIDS := 2
const BIT_FAILED := 4
const BIT_LOANS := 8
const BIT_SQUAD := 16
const BIT_FFP := 32
const BIT_RUMOUR := 64

const ALL := BIT_SIGNED | BIT_BIDS | BIT_FAILED | BIT_LOANS | BIT_SQUAD | BIT_FFP
const DEFAULT_MASK := ALL

const CATEGORIES := [
	{"id": "signed", "label": "SIGNED / COMPLETED DEALS", "bit": BIT_SIGNED,
		"kinds": ["signed", "forced", "war_resolved"]},
	{"id": "bids", "label": "BIDDING WARS & OFFERS", "bit": BIT_BIDS,
		"kinds": ["interest_open", "bid_raised", "bid_withdrawn"]},
	{"id": "failed", "label": "FAILED / BLOCKED DEALS", "bit": BIT_FAILED,
		"kinds": ["failed", "blocked", "war_collapsed", "war_blocked"]},
	{"id": "loans", "label": "LOANS", "bit": BIT_LOANS,
		"kinds": ["loan", "loan_converted", "loan_option", "loan_recall", "loan_expiry"]},
	{"id": "squad", "label": "SQUAD & REGISTRATION", "bit": BIT_SQUAD,
		"kinds": ["unregistered", "shed", "relisted", "released"]},
	{"id": "ffp", "label": "FFP SANCTIONS & EMBARGOES", "bit": BIT_FFP,
		"kinds": ["ffp_embargo", "ffp_lift", "ffp_book", "ffp_clear"]},
	{"id": "rumour", "label": "RUMOURS", "bit": BIT_RUMOUR,
		"kinds": ["rumour"]},
]


static func mask_for(save: LeagueSave, club_id: String) -> int:
	if save == null or club_id == "":
		return DEFAULT_MASK
	if not LeagueInterest.ready(save):
		return DEFAULT_MASK
	var row := PLDatabase.row(
		"SELECT transfers_mask FROM league_interest_alerts WHERE club_id = ?;", [club_id])
	if row.is_empty():
		return DEFAULT_MASK
	return int(row.get("transfers_mask", DEFAULT_MASK))


static func set_mask(save: LeagueSave, club_id: String, mask: int) -> bool:
	if save == null or club_id == "":
		return false
	save.ensure_open()
	return PLDatabase.execute(
		"INSERT INTO league_interest_alerts (club_id, transfers_mask) VALUES (?, ?) "
		+ "ON CONFLICT(club_id) DO UPDATE SET transfers_mask = excluded.transfers_mask;",
		[club_id, mask & (ALL | BIT_RUMOUR)])


static func ensure(save: LeagueSave, club_id: String) -> void:
	if save == null or club_id == "":
		return
	save.ensure_open()
	PLDatabase.execute(
		"INSERT INTO league_interest_alerts (club_id, transfers_mask) VALUES (?, ?) "
		+ "ON CONFLICT(club_id) DO NOTHING;", [club_id, DEFAULT_MASK])


static func reset(save: LeagueSave, club_id: String) -> bool:
	return set_mask(save, club_id, DEFAULT_MASK)


static func remove(save: LeagueSave, club_id: String) -> void:
	if save == null or club_id == "":
		return
	save.ensure_open()
	PLDatabase.execute("DELETE FROM league_interest_alerts WHERE club_id = ?;", [club_id])


static func flip(mask: int, bit: int) -> int:
	return mask ^ bit


static func has(mask: int, bit: int) -> bool:
	return (mask & bit) != 0


static func bit_for(kind: String) -> int:
	for category in CATEGORIES:
		if (category["kinds"] as Array).has(kind):
			return int(category["bit"])
	return 0


static func allows_kind(mask: int, kind: String) -> bool:
	var bit := bit_for(kind)
	return bit == 0 or (mask & bit) != 0


static func category(category_id: String) -> Dictionary:
	for entry in CATEGORIES:
		if str(entry["id"]) == category_id:
			return entry
	return {}
