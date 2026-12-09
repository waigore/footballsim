class_name MarketDealCopy
extends RefCounted


const REASON_CUP_TIED := "cup_tied"
const STATE_CLEARANCE := "CLEARANCE"


const STATES := {
	"proposed": "NAMED",
	"negotiating": "IN TALKS",
	"agreed": "AGREED",
	"clearance_pending": "CLEARANCE",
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
	"no_non_eu_place": "NO NON-EU PLACE",
	"permit": "NO PERMIT",
	"keeper_min": "THE TWO-KEEPER FLOOR",
	"no_clearance": "NO CLEARANCE",
	"god_blocked": "BLOCKED BY GOD",
	"academy_player": "HE IS IN THE ACADEMY",
	"cup_tied": "CUP-TIED WHERE HE MOVES",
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


static func permit(ovr: int, floor: int) -> String:
	return "PERMIT · %d / %d" % [ovr, floor]


static func permit_preview(ovr: int, floor: int) -> String:
	return "SIGNS UNREGISTERED · PERMIT %d / %d" % [ovr, floor]
