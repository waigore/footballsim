class_name ConstraintReg
extends RefCounted


static func ids() -> Array:
	return ["C-REG-01", "C-ELIG-01"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _from_bundle(bundle)
	return _registered()


static func _from_bundle(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	var deal_id := str(deal.get("id", ""))
	if str(deal.get("state", "")) != "signed" or str(deal.get("kind", "")) == "loan":
		return out
	var to_club := str(deal.get("to_club_id", ""))
	if str(deal.get("player_club", "")) != to_club:
		out.append(ConstraintCommon.breach("C-REG-01",
			"the player is at %s, not the buyer %s" % [str(deal.get("player_club", "")),
				to_club], deal_id))
	if str(deal.get("contract_club", "")) != to_club:
		out.append(ConstraintCommon.breach("C-REG-01",
			"the active contract sits at %s, not the buyer" % str(deal.get("contract_club", "")),
			deal_id))
	if MarketRegistration.available() and str(deal.get("reg_competition", "")) != "" \
			and str(deal.get("reg_club", "")) == "":
		out.append(ConstraintCommon.breach("C-REG-01",
			"no registration in the buyer's domestic competition", deal_id))
	out.append_array(_eligibility(deal))
	return out


static func _registered() -> Array:
	var out: Array = []
	var sql := "SELECT d.id, d.to_club_id, " + ConstraintCommon.HOME_CLUB + " AS at_club, "
	sql += "COALESCE(c.club_id, '') AS contract_club, "
	sql += "(SELECT r.club_id FROM player_registration r WHERE r.player_id = d.player_id "
	sql += "AND r.club_id = d.to_club_id LIMIT 1) AS reg_club, "
	sql += "COALESCE(b.competition_id, '') AS domestic FROM deal d "
	sql += "LEFT JOIN player p ON p.id = d.player_id "
	sql += "LEFT JOIN player_contract c ON c.player_id = d.player_id AND c.status = 'active' "
	sql += "LEFT JOIN club b ON b.id = d.to_club_id "
	sql += "WHERE d.state = 'signed' AND d.kind IN ('permanent', 'loan_converted') "
	sql += "AND d.id = (SELECT d2.id FROM deal d2 WHERE d2.player_id = d.player_id "
	sql += "AND d2.state = 'signed' ORDER BY d2.signed_on DESC, d2.rowid DESC LIMIT 1) "
	sql += "ORDER BY d.id LIMIT 400;"
	var registration := MarketRegistration.available()
	for row in PLDatabase.rows(sql):
		var deal_id := str(row.get("id", ""))
		var to_club := str(row.get("to_club_id", ""))
		if str(row.get("at_club", "")) != to_club:
			out.append(ConstraintCommon.breach("C-REG-01",
				"the player is at %s, not the buyer %s" % [str(row.get("at_club", "")),
					to_club], deal_id))
		if str(row.get("contract_club", "")) != to_club:
			out.append(ConstraintCommon.breach("C-REG-01",
				"the active contract sits at %s, not the buyer" % str(row.get("contract_club", "")),
				deal_id))
		if registration and str(row.get("domestic", "")) != "" \
				and str(row.get("reg_club", "")) == "":
			out.append(ConstraintCommon.breach("C-REG-01",
				"no registration in the buyer's domestic competition", deal_id))
	return out


static func _eligibility(deal: Dictionary) -> Array:
	var out: Array = []
	if not MarketRegistration.available():
		return out
	if str(deal.get("reg_state", "")) != MarketRegistration.INELIGIBLE:
		return out
	if str(deal.get("reason", "")) != "":
		return out
	out.append(ConstraintCommon.breach("C-ELIG-01",
		"the registration reads ineligible with no recorded reason", str(deal.get("id", ""))))
	return out
