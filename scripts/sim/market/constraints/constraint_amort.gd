class_name ConstraintAmort
extends RefCounted


static func ids() -> Array:
	return ["C-AMORT-01", "C-AMORT-02", "C-AMORT-03"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _from_bundle(ctx, bundle)
	var out: Array = []
	out.append_array(_schedule(ctx))
	out.append_array(_measure(ctx))
	out.append_array(_disposal(ctx))
	return out


static func _from_bundle(_ctx: Dictionary, bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	var deal_id := str(deal.get("id", ""))
	var fee := int(deal.get("fee", 0))
	var years := maxi(int(deal.get("years", 1)), 1)
	var rows: Array = bundle.get("schedule", [])
	if fee > 0 and str(deal.get("state", "")) == "signed":
		out.append_array(_compare(deal_id, MarketAmortisation.slices(fee, years),
			int(deal.get("season_index", 0)), rows))
	if rows.is_empty():
		return out
	out.append_array(_bundle_disposal(deal, fee, rows, bundle.get("ledger", [])))
	return out


static func _bundle_disposal(deal: Dictionary, fee: int, rows: Array, ledger: Array) -> Array:
	var out: Array = []
	var deal_id := str(deal.get("id", ""))
	var posted := 0
	for row in ledger:
		if str(row.get("kind", "")) == MarketFinance.KIND_AMORTISATION:
			posted += int(row.get("amount", 0))
	var live := 0
	for row in rows:
		if int(row.get("posted", 0)) == 0 and int(row.get("voided", 0)) == 0:
			live += int(row.get("amount", 0))
	if posted + live != fee:
		out.append(ConstraintCommon.breach("C-AMORT-03",
			"%d posted plus %d live is not the fee %d" % [posted, live, fee], deal_id))
	if live > 0 and str(deal.get("player_club", "")) != str(deal.get("to_club_id", "")):
		out.append(ConstraintCommon.breach("C-AMORT-03",
			"%d of book value rides a player who has left" % live, deal_id))
	return out


static func _schedule(_ctx: Dictionary) -> Array:
	var out: Array = []
	var deals := {}
	var sql := "SELECT id, fee, years, season_index AS first FROM deal "
	sql += "WHERE state = 'signed' AND fee > 0 ORDER BY id LIMIT 400;"
	for row in PLDatabase.rows(sql):
		deals[str(row.get("id", ""))] = row
	if deals.is_empty():
		return out
	var rows := {}
	var schedule := "SELECT deal_id, season_index, amount FROM amort_schedule "
	schedule += "ORDER BY deal_id, season_index;"
	for row in PLDatabase.rows(schedule):
		var deal_id := str(row.get("deal_id", ""))
		if not deals.has(deal_id):
			continue
		if not rows.has(deal_id):
			rows[deal_id] = []
		(rows[deal_id] as Array).append(row)
	for deal_id in deals:
		var deal: Dictionary = deals[deal_id]
		var parts := MarketAmortisation.slices(int(deal.get("fee", 0)), int(deal.get("years", 1)))
		out.append_array(_compare(deal_id, parts, int(deal.get("first", 0)),
			rows.get(deal_id, [])))
	return out


static func _compare(deal_id: String, parts: Array, first: int, slices: Array) -> Array:
	var out: Array = []
	if slices.size() != parts.size():
		out.append(ConstraintCommon.breach("C-AMORT-01",
			"%d slices scheduled for %d years" % [slices.size(), parts.size()], deal_id))
		return out
	var total := 0
	for index in range(slices.size()):
		var row: Dictionary = slices[index]
		var season := int(row.get("season_index", 0))
		var amount := int(row.get("amount", 0))
		total += amount
		if season != first + index:
			out.append(ConstraintCommon.breach("C-AMORT-01",
				"the slices are not contiguous from season %d" % first, deal_id))
		elif amount != int(parts[index]):
			out.append(ConstraintCommon.breach("C-AMORT-01",
				"season %d holds %d, not %d" % [season, amount, int(parts[index])], deal_id))
	var fee := int(parts[parts.size() - 1]) + int(parts[0]) * (parts.size() - 1)
	if total != fee:
		out.append(ConstraintCommon.breach("C-AMORT-01",
			"the slices sum to %d, not the fee %d" % [total, fee], deal_id))
	return out


static func _measure(ctx: Dictionary) -> Array:
	var out: Array = []
	var window := int(ctx.get("window", MarketFFPMeasure.window_years()))
	var held: Dictionary = ctx.get("amort_sum", {})
	var last := MarketFFPMeasure.season_index()
	var first := maxi(last - window + 1, 0)
	var sums := _amort_sums(first, last)
	for club_id in _clubs(ctx):
		var sum := absi(int(sums.get(str(club_id), 0)))
		if held.has(club_id):
			sum = int(held[club_id])
		var measure := int(MarketFFPMeasure.measure(club_id).get("amortisation", 0))
		if sum != measure:
			out.append(ConstraintCommon.breach("C-AMORT-02",
				"the measure reads %d, the ledger holds %d at %s" % [measure, sum, club_id]))
	return out


static func _amort_sums(first: int, last: int) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT club_id, COALESCE(SUM(amount), 0) AS n FROM club_ledger WHERE kind = ? "
			+ "AND season_index >= ? AND season_index <= ? GROUP BY club_id;",
			[MarketFinance.KIND_AMORTISATION, first, last]):
		out[str(row.get("club_id", ""))] = int(row.get("n", 0))
	return out


static func _disposal(_ctx: Dictionary) -> Array:
	var out: Array = []
	var sql := "SELECT s.deal_id, d.fee, d.to_club_id, s.player_id, "
	sql += "COALESCE(SUM(CASE WHEN s.posted = 0 AND s.voided = 0 THEN s.amount ELSE 0 END), 0) AS live, "
	sql += "(SELECT COALESCE(SUM(l.amount), 0) FROM club_ledger l WHERE l.deal_id = s.deal_id "
	sql += "AND l.kind = ?) AS posted FROM amort_schedule s JOIN deal d ON d.id = s.deal_id "
	sql += "GROUP BY s.deal_id LIMIT 400;"
	var found := PLDatabase.rows(sql, [MarketFinance.KIND_AMORTISATION])
	var wanted := {}
	for row in found:
		if int(row.get("live", 0)) > 0:
			wanted[str(row.get("player_id", ""))] = true
	var clubs := _player_clubs(wanted.keys())
	for row in found:
		var deal_id := str(row.get("deal_id", ""))
		var fee := int(row.get("fee", 0))
		var live := int(row.get("live", 0))
		if int(row.get("posted", 0)) + live != fee:
			out.append(ConstraintCommon.breach("C-AMORT-03",
				"%d posted plus %d live is not the fee %d" % [int(row.get("posted", 0)), live, fee],
				deal_id))
		if live <= 0:
			continue
		if str(clubs.get(str(row.get("player_id", "")), "")) != str(row.get("to_club_id", "")):
			out.append(ConstraintCommon.breach("C-AMORT-03",
				"%d of book value rides a player who has left" % live, deal_id))
	return out


static func _player_clubs(ids_in: Array) -> Dictionary:
	var out := {}
	for row in PLDatabase.select_in("SELECT p.id, " + ConstraintCommon.HOME_CLUB
			+ " AS club_id FROM player p WHERE", "p.id", ids_in):
		out[str(row.get("id", ""))] = str(row.get("club_id", ""))
	return out


static func _clubs(ctx: Dictionary) -> Array:
	var out: Array = ctx.get("clubs", [])
	if not out.is_empty():
		return out
	if str(ctx.get("deal_id", "")) != "":
		var deal := MarketDealRecords.load(str(ctx["deal_id"]))
		for key in ["to_club_id", "from_club_id"]:
			var club_id := str(deal.get(key, ""))
			if club_id != "":
				out.append(club_id)
		return out
	for row in PLDatabase.rows("SELECT club_id FROM club_finance ORDER BY club_id LIMIT 200;"):
		out.append(str(row.get("club_id", "")))
	return out
