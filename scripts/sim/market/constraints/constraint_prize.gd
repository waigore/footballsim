class_name ConstraintPrize
extends RefCounted


static func ids() -> Array:
	return ["C-PRIZE-01", "C-PRIZE-02"]


static func check(ctx: Dictionary) -> Array:
	if str(ctx.get("scope", "")) not in ["world", "month"] or not MarketFinance.available():
		return []
	var out: Array = []
	out.append_array(_named())
	if str(ctx.get("scope", "")) == "world":
		out.append_array(_place_shape())
		out.append_array(_cup_rounds())
	out.append_array(_doubled())
	out.append_array(_no_twin())
	return out


static func _named() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id, counterparty, amount, date FROM club_ledger WHERE kind = ? "
			+ "ORDER BY id LIMIT 4000;", [MarketFinance.KIND_PRIZE]):
		var counterparty := str(row.get("counterparty", ""))
		var parts := counterparty.split(":", true, 1)
		if parts.size() != 2 or parts[0] == "" or parts[1] == "":
			out.append(ConstraintCommon.breach("C-PRIZE-01",
				"a prize line names no competition or event ('%s')" % counterparty,
				str(row.get("club_id", ""))))
			continue
		if int(row.get("amount", 0)) <= 0:
			out.append(ConstraintCommon.breach("C-PRIZE-01",
				"a prize line (%s) is worth %d" % [counterparty, int(row.get("amount", 0))],
				str(row.get("club_id", ""))))
		if str(row.get("date", "")) == "":
			out.append(ConstraintCommon.breach("C-PRIZE-01",
				"a prize line (%s) carries no settle date" % counterparty,
				str(row.get("club_id", ""))))
	return out


static func _place_shape() -> Array:
	var out: Array = []
	var pending_counts := _count_map(
		"SELECT competition_id, COUNT(*) AS n FROM league_fixture "
		+ "WHERE status <> 'played' GROUP BY competition_id;")
	var fixture_counts := _count_map(
		"SELECT competition_id, COUNT(*) AS n FROM league_fixture GROUP BY competition_id;")
	var table_counts := _count_map(
		"SELECT competition_id, COUNT(*) AS n FROM league_table GROUP BY competition_id;")
	var placed := _prize_places()
	for comp in PLRepository.shared().leagues():
		var cid := str((comp as Dictionary).get("id", ""))
		if cid == "":
			continue
		if LeagueSave.current != null and LeagueSave.current.is_fast(cid):
			continue
		var pending := int(pending_counts.get(cid, 0))
		var fixtures := int(fixture_counts.get(cid, 0))
		if fixtures <= 0 or pending > 0:
			continue
		var clubs := int(table_counts.get(cid, 0))
		if clubs <= 0:
			continue
		var places := {}
		var dates := {}
		var season_index := _cycle_index(cid)
		for row in (placed.get("%d|%s" % [season_index, cid], []) as Array):
			var parts := str(row.get("counterparty", "")).split(":", true, 1)
			if parts.size() != 2 or not parts[1].is_valid_int():
				continue
			places[int(parts[1])] = true
			dates[str(row.get("date", ""))] = true
		if places.size() != clubs:
			out.append(ConstraintCommon.breach("C-PRIZE-01",
				"%s paid %d of its %d places" % [cid, places.size(), clubs]))
			continue
		for place in range(1, clubs + 1):
			if not places.has(place):
				out.append(ConstraintCommon.breach("C-PRIZE-01",
					"%s never paid place %d" % [cid, place]))
				break
		if dates.size() > 1:
			out.append(ConstraintCommon.breach("C-PRIZE-01",
				"%s settled its places on %d days" % [cid, dates.size()]))
	return out


static func _count_map(sql: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(sql):
		out[str(row.get("competition_id", ""))] = int(row.get("n", 0))
	return out


static func _prize_places() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT club_id, counterparty, date, season_index FROM club_ledger "
			+ "WHERE kind = ? ORDER BY season_index, counterparty;", [MarketFinance.KIND_PRIZE]):
		var parts := str(row.get("counterparty", "")).split(":", true, 1)
		if parts.size() != 2 or parts[0] == "":
			continue
		var key := "%d|%s" % [int(row.get("season_index", 0)), str(parts[0])]
		if not out.has(key):
			out[key] = []
		(out[key] as Array).append(row)
	return out


static func _cup_rounds() -> Array:
	var out: Array = []
	var champions := _champion_counts()
	for round in PLDatabase.rows(
			"SELECT competition_id, round_id, position, season_index FROM cup_round "
			+ "WHERE status = 'complete' ORDER BY competition_id, position LIMIT 400;"):
		var cid := str(round.get("competition_id", ""))
		var rid := str(round.get("round_id", ""))
		var season_index := int(round.get("season_index", 0))
		var participants := _participants(cid, rid)
		if participants.is_empty():
			continue
		var paid := _paid_clubs(cid, rid, season_index)
		var dates := {}
		for club_id in participants:
			if not MarketPrize.financially_active(str(club_id)):
				continue
			if not paid.has(str(club_id)):
				out.append(ConstraintCommon.breach("C-PRIZE-01",
					"%s:%s left %s unpaid" % [cid, rid, str(club_id)]))
				break
		for row in PLDatabase.rows(
				"SELECT date FROM club_ledger WHERE kind = ? AND season_index = ? "
				+ "AND counterparty = ?;",
				[MarketFinance.KIND_PRIZE, season_index, cid + ":" + rid]):
			dates[str(row.get("date", ""))] = true
		if dates.size() > 1:
			out.append(ConstraintCommon.breach("C-PRIZE-01",
				"%s:%s settled on %d days" % [cid, rid, dates.size()]))
		if _is_final(cid, int(round.get("position", 0))) \
				and MarketPrize.financially_active(_final_winner(cid, rid)):
			var champion := int(champions.get("%d|%s" % [season_index, cid + ":champion"], 0))
			if champion != 1:
				out.append(ConstraintCommon.breach("C-PRIZE-01",
					"%s's final paid %d champion shares" % [cid, champion]))
	return out


static func _champion_counts() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT counterparty, season_index, COUNT(*) AS n FROM club_ledger WHERE kind = ? "
			+ "GROUP BY season_index, counterparty;", [MarketFinance.KIND_PRIZE]):
		out["%d|%s" % [int(row.get("season_index", 0)), str(row.get("counterparty", ""))]] = \
			int(row.get("n", 0))
	return out


static func _doubled() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id, counterparty, COUNT(*) AS n FROM club_ledger "
			+ "WHERE kind = ? GROUP BY club_id, counterparty, season_index "
			+ "HAVING COUNT(*) > 1 LIMIT 200;", [MarketFinance.KIND_PRIZE]):
		out.append(ConstraintCommon.breach("C-PRIZE-02",
			"a crown paid twice for %s" % str(row.get("counterparty", "")),
			str(row.get("club_id", ""))))
	return out


static func _no_twin() -> Array:
	var out: Array = []
	var twins := _tv_twins()
	for row in PLDatabase.rows(
			"SELECT DISTINCT season_index, substr(counterparty, 1, instr(counterparty, ':') - 1) "
			+ "AS cid FROM club_ledger WHERE kind = ? AND instr(counterparty, ':') > 1 "
			+ "ORDER BY season_index, cid LIMIT 200;", [MarketFinance.KIND_PRIZE]):
		var cid := str(row.get("cid", ""))
		var key := "%d|tv:%s" % [int(row.get("season_index", 0)), cid]
		var count := int(twins.get(key, 0))
		if count > 0:
			out.append(ConstraintCommon.breach("C-PRIZE-02",
				"%s still posts %d competition TV twin lines" % [cid, count]))
	return out


static func _tv_twins() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT season_index, counterparty, COUNT(*) AS n FROM club_ledger "
			+ "WHERE kind = ? AND counterparty LIKE 'tv:%' "
			+ "GROUP BY season_index, counterparty;", [MarketFinance.KIND_COMMERCIAL]):
		out["%d|%s" % [int(row.get("season_index", 0)), str(row.get("counterparty", ""))]] = \
			int(row.get("n", 0))
	return out


static func _participants(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM cup_tie WHERE competition_id = ? "
			+ "AND round_id = ? ORDER BY tie_index;", [competition_id, round_id]):
		for key in ["home_club_id", "away_club_id"]:
			var club_id := str((row as Dictionary).get(key, ""))
			if club_id != "" and not out.has(club_id):
				out.append(club_id)
	return out


static func _paid_clubs(competition_id: String, round_id: String, season_index: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM club_ledger WHERE kind = ? AND season_index = ? "
			+ "AND counterparty = ? ORDER BY club_id;",
			[MarketFinance.KIND_PRIZE, season_index, competition_id + ":" + round_id]):
		out.append(str(row.get("club_id", "")))
	return out


static func _is_final(competition_id: String, position: int) -> bool:
	var last := int(PLDatabase.row(
		"SELECT MAX(position) AS n FROM cup_round WHERE competition_id = ?;",
		[competition_id]).get("n", 0))
	return position > 0 and position == last


static func _cycle_index(competition_id: String) -> int:
	var save: LeagueSave = LeagueSave.current
	if save == null:
		return 0
	return LeagueCycles.index_of(save, LeagueCycles.of(competition_id))


static func _final_winner(competition_id: String, round_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "AND winner_club_id <> '' ORDER BY tie_index DESC LIMIT 1;",
		[competition_id, round_id])
	return str(row.get("winner_club_id", ""))
