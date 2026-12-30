class_name NewsScoring
extends RefCounted


const DEFAULT_BASE := 20
const REP_MAX := 20
const RATING_MAX := 10
const DERBY_BONUS := 10
const FOLLOW_BONUS := 14
const FEE_BANDS := [
	[50_000_000, 16], [15_000_000, 12], [5_000_000, 8], [1_000_000, 4],
]
const KIND_BASE := {
	"signed": 40, "war_resolved": 40, "forced": 38, "ffp_book": 36, "ffp_embargo": 36,
	"blocked": 32, "failed": 32, "war_blocked": 32, "war_collapsed": 30, "unregistered": 30,
	"interest_open": 26, "bid_raised": 28, "bid_withdrawn": 24, "loan": 26,
	"loan_converted": 28, "loan_option": 20, "loan_recall": 20, "loan_expiry": 16,
	"shed": 18, "relisted": 16, "released": 18, "ffp_lift": 26, "ffp_clear": 26,
	"rumour": 20, "link_affiliation_formed": 22, "link_affiliation_ended": 18,
	"link_pact_formed": 22, "link_pact_ended": 18, "promoted": 22,
	"cup_final": 42, "title_swing": 40, "upset": 38, "relegation_swing": 36,
	"continental_round": 32, "match_result": 24, "cup_draw": 24,
	"sack": 40, "poach": 36, "resign": 34, "appoint": 34, "trophy": 36, "mutual": 32,
	"retire": 30, "expire": 28, "promote": 26, "review": 24, "block": 18, "unblock": 18,
	"record": 38, "milestone": 34, "streak": 30, "injury": 30, "suspension": 24,
	"youth_promotion": 26,
}


static func score(kind: String, max_reputation: int, player_ovr: int, fee: int,
		derby: bool, followed: bool) -> int:
	var total := int(KIND_BASE.get(kind, DEFAULT_BASE))
	total += int(round(clampf(float(max_reputation), 0.0, 99.0) * float(REP_MAX) / 99.0))
	total += int(round(clampf(float(player_ovr), 0.0, 99.0) * float(RATING_MAX) / 99.0))
	for band in FEE_BANDS:
		if fee >= int(band[0]):
			total += int(band[1])
			break
	if derby:
		total += DERBY_BONUS
	if followed:
		total += FOLLOW_BONUS
	return clampi(total, 0, 100)
