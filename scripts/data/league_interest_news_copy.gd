class_name LeagueInterestNewsCopy
extends RefCounted


const FALLBACK_REGISTRATION := "registration rules blocked the move"

const REGISTRATION_REASONS := {
	"list_full": "squad list full",
	"homegrown_min": "homegrown quota",
	"association_trained_min": "association-trained quota",
	"italy_club_min": "Italian club-trained quota",
	"italy_association_min": "Italian association-trained quota",
	"non_eu_cap": "non-EU quota",
	"window_closed": "window closed",
	"permit": "work permit",
	"ffp": "FFP embargo",
}

const REASON_PHRASES := {
	"window_closed": "window closed",
	"no_clearance": "no clearance",
	"no_valid_bid": "no valid bid",
	"no_bids": "no bids",
	"wage_budget": "wage budget",
	"refused_consent": "player declined",
	"terms_incomplete": "terms incomplete",
	"no_cash": "not enough cash",
	"ffp": "FFP",
	"list_refused": "list rules",
	"god_blocked": "blocked",
	"outbid": "outbid",
	"ai_withdraw": "bidder withdrew",
	"alone": "no rival bids",
	"season_end": "season ended",
	"live_deal": "another live deal",
	"live_war": "another live war",
	"permit": "work permit",
	"arrears": "arrears",
	"list_full": "squad list full",
	"homegrown_min": "homegrown quota",
	"association_trained_min": "association-trained quota",
	"italy_club_min": "Italian club-trained quota",
	"italy_association_min": "Italian association-trained quota",
	"non_eu_cap": "non-EU quota",
	"contract": "contract error",
	"no_deal": "no deal",
	"name_clash": "shares the manager's name",
}


static func safe_text(value: Variant) -> String:
	if value == null:
		return ""
	var text := str(value)
	if text == "<null>":
		return ""
	return text


static func club_label(club_id: String, hint: String) -> String:
	var name := safe_text(hint)
	if name == "":
		return safe_text(club_id)
	return name


static func humanize_registration(code: String) -> String:
	var key := safe_text(code).strip_edges().to_lower()
	return str(REGISTRATION_REASONS.get(key, FALLBACK_REGISTRATION))


static func short_reason(code: String) -> String:
	var key := safe_text(code).strip_edges().to_lower()
	if key == "":
		return "no reason given"
	if REASON_PHRASES.has(key):
		return str(REASON_PHRASES[key])
	return key.replace("_", " ")


static func day_label(date: String) -> String:
	var full := FixtureCalendar.day_label(date)
	if full == "":
		return ""
	var parts := full.split("/")
	if parts.size() >= 2:
		return "%s/%s" % [parts[0], parts[1]]
	return full


static func header_day(date: String) -> String:
	var full := FixtureCalendar.day_label(date)
	if full == "":
		return ""
	var parts := full.split("/")
	if parts.size() >= 2:
		return "%s %s" % [parts[0], parts[1]]
	return full


static func move_line(seller_id: String, seller_name: String, buyer_id: String, buyer_name: String,
		stacked: bool = false) -> String:
	var left := club_label(seller_id, seller_name).to_upper()
	var right := club_label(buyer_id, buyer_name).to_upper()
	if left != "" and right != "":
		if stacked:
			return "%s\n↓\n%s" % [left, right]
		return "%s → %s" % [left, right]
	if left != "":
		return left
	return right


static func detail_line(club_id: String, club_name: String, other_id: String,
		other_name: String) -> String:
	var left := club_label(club_id, club_name).to_upper()
	var right := ""
	if safe_text(other_id) != "" or safe_text(other_name) != "":
		right = club_label(other_id, other_name).to_upper()
	if right == left:
		right = ""
	if left != "" and right != "":
		return "%s → %s" % [left, right]
	if left != "":
		return left
	return right


static func stage_line(kind: String, detail: String, payload: Dictionary,
		buyer_name: String, player_name: String) -> String:
	var state := safe_text(payload.get("deal_state", ""))
	var code := safe_text(payload.get("detail", detail))
	var cleared := bool(payload.get("cleared", false)) or code == "cleared"
	var buyer := safe_text(buyer_name)
	var player := safe_text(player_name)
	match kind:
		"interest_open":
			return "Bid opened — %s entered the race" % buyer if buyer != "" else "Bid opened"
		"bid_raised":
			if code == "first_option":
				return "FIRST OPTION — %s matched the lead" % buyer if buyer != "" else "FIRST OPTION"
			return "Bid raised — %s improved their offer" % buyer if buyer != "" else "Bid raised"
		"bid_withdrawn":
			return "Bid withdrawn — %s left the race" % buyer if buyer != "" else "Bid withdrawn"
		"war_resolved":
			if state == "clearance_pending":
				return "Deal agreed — waiting on international clearance"
			if buyer != "" and player != "":
				return "Deal settled — %s won; %s joins %s" % [buyer, player, buyer]
			if buyer != "":
				return "Deal settled — %s won" % buyer
			return "Deal settled"
		"signed", "forced":
			if state == "clearance_pending":
				return "Deal agreed — waiting on international clearance"
			if cleared:
				return "Cleared and signed — move completed"
			if player != "" and buyer != "":
				return "Signed — %s joins %s" % [player, buyer]
			return "Signed — move completed"
		"unregistered":
			return "Signed but not listed — cannot register (%s)" % humanize_registration(code)
		"failed", "war_collapsed":
			return "Deal failed — %s" % short_reason(code)
		"blocked", "war_blocked":
			return "Deal blocked — %s" % short_reason(code)
		"rumour":
			if buyer != "" and player != "":
				return "Rumour — %s linked with %s" % [buyer, player]
			return "Rumour — transfer talks"
	var label := kind.replace("_", " ").capitalize()
	if player != "" and buyer != "":
		return "%s — %s to %s" % [label, player, buyer]
	return label


static func outcome_line(kind: String, detail: String, payload: Dictionary,
		_buyer_name: String = "") -> String:
	var code := safe_text(payload.get("detail", detail))
	var state := safe_text(payload.get("deal_state", ""))
	match kind:
		"unregistered":
			return "Signed but not listed · %s" % humanize_registration(code)
		"signed", "forced":
			if state == "clearance_pending":
				return "Deal agreed · waiting on international clearance"
			return "Completed · signed"
		"war_resolved":
			if state == "clearance_pending":
				return "Deal agreed · waiting on international clearance"
			return "Completed · signed"
		"failed", "war_collapsed":
			return "Deal failed · %s" % short_reason(code)
		"blocked", "war_blocked":
			return "Deal blocked · %s" % short_reason(code)
		"interest_open":
			return "Bidding open"
		"bid_raised":
			return "FIRST OPTION · matched" if code == "first_option" else "Bid raised"
		"bid_withdrawn":
			return "Bid withdrawn"
		"rumour":
			return "Rumour · linked"
	return "%s · %s" % [kind.replace("_", " ").capitalize(), short_reason(code)]


static func payload_dict(text: String) -> Dictionary:
	if text == "":
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}
