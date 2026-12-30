class_name MarketAmortisation
extends RefCounted


const TABLE := "amort_schedule"
const COUNTERPARTY := "amortisation"


static func slices(fee: int, years: int) -> Array:
	var out: Array = []
	var span := maxi(years, 1)
	if fee <= 0:
		return out
	var base := int(floor(float(fee) / float(span)))
	for _i in range(span - 1):
		out.append(base)
	out.append(fee - base * (span - 1))
	return out


static func schedule(deal: Dictionary, date: String) -> int:
	var deal_id := str(deal.get("id", ""))
	var club_id := str(deal.get("to_club_id", ""))
	var player_id := str(deal.get("player_id", ""))
	var first := maxi(int(deal.get("season_index", 0)), 0)
	var parts := slices(int(deal.get("fee", 0)), int(deal.get("years", 1)))
	if deal_id == "" or club_id == "" or parts.is_empty():
		return 0
	var written := 0
	var rows: Array = []
	for offset in range(parts.size()):
		rows.append([deal_id, club_id, player_id, first + offset, int(parts[offset]), 0, 0])
	if not rows.is_empty() and PLDatabase.insert_many(TABLE,
			["deal_id", "club_id", "player_id", "season_index", "amount", "posted", "voided"],
			rows, "REPLACE"):
		written = rows.size()
	post_due(club_id, first, date, deal_id)
	return written


static func post_due(club_id: String, season_index: int, date: String,
		deal_id: String = "") -> int:
	if club_id == "":
		return 0
	var where := "club_id = ? AND season_index = ? AND posted = 0 AND voided = 0"
	var bindings: Array = [club_id, season_index]
	if deal_id != "":
		where += " AND deal_id = ?"
		bindings.append(deal_id)
	var rows := PLDatabase.rows(
		"SELECT deal_id, player_id, amount FROM amort_schedule WHERE " + where + " ORDER BY deal_id;",
		bindings)
	if rows.is_empty():
		return 0
	var posted := 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in rows:
		var slice_deal := str(row["deal_id"])
		var amount := int(row["amount"])
		if amount <= 0:
			_mark_deal_season(slice_deal, season_index)
			continue
		if not MarketFinance.post_in_season(club_id, date, season_index,
				MarketFinance.KIND_AMORTISATION, amount, COUNTERPARTY,
				str(row["player_id"]), slice_deal):
			continue
		_mark_deal_season(slice_deal, season_index)
		posted += 1
	PLDatabase.transaction("COMMIT;")
	return posted


static func post_due_for_save(save: LeagueSave, season_index: int, date: String,
		competitions: Array = []) -> int:
	if save == null or not save.ensure_open() or date == "":
		return 0
	var total := 0
	var sql := ("SELECT DISTINCT a.club_id FROM amort_schedule a JOIN club c ON c.id = a.club_id "
		+ "WHERE a.season_index = ? AND a.posted = 0 AND a.voided = 0")
	var binds: Array = [season_index]
	if not competitions.is_empty():
		sql += " AND c.competition_id IN (" + ",".join(MarketPurse.marks(competitions.size())) + ")"
		binds.append_array(competitions)
	for row in PLDatabase.rows(sql + " ORDER BY a.club_id;", binds):
		total += post_due(str(row["club_id"]), season_index, date)
	return total


static func dispose(deal_id: String, date: String, season_index: int = -1) -> int:
	if deal_id == "":
		return 0
	var rows := PLDatabase.rows(
		"SELECT club_id, player_id, amount FROM amort_schedule "
		+ "WHERE deal_id = ? AND posted = 0 AND voided = 0;", [deal_id])
	if rows.is_empty():
		return 0
	var remaining := 0
	var club_id := str((rows[0] as Dictionary).get("club_id", ""))
	var player_id := str((rows[0] as Dictionary).get("player_id", ""))
	for row in rows:
		remaining += int(row["amount"])
	var season := season_index
	if season < 0:
		season = LeagueSave.current.season_index() if LeagueSave.current != null else 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute(
		"UPDATE amort_schedule SET voided = 1 WHERE deal_id = ? AND posted = 0 AND voided = 0;",
		[deal_id])
	if remaining > 0:
		MarketFinance.post_in_season(club_id, date, season,
			MarketFinance.KIND_AMORTISATION, remaining, COUNTERPARTY, player_id, deal_id)
	PLDatabase.transaction("COMMIT;")
	return remaining


static func dispose_player(club_id: String, player_id: String, date: String,
		season_index: int = -1) -> int:
	if club_id == "" or player_id == "":
		return 0
	var contract := PLDatabase.row(
		"SELECT deal_id FROM player_contract WHERE player_id = ? AND club_id = ? "
		+ "AND status = 'active' ORDER BY start_date DESC LIMIT 1;", [player_id, club_id])
	if contract.is_empty():
		return 0
	return dispose(str(contract.get("deal_id", "")), date, season_index)


static func dispose_orphaned(date: String, season_index: int = -1) -> int:
	var written := 0
	for row in PLDatabase.rows(
			"SELECT DISTINCT deal_id FROM amort_schedule WHERE posted = 0 AND voided = 0 "
			+ "AND player_id <> '' AND player_id NOT IN (SELECT id FROM player) "
			+ "ORDER BY deal_id;"):
		written += dispose(str(row["deal_id"]), date, season_index)
	return written


static func rows_of(deal_id: String) -> Array:
	if deal_id == "":
		return []
	return PLDatabase.rows(
		"SELECT * FROM amort_schedule WHERE deal_id = ? ORDER BY season_index;", [deal_id])


static func posted_sum(deal_id: String) -> int:
	if deal_id == "":
		return 0
	return int(PLDatabase.row(
		"SELECT COALESCE(SUM(amount), 0) AS total FROM club_ledger "
		+ "WHERE kind = ? AND deal_id = ?;",
		[MarketFinance.KIND_AMORTISATION, deal_id]).get("total", 0))


static func _mark_deal_season(deal_id: String, season_index: int) -> void:
	PLDatabase.execute(
		"UPDATE amort_schedule SET posted = 1 WHERE deal_id = ? AND season_index = ?;",
		[deal_id, season_index])
