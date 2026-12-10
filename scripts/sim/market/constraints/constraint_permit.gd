class_name ConstraintPermit
extends RefCounted


static func ids() -> Array:
	return ["C-PERMIT-01", "C-PERMIT-02", "C-PERMIT-03", "C-PERMIT-04"]


static func check(ctx: Dictionary) -> Array:
	var out: Array = []
	var rows: Array = _rows(ctx)
	out.append_array(_verdicts(rows))
	out.append_array(_slot_kept(rows))
	out.append_array(_no_refusal(ctx))
	if str(ctx.get("scope", "")) == "permit":
		out.append_array(_seed_table())
	return out


static func _deal_player(ctx: Dictionary) -> String:
	var bundle: Dictionary = ctx.get("bundle", {})
	if bundle.is_empty():
		return ""
	return str(((bundle.get("deal", {}) as Dictionary)).get("player_id", ""))


static func _rows(ctx: Dictionary) -> Array:
	var player_id := _deal_player(ctx)
	if player_id != "":
		return PLDatabase.rows(
			"SELECT r.player_id, r.club_id, r.competition_id, r.state, r.permit_state, p.ovr, "
			+ "p.nationality FROM player_registration r JOIN player p ON p.id = r.player_id "
			+ "WHERE r.player_id = ? AND r.state IN ('registered', 'ineligible') "
			+ "AND r.deal_id <> '';", [player_id])
	return PLDatabase.rows(
		"SELECT r.player_id, r.club_id, r.competition_id, r.state, r.permit_state, p.ovr, "
		+ "p.nationality FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "WHERE r.permit_state = 'ineligible' OR (r.state IN ('registered', 'ineligible') "
		+ "AND r.deal_id <> '') ORDER BY r.player_id LIMIT 4000;")


static func _verdicts(rows: Array) -> Array:
	var out: Array = []
	var clubs := _domestic_clubs(rows)
	for row in rows:
		if not MarketEligibility.is_domestic(str(row.get("competition_id", ""))):
			continue
		var association := MarketEligibility.association_of_club(
			clubs.get(str(row.get("club_id", "")), {}))
		var nationality := str(row.get("nationality", ""))
		var floor := MarketEligibility.permit_threshold(association)
		var under := MarketEligibility.is_non_eu(nationality, association) and floor > 0 \
			and int(row.get("ovr", 0)) < floor
		var reads := str(row.get("permit_state", "")) == MarketRegistration.INELIGIBLE
		if under != reads:
			out.append(ConstraintCommon.breach("C-PERMIT-01",
				"%s reads permit %s but the bar says %s" % [str(row.get("player_id", "")),
					str(row.get("permit_state", "")), "ineligible" if under else "ok"],
				str(row.get("player_id", ""))))
		if MarketEligibility.association_of_nationality(nationality) == association and reads:
			out.append(ConstraintCommon.breach("C-PERMIT-01",
				"%s fails the permit at his own association" % str(row.get("player_id", ""))))
	return out


static func _domestic_clubs(rows: Array) -> Dictionary:
	var out := {}
	var ids: Array = []
	for row in rows:
		if not MarketEligibility.is_domestic(str(row.get("competition_id", ""))):
			continue
		var club_id := str(row.get("club_id", ""))
		if not ids.has(club_id):
			ids.append(club_id)
	for found in PLDatabase.select_in("SELECT id, competition_id, country FROM club WHERE", "id",
			ids):
		out[str(found.get("id", ""))] = found
	return out


static func _seed_table() -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id, nationality FROM player;"):
		var nationality := str(row.get("nationality", ""))
		if nationality.strip_edges() == "":
			out.append(ConstraintCommon.breach("C-PERMIT-02",
				"%s carries a blank nationality in the seed" % str(row.get("id", ""))))
		elif not MarketNationalities.known(nationality):
			out.append(ConstraintCommon.breach("C-PERMIT-02",
				"%s carries %s, which the table does not hold" % [str(row.get("id", "")),
					nationality]))
	return out


static func _slot_kept(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		if str(row.get("permit_state", "")) != MarketRegistration.INELIGIBLE:
			continue
		var state := str(row.get("state", ""))
		if state != MarketRegistration.INELIGIBLE:
			out.append(ConstraintCommon.breach("C-PERMIT-03",
				"%s was shed to %s by an ineligible permit" % [str(row.get("player_id", "")),
					state]))
			continue
		var counts := MarketRegistration.tally(str(row.get("club_id", "")),
			str(row.get("competition_id", "")))
		if int(counts.get("slots", 0)) + int(counts.get("u21", 0)) <= 0:
			out.append(ConstraintCommon.breach("C-PERMIT-03",
				"%s holds no place in his club's tally" % str(row.get("player_id", ""))))
	return out


static func _no_refusal(ctx: Dictionary) -> Array:
	var out: Array = []
	var bundle: Dictionary = ctx.get("bundle", {})
	if bundle.is_empty():
		return out
	var deal: Dictionary = bundle.get("deal", {})
	if str(deal.get("state", "")) != MarketDealRecords.FAILED:
		return out
	if str(deal.get("reason", "")) == MarketRegistration.PERMIT:
		out.append(ConstraintCommon.breach("C-PERMIT-04",
			"a deal was refused for permit", str(deal.get("id", ""))))
	return out
