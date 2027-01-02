class_name AcademyPromotion
extends RefCounted


const AI_AGE := 17
const GOD_AGE := 16
const GRADUATE_AGE := 21
const AI_MONTH_CAP := 2
const AI_MERIT_GAP_17 := 0
const AI_MERIT_GAP := 2
const AI_NEED_GAP := 6
const AI_SENIOR_NUMBER := 16
const AI_GROUP_MIN := {"GK": 2, "DEF": 5, "MID": 4, "ATT": 3}
const CONTRACT_YEARS := 3

const NOT_ACADEMY := "not_academy"
const TOO_YOUNG := "too_young"
const LIST_FULL := "list_full"
const NO_PLAYER := "no_player"
const NO_CLUB := "no_club"
const ALREADY_SENIOR := "already_senior"


static func can_promote(player_id: String, actor: String, date: String = "") -> Dictionary:
	if player_id == "" or not PlayerRoster.available():
		return {"ok": false, "code": NO_PLAYER, "detail": "no player"}
	var player := PLDatabase.row(
		"SELECT id, club_id, age, date_of_birth, roster FROM player WHERE id = ?;", [player_id])
	if player.is_empty():
		return {"ok": false, "code": NO_PLAYER, "detail": "no such player"}
	if str(player.get("roster", PlayerRoster.SENIOR)) != PlayerRoster.ACADEMY:
		return {"ok": false, "code": NOT_ACADEMY, "detail": "he is already senior"}
	var club_id := str(player.get("club_id", ""))
	if club_id == "":
		return {"ok": false, "code": NO_CLUB, "detail": "an unattached youth cannot be promoted"}
	var day := date
	if day == "" and LeagueSave.current != null:
		day = LeagueSave.current.current_date()
	var floor_age := GOD_AGE if actor == "god" else AI_AGE
	if age_on(int(player.get("age", 0)), str(player.get("date_of_birth", "")), day) < floor_age:
		return {"ok": false, "code": TOO_YOUNG,
			"detail": "he must be %d to be promoted" % floor_age}
	if not MarketLists.under_21(player_id, day):
		var competition_id := PLRepository.competition_of(club_id)
		var used := MarketLists.slots_used(club_id, competition_id)
		var cap := MarketLists.slots(competition_id)
		if used >= cap:
			return {"ok": false, "code": LIST_FULL,
				"detail": "the list holds %d of %d slots" % [used, cap]}
	return {"ok": true, "code": MarketRegistration.OK, "detail": "", "club_id": club_id}


static func promote(player_id: String, date: String, actor: String = "god",
		armed: bool = false, verify: bool = true) -> Dictionary:
	var verdict := can_promote(player_id, actor, date)
	if not bool(verdict.get("ok", false)):
		return {"ok": false, "code": str(verdict.get("code", "")), "player": player_id,
			"detail": str(verdict.get("detail", ""))}
	var club_id := str(verdict.get("club_id", ""))
	var competition_id := PLRepository.competition_of(club_id)
	var day := date
	if day == "" and LeagueSave.current != null:
		day = LeagueSave.current.current_date()
	var season := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var guard := can_promote(player_id, actor, day)
	if not bool(guard.get("ok", false)):
		PLDatabase.transaction("ROLLBACK;")
		return {"ok": false, "code": str(guard.get("code", "")), "player": player_id,
			"detail": str(guard.get("detail", ""))}
	var low := MarketClauses.top_rowid() if verify else -1
	if not armed:
		MarketClauses.arm_marker(LeagueSave.current)
	var player := PLDatabase.row(
		"SELECT p.id, p.club_id, p.age, p.ovr, p.pos, p.role, p.extras, p.homegrown_club_id, "
		+ "COALESCE(d.potential, 0) AS dev_potential FROM player p "
		+ "LEFT JOIN player_development d ON d.player_id = p.id WHERE p.id = ?;", [player_id])
	var number := _free_number(club_id)
	var ord := int(PLDatabase.row(
		"SELECT COALESCE(MAX(ord), -1) AS n FROM player WHERE club_id = ?;",
		[club_id]).get("n", -1)) + 1
	PLDatabase.execute(
		"UPDATE player SET roster = 'senior', squad = 'bench', number = ?, ord = ? WHERE id = ?;",
		[number, ord, player_id])
	var wage := _wage(int(player.get("ovr", 0)))
	var end := FixtureCalendar.add_days(FixtureCalendar.add_years(day, CONTRACT_YEARS), -1)
	var ovr := int(player.get("ovr", 0))
	var facts := {"id": player_id, "pos": str(player.get("pos", player.get("role", ""))),
		"role": str(player.get("role", "")), "ovr": ovr, "age": int(player.get("age", 0))}
	var potential := MarketClauses.resolve_potential(ovr,
		int(player.get("dev_potential", 0)), player.get("extras", null))
	var club := PLRepository.shared().club_row(club_id)
	var clause := MarketClauses.price(facts, club, day, end, MarketClauses.seed_value(),
		potential)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_contract (player_id, club_id, season_index, start_date, "
		+ "end_date, wage, signing_bonus, agent_fee, release_clause, option_years, status, "
		+ "deal_id, declined) VALUES (?, ?, ?, ?, ?, ?, 0, 0, ?, 0, 'active', '', 0);",
		[player_id, club_id, season, day, end, wage, clause])
	var homegrown := str(player.get("homegrown_club_id", ""))
	MarketRegistrationGate.verify(player_id, club_id, competition_id, "youth", "", season)
	for list_id in SquadList.entries(club_id):
		MarketRegistrationGate.verify(player_id, club_id, str(list_id), "youth", "", season)
	PLDatabase.transaction("COMMIT;")
	if verify:
		MarketConstraints.after_creation(low, MarketClauses.top_rowid())
	_news(player_id, club_id, day)
	NewsIngest.from_youth_promotion(player_id, club_id, day)
	_invalidate(club_id)
	return {"ok": true, "code": MarketRegistration.OK, "player": player_id, "club_id": club_id,
		"number": number, "wage": wage, "homegrown_club_id": homegrown,
		"u21": MarketLists.under_21(player_id, day)}


static func graduate_rollover(save: LeagueSave, date: String,
		competitions: Array = []) -> Dictionary:
	if save == null or date == "" or not PlayerRoster.available():
		return {"entries": 0, "records": []}
	MarketClauses.arm_marker(save)
	var low := MarketClauses.top_rowid()
	var snapshots := {}
	var entries := 0
	var records: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id, p.ovr, p.pos, p.age, p.date_of_birth, "
			+ "c.competition_id FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE p.roster = 'academy' AND p.age >= ? "
			+ "ORDER BY p.club_id, p.ovr DESC, p.id;", [GRADUATE_AGE]):
		var player_id := str(row.get("id", ""))
		var club_id := str(row.get("club_id", ""))
		var competition_id := str(row.get("competition_id", ""))
		if not competitions.is_empty() and not competitions.has(competition_id):
			continue
		if not snapshots.has(club_id):
			snapshots[club_id] = club_snapshot(club_id)
		var snapshot: Dictionary = snapshots[club_id]
		var pos := str(row.get("pos", ""))
		var group := MarketNeeds.group_of(pos)
		var age := age_on(int(row.get("age", 0)), str(row.get("date_of_birth", "")), date)
		var ovr := int(row.get("ovr", 0))
		var verdict := ai_qualifies(age, ovr, group, snapshot)
		if bool(verdict.get("ok", false)) \
				and bool(can_promote(player_id, "ai", date).get("ok", false)) \
				and bool(promote(player_id, date, "ai", true, false).get("ok", false)):
			records.append(_record(club_id, player_id, age, ovr, pos, group, snapshot,
				str(verdict.get("reason", ""))))
			_bump(snapshot, group)
			entries += 1
			continue
		_release(player_id, club_id, date)
		entries += 1
	MarketConstraints.after_creation(low, MarketClauses.top_rowid())
	return {"entries": entries, "records": records}


static func run_ai_month(save: LeagueSave, date: String) -> Dictionary:
	if save == null or date == "" or not PlayerRoster.available():
		return {"ok": false, "promoted": 0, "ids": [], "records": []}
	var promoted := 0
	var ids: Array = []
	var records: Array = []
	MarketClauses.arm_marker(save)
	var low := MarketClauses.top_rowid()
	for row in PLDatabase.rows(
			"SELECT id, competition_id FROM club WHERE stub = 0 AND competition_id <> '' "
			+ "ORDER BY id;"):
		var club_id := str(row.get("id", ""))
		if not save.full_actives().has(str(row.get("competition_id", ""))):
			continue
		var done := _promote_club(club_id, date, AI_MONTH_CAP, true)
		for record in done:
			ids.append(str((record as Dictionary).get("player_id", "")))
			records.append(record)
		promoted += done.size()
	MarketConstraints.after_creation(low, MarketClauses.top_rowid())
	return {"ok": true, "promoted": promoted, "ids": ids, "records": records}


static func run_ai_rollover(save: LeagueSave, date: String,
		competitions: Array = []) -> Dictionary:
	if save == null or date == "" or not PlayerRoster.available():
		return {"ok": false, "promoted": 0, "graduated": 0, "ids": [], "records": []}
	var promoted := 0
	var ids: Array = []
	var records: Array = []
	MarketClauses.arm_marker(save)
	var low := MarketClauses.top_rowid()
	for row in PLDatabase.rows(
			"SELECT id, competition_id FROM club WHERE stub = 0 AND competition_id <> '' "
			+ "ORDER BY id;"):
		var club_id := str(row.get("id", ""))
		if not competitions.is_empty() and not competitions.has(str(row.get("competition_id", ""))):
			continue
		if competitions.is_empty() and not save.full_actives().has(
				str(row.get("competition_id", ""))):
			continue
		var done := _promote_club(club_id, date, -1, true)
		for record in done:
			ids.append(str((record as Dictionary).get("player_id", "")))
			records.append(record)
		promoted += done.size()
	MarketConstraints.after_creation(low, MarketClauses.top_rowid())
	var graduated := graduate_rollover(save, date, competitions)
	records.append_array(graduated.get("records", []))
	return {"ok": true, "promoted": promoted, "graduated": int(graduated.get("entries", 0)),
		"ids": ids, "records": records}


static func club_snapshot(club_id: String) -> Dictionary:
	var groups := {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	var values: Array = []
	for row in PLDatabase.rows(
			"SELECT pos, ovr FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr;",
			[club_id]):
		var group := MarketNeeds.group_of(str(row.get("pos", "")))
		groups[group] = int(groups.get(group, 0)) + 1
		values.append(int(row.get("ovr", 0)))
	var median := 0
	if not values.is_empty():
		median = int(values[int(values.size() / 2)])
	return {"median": median, "senior_count": values.size(), "groups": groups}


static func ai_qualifies(age: int, ovr: int, group: String, snapshot: Dictionary) -> Dictionary:
	if age < AI_AGE:
		return {"ok": false, "reason": ""}
	var median := int(snapshot.get("median", 0))
	var gap := AI_MERIT_GAP_17 if age < 18 else AI_MERIT_GAP
	if median > 0 and ovr >= median - gap:
		return {"ok": true, "reason": "merit"}
	if median <= 0 or ovr < median - AI_NEED_GAP:
		return {"ok": false, "reason": ""}
	if int(snapshot.get("senior_count", 0)) < AI_SENIOR_NUMBER:
		return {"ok": true, "reason": "need"}
	var groups: Dictionary = snapshot.get("groups", {})
	if int(groups.get(group, 0)) < int(AI_GROUP_MIN.get(group, 0)):
		return {"ok": true, "reason": "need"}
	return {"ok": false, "reason": ""}


static func _promote_club(club_id: String, date: String, cap: int,
		armed: bool = false) -> Array:
	var snapshot := club_snapshot(club_id)
	if int(snapshot.get("median", 0)) <= 0:
		return []
	if not armed:
		MarketClauses.arm_marker(LeagueSave.current)
	var records: Array = []
	for row in PLDatabase.rows(
			"SELECT id, pos, ovr, age, date_of_birth FROM player WHERE club_id = ? "
			+ "AND roster = 'academy' ORDER BY ovr DESC, id;", [club_id]):
		if cap >= 0 and records.size() >= cap:
			break
		var player_id := str(row.get("id", ""))
		var age := age_on(int(row.get("age", 0)), str(row.get("date_of_birth", "")), date)
		var pos := str(row.get("pos", ""))
		var group := MarketNeeds.group_of(pos)
		var ovr := int(row.get("ovr", 0))
		var verdict := ai_qualifies(age, ovr, group, snapshot)
		if not bool(verdict.get("ok", false)):
			continue
		if not bool(promote(player_id, date, "ai", true, false).get("ok", false)):
			continue
		records.append(_record(club_id, player_id, age, ovr, pos, group, snapshot,
			str(verdict.get("reason", ""))))
		_bump(snapshot, group)
	return records


static func _record(club_id: String, player_id: String, age: int, ovr: int, pos: String,
		group: String, snapshot: Dictionary, reason: String) -> Dictionary:
	return {
		"player_id": player_id, "club_id": club_id, "age": age, "ovr": ovr, "pos": pos,
		"group": group, "median": int(snapshot.get("median", 0)),
		"senior_count_before": int(snapshot.get("senior_count", 0)),
		"group_depth_before": int((snapshot.get("groups", {}) as Dictionary).get(group, 0)),
		"reason": reason,
	}


static func _bump(snapshot: Dictionary, group: String) -> void:
	snapshot["senior_count"] = int(snapshot.get("senior_count", 0)) + 1
	var groups: Dictionary = snapshot.get("groups", {})
	groups[group] = int(groups.get(group, 0)) + 1


static func age_on(age: int, date_of_birth: String, date: String = "") -> int:
	if date_of_birth != "" and date != "":
		return int((FixtureCalendar.days_from(date)
			- FixtureCalendar.days_from(date_of_birth)) / 365)
	return age


static func _release(player_id: String, club_id: String, date: String) -> void:
	var competition_id := PLRepository.competition_of(club_id)
	var season := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute(
		"UPDATE player SET roster = 'senior', squad = 'bench', number = 0, club_id = '' WHERE id = ?;",
		[player_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_history (player_id, season_index, club_id, "
		+ "competition_id, kind, from_date, to_date) VALUES (?, ?, ?, ?, 'released', '', ?);",
		[player_id, season, club_id, competition_id, date])
	PLDatabase.execute("DELETE FROM player_contract WHERE player_id = ?;", [player_id])
	PLDatabase.execute("DELETE FROM player_registration WHERE player_id = ?;", [player_id])
	PLDatabase.transaction("COMMIT;")
	_invalidate(club_id)


static func _free_number(club_id: String) -> int:
	var taken := {}
	for row in PLDatabase.rows(
			"SELECT number FROM player WHERE club_id = ? AND roster = 'senior';", [club_id]):
		taken[int(row.get("number", 0))] = true
	for number in range(1, 100):
		if not taken.has(number):
			return number
	return 0


static func _wage(ovr: int) -> int:
	var step := maxi(MarketRules.count("wage", "round_to", 10), 1)
	return maxi(step, int(round(float(ovr) * 12.0 / float(step))) * step)


static func _news(player_id: String, club_id: String, date: String) -> void:
	if not MarketNews.available():
		return
	var key := "promoted|%s|%s|%s" % [player_id, club_id, date]
	PLDatabase.execute(
		"INSERT OR IGNORE INTO market_news (season_index, date, kind, deal_id, player_id, "
		+ "from_club_id, to_club_id, club_id, war_id, points, dedupe_key) "
		+ "VALUES (?, ?, 'promoted', '', ?, '', ?, ?, '', 0, ?);",
		[LeagueSave.current.season_index() if LeagueSave.current != null else 0, date,
			player_id, club_id, club_id, key])
	NewsIngest.from_promoted(player_id, club_id, date)


static func _invalidate(club_id: String) -> void:
	PLRepository.shared().invalidate()
	MarketNeeds.forget(club_id)
	MarketShortlist.reset()
	MarketFinance.invalidate()
