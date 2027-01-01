class_name ConstraintPrize
extends RefCounted


static func ids() -> Array:
	return ["C-PRIZE-01", "C-PRIZE-02"]


static func check(ctx: Dictionary) -> Array:
	if str(ctx.get("scope", "")) not in ["world", "month"] or not MarketFinance.available():
		return []
	var out: Array = []
	out.append_array(_named())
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
	var season_index := _season_index()
	var pending_counts := _count_map(
		"SELECT competition_id, COUNT(*) AS n FROM league_fixture "
		+ "WHERE status <> 'played' GROUP BY competition_id;")
	var fixture_counts := _count_map(
		"SELECT competition_id, COUNT(*) AS n FROM league_fixture GROUP BY competition_id;")
	var table_counts := _count_map(
		"SELECT competition_id, COUNT(*) AS n FROM league_table GROUP BY competition_id;")
	var placed := _prize_places(season_index)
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
		var rows := placed.get(cid, []) as Array
		if rows.is_empty() and not _settled(cid, season_index):
			continue
		var clubs := int(table_counts.get(cid, 0))
		if clubs <= 0:
			continue
		var places := {}
		var dates := {}
		for row in rows:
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


static func _settled(cid: String, season_index: int) -> bool:
	var archived := PLDatabase.row(
		"SELECT 1 AS n FROM season_archive WHERE competition_id = ? AND season_index = ? "
		+ "LIMIT 1;", [cid, season_index])
	if not archived.is_empty():
		return true
	if LeagueSave.current == null:
		return false
	return str(LeagueSave.current.meta.get("linked_end", "")) != ""


static func _count_map(sql: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(sql):
		out[str(row.get("competition_id", ""))] = int(row.get("n", 0))
	return out


static func _prize_places(season_index: int) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT counterparty, date FROM club_ledger WHERE kind = ? AND season_index = ?;",
			[MarketFinance.KIND_PRIZE, season_index]):
		var parts := str(row.get("counterparty", "")).split(":", true, 1)
		if parts.size() != 2 or parts[0] == "":
			continue
		if not out.has(str(parts[0])):
			out[str(parts[0])] = []
		(out[str(parts[0])] as Array).append(row)
	return out


static func _cup_rounds() -> Array:
	var out: Array = []
	var season_index := _season_index()
	var champions := _champion_counts(season_index)
	for round in PLDatabase.rows(
			"SELECT competition_id, round_id, position FROM cup_round WHERE status = 'complete' "
			+ "ORDER BY competition_id, position LIMIT 400;"):
		var cid := str(round.get("competition_id", ""))
		var rid := str(round.get("round_id", ""))
		var participants := _participants(cid, rid)
		if participants.is_empty():
			continue
		var paid := _paid_clubs(cid, rid, season_index)
		var dates := {}
		for club_id in participants:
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
		if _is_final(cid, int(round.get("position", 0))):
			var champion := int(champions.get(cid + ":champion", 0))
			if champion != 1:
				out.append(ConstraintCommon.breach("C-PRIZE-01",
					"%s's final paid %d champion shares" % [cid, champion]))
	return out


static func _champion_counts(season_index: int) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT counterparty, COUNT(*) AS n FROM club_ledger WHERE kind = ? "
			+ "AND season_index = ? GROUP BY counterparty;",
			[MarketFinance.KIND_PRIZE, season_index]):
		out[str(row.get("counterparty", ""))] = int(row.get("n", 0))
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


static func _season_index() -> int:
	return LeagueSave.current.season_index() if LeagueSave.current != null else 0
