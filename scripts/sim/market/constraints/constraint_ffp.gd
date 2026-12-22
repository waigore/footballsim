class_name ConstraintFfp
extends RefCounted


const DEAL_KINDS := ["fee", "agent", "solidarity", "training", "sell_on"]


static func ids() -> Array:
	return ["C-FFP-01", "C-FFP-02", "C-FFP-03", "C-FFP-04", "C-FFP-05", "C-FFP-06",
		"C-FFP-07", "C-FFP-08", "C-FFP-09", "C-FFP-10", "C-FFP-11"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _posted(bundle.get("deal", {}), bundle.get("ledger", []))
	var out: Array = []
	out.append_array(_same_measure(ctx))
	out.append_array(_projection(ctx))
	out.append_array(_terms(ctx))
	if ["world", "month"].has(str(ctx.get("scope", ""))):
		out.append_array(_sanctions(ctx))
	return out


static func _sanctions(ctx: Dictionary) -> Array:
	var out: Array = []
	out.append_array(_embargo(ctx))
	out.append_array(_rows())
	out.append_array(_voided())
	out.append_array(_state())
	return out


static func _embargo(ctx: Dictionary) -> Array:
	var out: Array = []
	var index := MarketFFPMeasure.season_index()
	if MarketFFPMeasure.monitored(index):
		return out
	var held: Dictionary = ctx.get("headroom", {})
	var flags: Dictionary = ctx.get("embargo", {})
	for row in PLDatabase.rows("SELECT id FROM club WHERE stub = 0 ORDER BY id LIMIT 400;"):
		var club_id := str(row.get("id", ""))
		var room := MarketFFPMeasure.headroom(club_id)
		if held.has(club_id):
			room = int(held[club_id])
		var embargoed := MarketFFPMeasure.embargoed(club_id)
		if flags.has(club_id):
			embargoed = bool(flags[club_id])
		var over := room < 0
		if embargoed != over:
			out.append(ConstraintCommon.breach("C-FFP-04",
				"%s embargoes %s its headroom" % [club_id, "against" if not over else "with"]))
	return out


static func _rows() -> Array:
	var out: Array = []
	var points := MarketFFPMeasure.deduction_points()
	var index := MarketFFPMeasure.season_index()
	for row in PLDatabase.rows(
			"SELECT club_id, competition_id, season_index, points, applied, voided, reason "
			+ "FROM season_penalty ORDER BY club_id, season_index LIMIT 4000;"):
		var club_id := str(row.get("club_id", ""))
		var competition_id := str(row.get("competition_id", ""))
		var row_season := int(row.get("season_index", 0))
		var applied := int(row.get("applied", 0)) != 0
		var voided := int(row.get("voided", 0)) != 0
		var capped := str(row.get("reason", "")) == MarketSalaryCap.SALARY
		if int(row.get("points", 0)) != points:
			out.append(ConstraintCommon.breach("C-FFP-05",
				"%s's row is worth %d, not %d" % [club_id, int(row.get("points", 0)), points]))
		if not MarketEligibility.is_domestic(competition_id):
			out.append(ConstraintCommon.breach("C-FFP-09",
				"%s's row lands in %s, not a domestic league" % [club_id, competition_id]))
		if not voided and not capped and not MarketFFPMeasure.sanctioned(club_id, row_season - 1):
			out.append(ConstraintCommon.breach("C-FFP-10",
				"%s's season %d row has no settle breach behind it" % [club_id, row_season]))
		if voided or applied:
			continue
		if row_season < 1:
			out.append(ConstraintCommon.breach("C-FFP-06",
				"%s has a pending row for season %d" % [club_id, row_season]))
		if str(row.get("reason", "")) != MarketFFP.BREACH and not capped:
			out.append(ConstraintCommon.breach("C-FFP-06",
				"%s's pending row is not a breach" % club_id))
		if row_season <= index:
			out.append(ConstraintCommon.breach("C-FFP-07",
				"%s's season %d row never applied" % [club_id, row_season]))
		var league := MarketFFPSanctions.league_of(club_id)
		if league != "" and league != competition_id:
			out.append(ConstraintCommon.breach("C-FFP-09",
				"%s's row names %s but it plays in %s" % [club_id, competition_id, league]))
	out.append_array(_stacked())
	return out


static func _stacked() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id, season_index, COUNT(*) AS n FROM season_penalty "
			+ "WHERE applied = 0 AND voided = 0 GROUP BY club_id, season_index "
			+ "HAVING COUNT(*) > 1 LIMIT 200;"):
		out.append(ConstraintCommon.breach("C-FFP-05",
			"%s holds %d pending rows for season %d" % [str(row.get("club_id", "")),
				int(row.get("n", 0)), int(row.get("season_index", 0))]))
	return out


static func _voided() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id, season_index, applied, voided_on, god FROM season_penalty "
			+ "WHERE voided <> 0 ORDER BY club_id LIMIT 2000;"):
		var club_id := str(row.get("club_id", ""))
		if int(row.get("applied", 0)) != 0:
			out.append(ConstraintCommon.breach("C-FFP-08",
				"%s's voided row was also applied" % club_id))
		if str(row.get("voided_on", "")) == "":
			out.append(ConstraintCommon.breach("C-FFP-08",
				"%s's voided row carries no void date" % club_id))
		if str(row.get("god", "")) != "clear":
			out.append(ConstraintCommon.breach("C-FFP-08",
				"%s's voided row carries no god stamp" % club_id))
	return out


static func _state() -> Array:
	var out: Array = []
	var index := MarketFFPMeasure.season_index()
	for row in PLDatabase.rows(
			"SELECT c.id AS id, COALESCE(f.ffp_state, '') AS ffp_state FROM club c "
			+ "LEFT JOIN club_finance f ON f.club_id = c.id WHERE c.stub = 0 "
			+ "ORDER BY c.id LIMIT 400;"):
		var club_id := str(row.get("id", ""))
		var stored := str(row.get("ffp_state", ""))
		if stored == "":
			continue
		var parts := stored.split(":", true, 1)
		if parts.size() != 2 or not str(parts[0]).is_valid_int():
			out.append(ConstraintCommon.breach("C-FFP-11",
				"%s's stored FFP state '%s' is malformed" % [club_id, stored]))
			continue
		if int(parts[0]) != index:
			continue
		if str(parts[1]) != MarketFFPSanctions.derived_state(club_id, index):
			out.append(ConstraintCommon.breach("C-FFP-11",
				"%s stores '%s', not the live state" % [club_id, str(parts[1])]))
	return out


static func _same_measure(ctx: Dictionary) -> Array:
	var out: Array = []
	var held: Dictionary = ctx.get("headroom", {})
	for club_id in _clubs(ctx):
		var measure := MarketFFPMeasure.headroom(club_id)
		if held.has(club_id):
			measure = int(held[club_id])
		if MarketFinance.ffp_headroom(club_id) != measure:
			out.append(ConstraintCommon.breach("C-FFP-01",
				"the sheet and the gate read different headroom at %s" % club_id))
	return out


static func _projection(ctx: Dictionary) -> Array:
	var out: Array = []
	var deals := ConstraintCommon.deals(ctx, " AND kind IN ('permanent', 'loan_converted')")
	var ledger := _ledger_by_deal(deals)
	for deal in deals:
		var deal_id := str(deal.get("id", ""))
		var fee := int(deal.get("fee", 0))
		var years := maxi(int(deal.get("years", 1)), 1)
		var extra: Dictionary = MarketAttribution.extras(deal)
		var documented := MarketFinance.amortisation(fee, years) \
			+ int(deal.get("wage", 0)) * 52 + int(deal.get("agent_fee", 0)) \
			+ int(deal.get("signing_bonus", 0))
		documented += int((extra.get("training", {}) as Dictionary).get("amount", 0))
		for row in extra.get("solidarity", []):
			documented += int((row as Dictionary).get("amount", 0))
		var projected := MarketFFPCommit.projected_cost(deal)
		if projected != documented:
			out.append(ConstraintCommon.breach("C-FFP-02",
				"the projection reads %d, the deal costs %d" % [projected, documented], deal_id))
		out.append_array(_posted(deal, ledger.get(deal_id, [])))
	return out


static func _ledger_by_deal(deals: Array) -> Dictionary:
	var out := {}
	var wanted := {}
	var ids: Array = []
	for deal in deals:
		var deal_id := str((deal as Dictionary).get("id", ""))
		if deal_id == "" or wanted.has(deal_id):
			continue
		wanted[deal_id] = true
		ids.append(deal_id)
	for row in PLDatabase.select_in(
			"SELECT deal_id, kind, amount, date, club_id FROM club_ledger WHERE", "deal_id", ids):
		var deal_id := str(row.get("deal_id", ""))
		if not out.has(deal_id):
			out[deal_id] = []
		(out[deal_id] as Array).append(row)
	return out


static func _posted(deal: Dictionary, ledger: Array) -> Array:
	var out: Array = []
	for row in ledger:
		var kind := str(row.get("kind", ""))
		if not MarketFinance.CASH_KINDS.has(kind):
			continue
		if DEAL_KINDS.has(kind):
			continue
		out.append(ConstraintCommon.breach("C-FFP-02",
			"the deal posted an unprojected cash kind '%s'" % kind, str(deal.get("id", ""))))
	return out


static func _terms(ctx: Dictionary) -> Array:
	var out: Array = []
	var kinds: Array = ctx.get("kinds", MarketFinance.KINDS)
	var held: Dictionary = ctx.get("terms", {})
	for kind in kinds:
		var expected := MarketFFPMeasure.term(str(kind))
		if expected == "":
			out.append(ConstraintCommon.breach("C-FFP-03",
				"kind '%s' has no FFP term" % str(kind)))
			continue
		if held.has(kind) and str(held[kind]) != expected:
			out.append(ConstraintCommon.breach("C-FFP-03",
				"kind '%s' is assigned '%s', not '%s'" % [str(kind), str(held[kind]),
					expected]))
	var counted := 0
	for name in MarketFFP.TERMS:
		counted += MarketFFPMeasure.kinds_of(str(name)).size()
	if counted != MarketFinance.KINDS.size():
		out.append(ConstraintCommon.breach("C-FFP-03",
			"the FFP term groups do not partition the ledger kinds"))
	return out


static func _clubs(ctx: Dictionary) -> Array:
	var out: Array = ctx.get("clubs", [])
	if not out.is_empty():
		return out
	for row in PLDatabase.rows("SELECT club_id FROM club_finance ORDER BY club_id LIMIT 200;"):
		out.append(str(row.get("club_id", "")))
	return out
