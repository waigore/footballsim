class_name MarketRepair
extends RefCounted


const KEEPER_MIN := 2
const PLAYABLE := 11


static func repair(club_id: String, competition_id: String, date: String = "") -> Dictionary:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return {"ok": false, "code": "no_club"}
	var out := {"ok": true, "club_id": club_id, "competition_id": competition_id,
		"shed": 0, "relisted": 0, "released": 0, "blocking": "", "used": 0}
	var shed_now := {}
	var guard := 0
	while over(club_id, competition_id) and guard < 64:
		guard += 1
		var pick := next_candidate(club_id, competition_id)
		if pick == "":
			out["blocking"] = stacking_block(club_id, competition_id)
			break
		if bool(shed(club_id, pick, competition_id, date).get("ok", false)):
			out["shed"] = int(out["shed"]) + 1
			shed_now[pick] = true
			continue
		break
	out["relisted"] = relist(club_id, competition_id, date, shed_now)
	out["used"] = MarketLists.slots_used(club_id, competition_id)
	if over(club_id, competition_id):
		out["ok"] = false
		out["code"] = "provisional"
		out["blocking"] = stacking_block(club_id, competition_id)
	return out


static func over(club_id: String, competition_id: String) -> bool:
	return MarketLists.slots_used(club_id, competition_id) > MarketEligibility.slots()


static func counts(club_id: String, competition_id: String) -> Dictionary:
	return MarketRegistration.tally(club_id, competition_id)


static func listed_rows(club_id: String, competition_id: String) -> Array:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return []
	return PLDatabase.rows(
		"SELECT r.player_id, r.club_id, r.u21_exempt, r.homegrown_club_id AS reg_homegrown, "
		+ "p.ovr, p.age, p.pos, p.nationality, p.homegrown_club_id, "
		+ "COALESCE(c.wage, 0) AS wage FROM player_registration r "
		+ "JOIN player p ON p.id = r.player_id "
		+ "LEFT JOIN player_contract c ON c.player_id = p.id AND c.status = 'active' "
		+ "WHERE r.club_id = ? AND r.competition_id = ? "
		+ "AND r.state <> 'closed' AND r.state <> 'unlisted';",
		[club_id, competition_id])


static func candidates(club_id: String, competition_id: String) -> Array:
	var out: Array = []
	for row in listed_rows(club_id, competition_id):
		var exempt := int(row.get("u21_exempt", 0)) == 1 \
			or MarketLists.under_21(str(row.get("player_id", "")))
		if exempt:
			continue
		if not shed_safe(club_id, competition_id, row):
			continue
		out.append(row)
	out.sort_custom(func(a, b):
		if int(a.get("ovr", 0)) != int(b.get("ovr", 0)):
			return int(a.get("ovr", 0)) < int(b.get("ovr", 0))
		if int(a.get("age", 0)) != int(b.get("age", 0)):
			return int(a.get("age", 0)) > int(b.get("age", 0))
		return int(a.get("wage", 0)) > int(b.get("wage", 0)))
	return out


static func next_candidate(club_id: String, competition_id: String) -> String:
	var rows := candidates(club_id, competition_id)
	if rows.is_empty():
		return ""
	return str((rows[0] as Dictionary).get("player_id", ""))


static func shed_safe(club_id: String, competition_id: String, row: Dictionary) -> bool:
	var before := counts(club_id, competition_id)
	var after := _after(before, row)
	return _floors_hold(club_id, competition_id, before, after)


static func shed(club_id: String, player_id: String, competition_id: String,
		date: String = "") -> Dictionary:
	if player_id == "":
		return {"ok": false, "code": "no_player"}
	var found := MarketRegistration.row(player_id, competition_id)
	if found.is_empty() or str(found.get("state", "")) == MarketRegistration.UNLISTED:
		return {"ok": false, "code": "not_listed"}
	var row := _row_of(club_id, competition_id, player_id)
	if row.is_empty():
		return {"ok": false, "code": "not_listed"}
	if not shed_safe(club_id, competition_id, row):
		return {"ok": false, "code": _first_floor_broken(club_id, competition_id, row)}
	var out := MarketLists.repair(club_id, player_id, competition_id)
	if not bool(out.get("ok", false)):
		return out
	mark_available(club_id, player_id, competition_id, date)
	MarketNews.listing(MarketNews.SHED, club_id, player_id, competition_id, date, "")
	return out


static func relist(club_id: String, competition_id: String, date: String = "",
		deny: Dictionary = {}) -> int:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return 0
	var rows := PLDatabase.rows(
		"SELECT r.player_id, r.u21_exempt, p.age, p.pos, p.nationality, p.homegrown_club_id "
		+ "FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state = 'unlisted' "
		+ "ORDER BY p.ovr DESC, p.id;", [club_id, competition_id])
	var listed := 0
	for row in rows:
		var player_id := str(row.get("player_id", ""))
		if deny.has(player_id):
			continue
		if over(club_id, competition_id):
			break
		var incoming := {
			"club_id": club_id,
			"nationality": str(row.get("nationality", "")),
			"age": int(row.get("age", 0)),
			"homegrown_club_id": str(row.get("homegrown_club_id", "")),
			"exempt": int(row.get("u21_exempt", 0)) == 1
				or MarketLists.under_21(str(row.get("player_id", ""))),
		}
		var counts_now := counts(club_id, competition_id)
		if not MarketEligibility.admits(competition_id, str(counts_now.get("association_code", "")),
				counts_now, incoming).is_empty():
			continue
		PLDatabase.execute(
			"UPDATE player_registration SET state = ?, reason = '' "
			+ "WHERE club_id = ? AND player_id = ? AND competition_id = ?;",
			[MarketRegistration.REGISTERED, club_id, str(row.get("player_id", "")), competition_id])
		unmark_available(str(row.get("player_id", "")))
		MarketNews.listing(MarketNews.RELISTED, club_id, str(row.get("player_id", "")), competition_id, date, "")
		listed += 1
	return listed


static func release(club_id: String, player_id: String, competition_id: String,
		date: String = "") -> Dictionary:
	if club_id == "" or player_id == "" or not MarketContracts.available():
		return {"ok": false, "code": "no_player"}
	var contract := MarketDealRecords.active_contract(player_id)
	if contract.is_empty() or str(contract.get("club_id", "")) != club_id:
		return {"ok": false, "code": "not_at_club"}
	if not release_legal(club_id, player_id, competition_id):
		return {"ok": false, "code": "not_safe", "payoff": 0}
	var payoff := payoff_of(contract, date)
	if payoff > MarketFinance.cash(club_id):
		return {"ok": false, "code": "no_cash", "payoff": payoff}
	var index := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if payoff > 0:
		MarketFinance.post_in_season(club_id, date, index, MarketFinance.KIND_RELEASE, -payoff,
			"release", player_id, "")
	PLDatabase.execute(
		"UPDATE player_contract SET status = 'released' WHERE player_id = ? AND start_date = ?;",
		[player_id, str(contract.get("start_date", ""))])
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
	PLDatabase.execute(
		"UPDATE player_registration SET state = 'closed', reason = 'released' "
		+ "WHERE player_id = ?;", [player_id])
	var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_history (player_id, season_index, club_id, competition_id, "
		+ "kind, from_date, to_date) VALUES (?, ?, ?, ?, 'released', ?, ?);",
		[player_id, index, club_id, str(club.get("competition_id", "")),
			str(contract.get("start_date", "")), date])
	unmark_available(player_id)
	PLDatabase.transaction("COMMIT;")
	MarketFinance.invalidate()
	MarketNews.listing(MarketNews.RELEASED, club_id, player_id, competition_id, date,
		MarketWages.money(payoff))
	return {"ok": true, "code": "ok", "payoff": payoff, "club_id": club_id,
		"competition_id": competition_id}


static func release_legal(club_id: String, player_id: String, competition_id: String) -> bool:
	var row := _row_of(club_id, competition_id, player_id)
	if competition_id != "" and not row.is_empty() and not shed_safe(club_id, competition_id, row):
		return false
	var left := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND id <> ?;",
		[club_id, player_id]).get("n", 0))
	if left < PLAYABLE:
		return false
	return true


static func payoff_of(contract: Dictionary, date: String) -> int:
	var wage := int(contract.get("wage", 0))
	if wage <= 0:
		return 0
	var end := str(contract.get("end_date", ""))
	if end == "" or date == "":
		return wage * 52
	var days := FixtureCalendar.days_from(end) - FixtureCalendar.days_from(date)
	return maxi(days, 0) / 7 * wage


static func mark_available(club_id: String, player_id: String, competition_id: String,
		date: String) -> bool:
	if player_id == "" or not _shed_table():
		return false
	var index := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO market_shed (player_id, club_id, competition_id, season_index, "
		+ "date) VALUES (?, ?, ?, ?, ?);",
		[player_id, club_id, competition_id, index, date])


static func unmark_available(player_id: String) -> void:
	if player_id == "" or not _shed_table():
		return
	PLDatabase.execute("DELETE FROM market_shed WHERE player_id = ?;", [player_id])


static func shed_marked(club_id: String) -> Dictionary:
	var out := {}
	if not _shed_table():
		return out
	for row in PLDatabase.rows("SELECT player_id, competition_id FROM market_shed WHERE club_id = ?;",
			[club_id]):
		out[str(row.get("player_id", ""))] = str(row.get("competition_id", ""))
	return out


static func stacking_block(club_id: String, competition_id: String) -> String:
	if not over(club_id, competition_id):
		return _floor_short(club_id, competition_id)
	return _first_floor_broken(club_id, competition_id, {}) if candidates(club_id,
		competition_id).is_empty() else _floor_short(club_id, competition_id)


static func blocking_of(club_id: String, competition_id: String) -> String:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return ""
	if not over(club_id, competition_id):
		return _floor_short(club_id, competition_id)
	var counts_now := counts(club_id, competition_id)
	if MarketEligibility.breaches(competition_id,
			str(counts_now.get("association_code", "")), counts_now).is_empty():
		return ""
	if next_candidate(club_id, competition_id) == "":
		return _first_floor_broken(club_id, competition_id, {})
	return ""


static func first_floor_broken(club_id: String, competition_id: String,
		row: Dictionary = {}) -> String:
	return _first_floor_broken(club_id, competition_id, row)


static func row_of(club_id: String, competition_id: String, player_id: String) -> Dictionary:
	return _row_of(club_id, competition_id, player_id)


static func _floor_short(club_id: String, competition_id: String) -> String:
	var counts_now := counts(club_id, competition_id)
	var reasons := MarketEligibility.breaches(competition_id,
		str(counts_now.get("association_code", "")), counts_now)
	for code in reasons:
		if str(code) != "list_full":
			return str(code)
	if int(counts_now.get("slots", 0)) >= KEEPER_MIN \
			and int(counts_now.get("keepers", 0)) < KEEPER_MIN:
		return "keeper_min"
	return ""


static func _first_floor_broken(club_id: String, competition_id: String, row: Dictionary) -> String:
	var before := counts(club_id, competition_id)
	if row.is_empty():
		var rows := listed_rows(club_id, competition_id)
		rows.sort_custom(func(a, b): return int(a.get("ovr", 0)) < int(b.get("ovr", 0)))
		if not rows.is_empty():
			row = rows[0]
	var after := _after(before, row) if not row.is_empty() else before
	if int(before.get("keepers", 0)) >= KEEPER_MIN and int(after.get("keepers", 0)) < KEEPER_MIN:
		return "keeper_min"
	var reasons_before := MarketEligibility.breaches(competition_id,
		str(before.get("association_code", "")), before)
	var reasons_after := MarketEligibility.breaches(competition_id,
		str(after.get("association_code", "")), after)
	for code in reasons_after:
		if str(code) == "list_full":
			continue
		if not reasons_before.has(code):
			return str(code)
	return "list_full"


static func _floors_hold(club_id: String, competition_id: String, before: Dictionary,
		after: Dictionary) -> bool:
	if int(before.get("keepers", 0)) >= KEEPER_MIN and int(after.get("keepers", 0)) < KEEPER_MIN:
		return false
	var reasons_before := MarketEligibility.breaches(competition_id,
		str(before.get("association_code", "")), before)
	var reasons_after := MarketEligibility.breaches(competition_id,
		str(after.get("association_code", "")), after)
	for code in reasons_after:
		if str(code) == "list_full":
			continue
		if not reasons_before.has(code):
			return false
	return true


static func _after(before: Dictionary, row: Dictionary) -> Dictionary:
	var after := before.duplicate()
	var exempt := int(row.get("u21_exempt", 0)) == 1 \
		or MarketLists.under_21(str(row.get("player_id", "")))
	if not exempt:
		after["slots"] = maxi(int(after.get("slots", 0)) - 1, 0)
	if str(row.get("pos", "")) == "GK":
		after["keepers"] = maxi(int(after.get("keepers", 0)) - 1, 0)
	var association := str(after.get("association_code", ""))
	var owned := str(row.get("homegrown_club_id", "")) != "" \
		and str(row.get("homegrown_club_id", "")) == str(row.get("club_id", ""))
	if owned:
		after["homegrown"] = maxi(int(after.get("homegrown", 0)) - 1, 0)
		after["club_trained"] = maxi(int(after.get("club_trained", 0)) - 1, 0)
	if owned or MarketEligibility.is_association_trained(str(row.get("nationality", "")), association):
		after["association"] = maxi(int(after.get("association", 0)) - 1, 0)
	if MarketEligibility.is_non_eu(str(row.get("nationality", "")), association):
		after["non_eu"] = maxi(int(after.get("non_eu", 0)) - 1, 0)
	return after


static func _row_of(club_id: String, competition_id: String, player_id: String) -> Dictionary:
	for row in listed_rows(club_id, competition_id):
		if str(row.get("player_id", "")) == player_id:
			return row
	return {}


static func _shed_table() -> bool:
	return not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'market_shed';").is_empty()
