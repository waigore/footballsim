class_name SeasonMidseasonFlush
extends RefCounted


const TABLE_FIELDS := ["played", "won", "drawn", "lost", "gf", "ga", "points",
	"home_played", "home_won", "home_drawn", "home_lost", "home_gf", "home_ga",
	"away_played", "away_won", "away_drawn", "away_lost", "away_gf", "away_ga"]

var save: LeagueSave = null
var season_index := 0
var fixtures := {}
var ties := {}
var tables := {}
var stats := {}
var forms := {}
var prizes := {}
var rounds := {}
var existing_prizes := {}
var prizes_checked := false
var prizes_invalidated := false
var locks_applied := false
var form_order: Array = []
var form_order_pos := 0
var stat_cache := {}


func _init(owner: LeagueSave) -> void:
	save = owner
	season_index = owner.season_index() if owner != null else 0


func add_fixture(cid: String, stage: String, fixture_id: String, home_goals: int,
		away_goals: int, pens_home: int = -1, pens_away: int = -1, extra_time: bool = false,
		tie_winner: String = "", result_kind: String = "") -> void:
	fixtures[fixture_id] = {"id": fixture_id, "cid": cid, "stage": stage,
		"home_goals": home_goals, "away_goals": away_goals, "pens_home": pens_home,
		"pens_away": pens_away, "extra_time": 1 if extra_time else 0,
		"tie_winner": tie_winner, "result_kind": result_kind}


func add_tie(cid: String, round_id: String, tie_index: int, home_goals: int,
		away_goals: int, winner: String, pens_home: int, pens_away: int,
		extra_time: bool) -> void:
	ties["%s\u001f%s\u001f%d" % [cid, round_id, tie_index]] = {"cid": cid,
		"round_id": round_id, "tie_index": tie_index, "home_goals": home_goals,
		"away_goals": away_goals, "winner": winner, "pens_home": pens_home,
		"pens_away": pens_away, "extra_time": 1 if extra_time else 0}


func add_table_result(club_id: String, competition_id: String, goals_for: int,
		goals_against: int, rules: Dictionary, side: String = "") -> void:
	var key := "%s|%s" % [club_id, competition_id]
	if not tables.has(key):
		var row := {"club": club_id, "comp": competition_id, "season": season_index}
		for field in TABLE_FIELDS:
			row[field] = 0
		tables[key] = row
	LeagueStandingsRank.tally(tables, key, goals_for, goals_against, rules, side)


func line_rows(club_id: String, competition_id: String, ids: PackedStringArray) -> Array:
	var cache_key := "%s|%s" % [club_id, competition_id]
	if stat_cache.has(cache_key):
		return stat_cache[cache_key]
	var rows: Array = []
	for i in range(ids.size()):
		var player_id := ids[i]
		var key := "%s|%s|%s" % [player_id, competition_id, club_id]
		if not stats.has(key):
			stats[key] = {"player_id": player_id, "competition_id": competition_id,
				"club_id": club_id, "season": season_index, "apps": 0, "goals": 0,
				"assists": 0, "summary_goals": 0}
		rows.append(stats[key])
	stat_cache[cache_key] = rows
	return rows


func add_form_line(player_id: String, fixture_id: String, kickoff: String, rating: float,
		goals: int, assists: int, result: String) -> void:
	var row := [player_id, fixture_id, kickoff, season_index, rating, goals, assists,
		result]
	var list: Array = forms.get(player_id, [])
	if list.size() < PlayerForm.LIMIT:
		list.append(row)
		forms[player_id] = list
		return
	var weakest := 0
	for i in range(1, list.size()):
		if _form_key(list[i]) < _form_key(list[weakest]):
			weakest = i
	if _form_key(row) > _form_key(list[weakest]):
		list[weakest] = row


func _form_key(row: Array) -> String:
	return "%s\u001f%s" % [str(row[2]), str(row[1])]


func add_prize(club_id: String, date: String, amount: int, counterparty: String) -> void:
	if club_id == "" or amount <= 0 or counterparty == "" or date == "":
		return
	var key := "%s\u001f%s" % [club_id, counterparty]
	if prizes.has(key):
		return
	prizes[key] = {"club": club_id, "date": date, "amount": amount,
		"counterparty": counterparty}


func add_round(competition_id: String, round_id: String) -> void:
	rounds["%s\u001f%s" % [competition_id, round_id]] = {"cid": competition_id,
		"rid": round_id, "season": season_index, "complete": true}


func has_fixtures(cid: String, stage: String) -> bool:
	for value in fixtures.values():
		var row: Dictionary = value
		if str(row.get("cid", "")) == cid and str(row.get("stage", "")) == stage:
			return true
	return false


func absorb_deferred(blob: Dictionary) -> void:
	LeagueMembership.apply_deferred(blob)
	var ties_in: Array = blob.get("ties", [])
	if not ties_in.is_empty():
		var values: Array = []
		for raw in ties_in:
			var row: Dictionary = raw
			values.append([str(row.get("competition_id", "")), str(row.get("round_id", "")),
				int(row.get("tie_index", 0)), str(row.get("home_club_id", "")),
				str(row.get("away_club_id", "")), str(row.get("winner_club_id", "")),
				int(row.get("home_goals", 0)), int(row.get("away_goals", 0)),
				int(row.get("pens_home", -1)), int(row.get("pens_away", -1)),
				int(row.get("extra_time", 0)), int(row.get("season_index", season_index))])
		PLDatabase.insert_many("cup_tie",
			["competition_id", "round_id", "tie_index", "home_club_id", "away_club_id",
			"winner_club_id", "home_goals", "away_goals", "pens_home", "pens_away",
			"extra_time", "season_index"], values, "REPLACE")
	var fixtures_in: Array = blob.get("fixtures", [])
	if not fixtures_in.is_empty():
		var values: Array = []
		for raw in fixtures_in:
			var row: Dictionary = raw
			values.append([str(row.get("id", "")), str(row.get("competition_id", "")),
				int(row.get("matchday", 0)), str(row.get("kickoff", "")),
				str(row.get("kickoff_time", "")), str(row.get("home_club_id", "")),
				str(row.get("away_club_id", "")), str(row.get("status", "pending")),
				int(row.get("watched", 0)), int(row.get("suggested", 0)),
				str(row.get("stage", "")), int(row.get("leg", 1)),
				int(row.get("season_index", season_index))])
		PLDatabase.insert_many("league_fixture",
			["id", "competition_id", "matchday", "kickoff", "kickoff_time", "home_club_id",
			"away_club_id", "status", "watched", "suggested", "stage", "leg",
			"season_index"], values, "REPLACE")
	for raw in blob.get("rounds", []):
		var row: Dictionary = raw
		var cid := str(row.get("competition_id", ""))
		var rid := str(row.get("round_id", ""))
		var key := "%s\u001f%s" % [cid, rid]
		if rounds.has(key):
			var done: Dictionary = rounds[key]
			done["position"] = int(row.get("position", 0))
			done["season_index"] = int(row.get("season_index", season_index))
			done["complete"] = true
		else:
			rounds[key] = {"cid": cid, "rid": rid, "complete": false,
				"position": int(row.get("position", 0)), "status": "open",
				"season_index": int(row.get("season_index", season_index))}


func flush_fixtures(cid: String = "", stage: String = "", limit: int = 0) -> int:
	var keys: Array = []
	for key in fixtures.keys():
		var row: Dictionary = fixtures[key]
		if cid != "" and str(row.get("cid", "")) != cid:
			continue
		if stage != "" and str(row.get("stage", "")) != stage:
			continue
		keys.append(key)
		if limit > 0 and keys.size() >= limit:
			break
	if keys.is_empty():
		return 0
	var rows: Array = []
	for key in keys:
		rows.append(fixtures[key])
		fixtures.erase(key)
	SeasonMidseasonWrite.fixtures(rows)
	return rows.size()


func flush_ties(cid: String = "", round_id: String = "", limit: int = 0) -> int:
	var keys: Array = []
	for key in ties.keys():
		var row: Dictionary = ties[key]
		if cid != "" and str(row.get("cid", "")) != cid:
			continue
		if round_id != "" and str(row.get("round_id", "")) != round_id:
			continue
		keys.append(key)
		if limit > 0 and keys.size() >= limit:
			break
	if keys.is_empty():
		return 0
	var rows: Array = []
	for key in keys:
		rows.append(ties[key])
		ties.erase(key)
	SeasonMidseasonWrite.ties(rows)
	return rows.size()


func flush_tables(cid: String = "", limit: int = 0) -> int:
	var keys: Array = []
	for key in tables.keys():
		var row: Dictionary = tables[key]
		if cid != "" and str(row.get("comp", "")) != cid:
			continue
		keys.append(key)
		if limit > 0 and keys.size() >= limit:
			break
	if keys.is_empty():
		return 0
	var rows: Array = []
	for key in keys:
		rows.append(tables[key])
	SeasonMidseasonWrite.tables(rows, TABLE_FIELDS)
	return rows.size()


func flush_stats(limit: int = 0) -> int:
	var keys: Array = stats.keys()
	if limit > 0 and keys.size() > limit:
		keys = keys.slice(0, limit)
	if keys.is_empty():
		return 0
	var rows: Array = []
	for key in keys:
		rows.append(stats[key])
		stats.erase(key)
	SeasonMidseasonWrite.stats(rows)
	return rows.size()


func flush_forms(limit: int = 0) -> int:
	var rows: Array = []
	if form_order_pos >= form_order.size():
		form_order = forms.keys()
		form_order.sort()
		form_order_pos = 0
	while form_order_pos < form_order.size() and (limit <= 0 or rows.size() < limit):
		var player_id := str(form_order[form_order_pos])
		var list: Array = forms.get(player_id, [])
		while not list.is_empty() and (limit <= 0 or rows.size() < limit):
			rows.append(list.pop_back())
		if list.is_empty():
			forms.erase(player_id)
		form_order_pos += 1
	if rows.is_empty():
		return 0
	SeasonMidseasonWrite.forms(rows)
	return rows.size()


func prune_forms() -> void:
	if not PLDatabase.table_exists("player_form"):
		return
	PLDatabase.execute(
		"DELETE FROM player_form WHERE rowid IN (SELECT rowid FROM (SELECT rowid, "
		+ "ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY kickoff DESC, fixture_id DESC) "
		+ "AS rn FROM player_form) WHERE rn > ?);", [PlayerForm.LIMIT])


func absorb_prizes(rows_in: Array) -> void:
	for raw in rows_in:
		var row: Dictionary = raw
		if int(row.get("season", 0)) != 0 \
				and int(row.get("season", 0)) != season_index:
			continue
		var club := str(row.get("club", ""))
		var counterparty := str(row.get("counterparty", ""))
		var amount := int(row.get("amount", 0))
		if club == "" or counterparty == "" or amount <= 0:
			continue
		add_prize(club, str(row.get("date", "")), amount, counterparty)


func flush_prizes(limit: int = 0) -> int:
	if not prizes_checked:
		prizes_checked = true
		if PLDatabase.table_exists("club_ledger"):
			for row in PLDatabase.rows(
					"SELECT club_id, counterparty FROM club_ledger WHERE kind = ? "
					+ "AND season_index = ?;",
					[MarketFinance.KIND_PRIZE, season_index]):
				existing_prizes["%s\u001f%s" % [str(row["club_id"]),
					str(row["counterparty"])]] = true
		else:
			prizes.clear()
			return 0
	var keys: Array = []
	for key in prizes.keys():
		if existing_prizes.has(key):
			prizes.erase(key)
			continue
		keys.append(key)
		if limit > 0 and keys.size() >= limit:
			break
	if keys.is_empty():
		_invalidate_finance()
		return 0
	var rows: Array = []
	var cash := {}
	for key in keys:
		var row: Dictionary = prizes[key]
		prizes.erase(key)
		existing_prizes[key] = true
		rows.append(row)
		var club := str(row["club"])
		if not cash.has(club):
			cash[club] = {"amount": 0, "date": str(row["date"])}
		var cell: Dictionary = cash[club]
		cell["amount"] = int(cell["amount"]) + int(row["amount"])
		if str(row["date"]) > str(cell["date"]):
			cell["date"] = str(row["date"])
	var sql := "INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
	sql += "counterparty, player_id, deal_id) SELECT ?, json_extract(value,'$.date'), "
	sql += "json_extract(value,'$.club'), ?, json_extract(value,'$.amount'), "
	sql += "json_extract(value,'$.counterparty'), '', '' FROM json_each(?);"
	PLDatabase.execute(sql, [season_index, MarketFinance.KIND_PRIZE, JSON.stringify(rows)])
	MarketFinance.credit_cash_many(cash)
	if prizes.is_empty():
		_invalidate_finance()
	return rows.size()


func _invalidate_finance() -> void:
	if prizes_invalidated:
		return
	prizes_invalidated = true
	MarketFinance.invalidate()


func flush_rounds(limit: int = 0) -> int:
	var keys: Array = rounds.keys()
	if limit > 0 and keys.size() > limit:
		keys = keys.slice(0, limit)
	if keys.is_empty():
		return 0
	var fresh: Array = []
	var updates: Array = []
	for key in keys:
		var row: Dictionary = rounds[key]
		var complete := bool(row.get("complete", false))
		if row.has("position"):
			row["status"] = "complete" if complete else "open"
			fresh.append(row)
		elif complete:
			updates.append(row)
		rounds.erase(key)
	SeasonMidseasonWrite.rounds(fresh, updates)
	return keys.size()


func apply_table_locks_and_penalties() -> void:
	if locks_applied:
		return
	locks_applied = true
	LeagueStandingsLocks.apply_points(save, tables)
	if not PLDatabase.table_exists("season_penalty"):
		return
	for row in PLDatabase.rows(
			"SELECT SUM(points) AS points, club_id, competition_id FROM season_penalty "
			+ "WHERE season_index = ? AND applied = 1 GROUP BY club_id, competition_id;",
			[season_index]):
		var key := "%s|%s" % [str(row["club_id"]), str(row["competition_id"])]
		if not tables.has(key):
			continue
		var line: Dictionary = tables[key]
		line["points"] = int(line.get("points", 0)) - int(row.get("points", 0))


func clear() -> void:
	fixtures.clear()
	ties.clear()
	tables.clear()
	stats.clear()
	forms.clear()
	stat_cache.clear()
	form_order.clear()
	form_order_pos = 0
	prizes.clear()
	rounds.clear()
	existing_prizes.clear()
