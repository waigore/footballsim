class_name MarketDealCopy
extends RefCounted


const REASON_CUP_TIED := "cup_tied"
const STATE_CLEARANCE := "AWAITING CLEARANCE"
const REFUSAL_FALLBACK := "THE GAME REFUSED IT"

const STATES := {
	"proposed": "NAMED",
	"negotiating": "IN TALKS",
	"agreed": "AGREED",
	"clearance_pending": "AWAITING CLEARANCE",
	"signed": "SIGNED",
	"withdrawn": "WITHDRAWN",
	"failed": "FAILED",
	"blocked": "BLOCKED",
}

const REASONS := {
	"window_closed": "THE WINDOW IS CLOSED",
	"not_at_club": "HE IS NOT AT THAT CLUB",
	"live_deal": "ANOTHER DEAL IS LIVE",
	"terms_incomplete": "THE TERMS ARE INCOMPLETE",
	"refused_consent": "THE PLAYER SAID NO",
	"no_cash": "THE BUYER CANNOT PAY",
	"arrears": "THE CLUB IS IN ARREARS",
	"wage_budget": "OVER THE WAGE BUDGET",
	"ffp": "OVER THE FFP LINE",
	"list_refused": "THE LIST REFUSES HIM",
	"list_full": "THE LIST IS FULL",
	"homegrown_min": "TOO FEW HOMEGROWN",
	"association_trained_min": "TOO FEW ASSOCIATION-TRAINED",
	"italy_club_min": "TOO FEW CLUB-TRAINED",
	"italy_association_min": "TOO FEW ASSOCIATION-TRAINED",
	"non_eu_cap": "OVER THE NON-EU CAP",
	"senior_non_eu_cap": "OVER THE SENIOR NON-EU CAP",
	"foreign_cap": "OVER THE FOREIGN CAP",
	"senior_foreign_cap": "OVER THE SENIOR FOREIGN CAP",
	"non_local_cap": "OVER THE NON-LOCAL CAP",
	"visa_cap": "OVER THE VISA CAP",
	"visa_u20_cap": "OVER THE UNDER-20 VISA CAP",
	"roster_min": "BELOW THE 18-PLAYER ROSTER",
	"salary_cap": "OVER THE SALARY CAP",
	"domestic_min": "TOO FEW TURKISH PLAYERS",
	"no_non_eu_place": "NO NON-EU PLACE",
	"permit": "NO PERMIT",
	"keeper_min": "THE TWO-KEEPER FLOOR",
	"no_clearance": "NO CLEARANCE",
	"god_blocked": "BLOCKED BY GOD",
	"academy_player": "HE IS IN THE ACADEMY",
	"name_clash": "SHARES THE MANAGER'S NAME",
	"cup_tied": "CUP-TIED WHERE HE MOVES",
	"war_closed": "THE NEGOTIATION HAS CLOSED",
	"no_bid": "THAT BID IS NO LONGER LIVE",
	"outbid": "THAT BID IS NO LONGER LIVE",
	"recall_obligation": "HE CANNOT BE RECALLED",
	"not_an_option": "NO OPTION TO BUY",
	"loan_back": "THE LOAN BACK WAS REFUSED",
	"registration": "HE CANNOT BE REGISTERED",
}

const GATES := {
	"window": "WINDOW",
	"club": "CLUB",
	"terms": "TERMS",
	"consent": "PLAYER CONSENT",
	"cash": "CASH",
	"wage_budget": "WAGE BUDGET",
	"ffp": "FFP",
	"list": "SQUAD LIST",
	"permit": "PERMIT",
	"cup_tied": "CUP-TIED",
}

const PASSES := {
	"sealed": "SEALED",
	"at signing": "PASSED AT SIGNING",
	"wage_budget_override": "OVERRIDDEN BY GOD · WAGE BUDGET",
	"ffp_override": "OVERRIDDEN BY GOD · FFP",
	"arrears_override": "OVERRIDDEN BY GOD · ARREARS",
	"free agent": "FREE AGENT",
	"forced": "OVERRIDDEN BY GOD",
	"obligation": "LOAN OBLIGATION",
	"cleared": "CLEARED",
	"completeness": "COMPLETENESS",
	"release_clause": "RELEASE CLAUSE",
	"obligation_breach": "OBLIGATION BREACH",
}


static func state(state: String) -> String:
	return str(STATES.get(state, state.to_upper()))


static func clearance(clears_on: String) -> String:
	if clears_on == "":
		return STATE_CLEARANCE
	return "%s · CLEARS %s" % [STATE_CLEARANCE, clears_on]


static func reason(code: String) -> String:
	if code == "":
		return ""
	return str(REASONS.get(code, code.to_upper()))


static func refusal(code: String) -> String:
	return str(REASONS.get(code, REFUSAL_FALLBACK))


static func verdict(state: String, reason_code: String, clears_on: String) -> String:
	if state == "clearance_pending":
		return clearance(clears_on)
	var head := state(state)
	if reason_code != "":
		return "%s · %s" % [head, reason(reason_code)]
	if state == "signed":
		return "%s · NO REFUSAL" % head
	return head


static func briefing(view: Dictionary) -> String:
	var state_name := str(view.get("state", ""))
	var deal: Dictionary = view.get("deal", {})
	var player := str(view.get("player_name", "A PLAYER"))
	var from := str(view.get("from_name", ""))
	var to := str(view.get("to_name", "A CLUB"))
	var fee := str(view.get("fee_text", ""))
	var wage := str(view.get("wage_text", ""))
	var reason_code := str(view.get("reason", deal.get("reason", "")))
	match state_name:
		"signed":
			if from == "":
				return "%s joined %s on %s." % [player, to, wage]
			return "%s moved from %s to %s for %s on %s." % [player, from, to, fee, wage]
		"agreed":
			return "The terms between %s and %s are agreed and ready to seal." % [from, to]
		"clearance_pending":
			return "%s is waiting for clearance to complete the move to %s." % [player, to]
		"failed":
			if reason_code != "":
				return "The deal failed: %s." % reason(reason_code).to_lower()
			return "The deal failed before it could seal."
		"blocked":
			return "God blocked this deal; %s stays at %s." % [
				player, from if from != "" else "his club"]
		"collapsed":
			return "The deal collapsed before it could seal."
		"withdrawn":
			return "The deal was withdrawn."
		"proposed", "negotiating":
			return "Talks are open between %s and %s for %s." % [from, to, player]
	return "%s is %s." % [player, state(state_name).to_lower()]


static var _panels := {}


static func panels(state: String, overrides: Dictionary = {}) -> Dictionary:
	var trail := state == "signed"
	return {
		"details": bool(overrides.get("details", false)),
		"trail": bool(overrides.get("trail", trail)),
		"rationale": bool(overrides.get("rationale", false)),
	}


static func session_panels(screen: Object, state: String) -> Dictionary:
	var overrides: Variant = _panels.get(screen.get_instance_id(), {})
	return panels(state, overrides if overrides is Dictionary else {})


static func toggle_panel(screen: Object, state: String, key: String) -> void:
	var current := session_panels(screen, state)
	var stored: Variant = _panels.get(screen.get_instance_id(), {})
	var overrides: Dictionary = (stored as Dictionary).duplicate() \
		if stored is Dictionary else {}
	overrides[key] = not bool(current.get(key, false))
	_panels[screen.get_instance_id()] = overrides


static func clear_panels(screen: Object) -> void:
	_panels.erase(screen.get_instance_id())


static func gate(name: String) -> String:
	return str(GATES.get(name, name.to_upper().replace("_", " ")))


static func check_result(check: Dictionary) -> String:
	var name := str(check.get("name", ""))
	var detail := str(check.get("detail", ""))
	if not bool(check.get("ok", false)):
		var human := reason(str(check.get("code", "")))
		return human if human != "" else detail.to_upper()
	if name == "permit" or name == REASON_CUP_TIED:
		return detail
	var mapped := str(PASSES.get(detail, ""))
	if mapped != "":
		return mapped
	return detail.to_upper() if detail != "" else "OK"


static func loan_back(row: Dictionary, seller_name: String) -> String:
	if row.is_empty():
		return ""
	if str(row.get("status", "")) == "active":
		return "LOANED BACK TO %s UNTIL %s" % [seller_name.to_upper(), str(row.get("until", ""))]
	return "LOAN-BACK TO %s ENDED · NOW WITH THE BUYER" % seller_name.to_upper()


static func residency(row: Dictionary) -> String:
	var years := float(row.get("threshold_days", 0)) / 365.0
	var held := minf(float(row.get("days", 0)) / 365.0, years)
	if str(row.get("granted_on", "")) != "":
		return "EU-EXEMPT · %s PASSPORT SINCE %s" % [str(row.get("nationality", "")).to_upper(),
			str(row.get("granted_on", ""))]
	return "%.1f / %.1f YRS · %s" % [held, years, str(row.get("association", ""))]


static func residency_bar(row: Dictionary, width: int = 14) -> String:
	var threshold := maxi(int(row.get("threshold_days", 0)), 1)
	var filled := clampi(int(float(row.get("days", 0)) * float(width) / float(threshold)), 0, width)
	var bar := "[%s%s%s]" % ["=".repeat(maxi(filled - 1, 0)), ">" if filled > 0 else "",
		".".repeat(width - filled)]
	if str(row.get("eta", "")) == "":
		return bar
	return "%s  NEXT MILESTONE: EU-EXEMPT (~%s)" % [bar, str(row.get("eta", ""))]


static func permit(ovr: int, floor: int) -> String:
	return "PERMIT · %d / %d" % [ovr, floor]


static func permit_preview(ovr: int, floor: int) -> String:
	return "SIGNS UNREGISTERED · PERMIT %d / %d" % [ovr, floor]
