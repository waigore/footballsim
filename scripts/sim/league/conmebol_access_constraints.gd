class_name ConmebolAccessConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["access", "composition", "pots", "recopa", "reserve", "determinism",
	"projection", "prizes", "live"]
const DOMAIN := "conmebol-access"

const ID_PLACES := "C-CONM-01"
const ID_LIB := "C-CONM-02"
const ID_SUD := "C-CONM-03"
const ID_POTS := "C-CONM-04"
const ID_RECOPA := "C-CONM-05"
const ID_RESERVE := "C-CONM-06"
const ID_DETERMINISM := "C-CONM-07"
const ID_PROJECTION := "C-CONM-08"
const ID_PRIZES := "C-CONM-09"
const ID_LIVE := "C-CONM-10"

const BASE_ACCESS := {"BRA": [7, 6], "ARG": [6, 6],
	"BOL": [4, 4], "CHI": [4, 4], "COL": [4, 4], "ECU": [4, 4],
	"PAR": [4, 4], "PER": [4, 4], "URU": [4, 4], "VEN": [4, 4]}

const LIB_STAGES := {"F1": 6, "F2": 16, "F3": 8, "GS": 32, "R16": 16}
const SUD_STAGES := {"F1": 32, "GS": 32, "KOPO": 16, "R16": 16}

static var assert_on_breach := true


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"access":
			found.append_array(_check_places(ctx))
		"composition":
			found.append_array(_check_lib(ctx))
			found.append_array(_check_sud(ctx))
		"pots":
			found.append_array(_check_pots(ctx))
		"recopa":
			found.append_array(_check_recopa(ctx))
		"reserve":
			found.append_array(_check_reserve(ctx))
		"determinism":
			found.append_array(_check_determinism(ctx))
		"projection":
			found.append_array(_check_projection(ctx))
		"prizes":
			found.append_array(_check_prizes(ctx))
		"live":
			found.append_array(_check_live(ctx))
	return _finish(scope, found)


static func _enabled(ctx: Dictionary) -> bool:
	if ctx.has("enabled"):
		return bool(ctx["enabled"])
	var save := LeagueSave.current
	return save != null and str(save.meta.get("conmebol", "off")) == "on"


static func _check_places(ctx: Dictionary) -> Array:
	var found: Array = []
	var field: Dictionary = ctx["field"] if ctx.has("field") else _association_places()
	var holders: Dictionary = ctx["title_holder"] if ctx.has("title_holder") else _recopa_holders()
	for iso in BASE_ACCESS:
		var expected := int((BASE_ACCESS[iso] as Array)[0])
		var bound := int(field.get(iso, 0))
		var bonus := int(holders.get(iso, 0))
		if bound != expected and bound != expected + bonus and bound != expected + 1:
			found.append(breach(ID_PLACES, "%s holds %d Libertadores places, the statute names %d%s"
				% [iso, bound, expected, " (+1 title holder)" if bonus else ""]))
	return found


static func _recopa_holders() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT c.country AS iso, COUNT(*) AS n FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE m.competition_id = 'REC' "
			+ "AND m.member_kind = 'club' AND m.role = 'F' GROUP BY c.country;"):
		out[str(row["iso"])] = int(row["n"])
	return out


static func _association_places() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT c.country AS iso, COUNT(DISTINCT m.member_id) AS n "
			+ "FROM competition_member m JOIN club c ON c.id = m.member_id "
			+ "WHERE m.competition_id = 'LIB' AND m.member_kind = 'club' "
			+ "AND m.role NOT LIKE 'drop:%' GROUP BY c.country;"):
		out[str(row["iso"])] = int(row["n"])
	return out


static func _check_lib(_ctx: Dictionary) -> Array:
	return _check_stages("LIB", LIB_STAGES)


static func _check_sud(_ctx: Dictionary) -> Array:
	return _check_stages("SUD", SUD_STAGES)


static func _check_stages(competition_id: String, expected: Dictionary) -> Array:
	var found: Array = []
	var counts := _field_counts("")
	for stage in expected.keys():
		var want := int(expected[stage])
		var got := int(counts.get("%s|%s" % [competition_id, str(stage)], 0))
		if got == 0:
			continue
		var id := ID_LIB if competition_id == "LIB" else ID_SUD
		if got != want:
			found.append(breach(id, "%s %s holds %d clubs, the law names %d"
				% [competition_id, str(stage), got, want]))
		if got % 2 != 0 and str(stage) != "GS":
			found.append(breach(id, "%s %s is not an even field (%d)"
				% [competition_id, str(stage), got]))
	return found


static func _field_counts(stage: String) -> Dictionary:
	var out := {}
	var sql := ("SELECT competition_id, role, COUNT(*) AS n FROM competition_member "
		+ "WHERE member_kind = 'club' ")
	var binds: Array = []
	if stage != "":
		sql += "AND role = ? "
		binds.append(stage)
	sql += "GROUP BY competition_id, role;"
	for row in PLDatabase.rows(sql, binds):
		var key := "%s|%s" % [str(row["competition_id"]), str(row["role"])]
		out[key] = int(row["n"])
	return out


static func _check_pots(ctx: Dictionary) -> Array:
	var found: Array = []
	var groups: Variant = ctx.get("groups", [])
	if not (groups is Array):
		return found
	var association := {}
	for club in PLRepository.shared().club_ids("LIB"):
		association[str(club)] = str(PLRepository.shared().club(str(club)).get("country", ""))
	for group in (groups as Array):
		var seen := {}
		for club in (group as Array):
			var iso := str(association.get(str(club), ""))
			if iso != "" and seen.has(iso):
				found.append(breach(ID_POTS, "group holds two %s clubs" % iso))
			seen[iso] = true
	return found


static func _check_recopa(ctx: Dictionary) -> Array:
	var found: Array = []
	var lib := str(ctx.get("lib_champion", _champion("LIB")))
	var sud := str(ctx.get("sud_champion", _champion("SUD")))
	if lib == "" or sud == "":
		return found
	if lib == sud:
		found.append(breach(ID_RECOPA, "the Recopa pairs %s with itself" % lib))
	return found


static func _champion(competition_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = 'F' "
		+ "AND winner_club_id <> '' LIMIT 1;", [competition_id])
	return str(row.get("winner_club_id", ""))


static func _check_reserve(ctx: Dictionary) -> Array:
	var found: Array = []
	var used: Dictionary = ctx.get("used", _reserve_used())
	var reserve: Dictionary = ctx.get("reserve", _reserve_pool())
	for iso in used.keys():
		if int(used[iso]) > int(reserve.get(iso, 0)):
			found.append(breach(ID_RESERVE, "%s used %d stubs, the seed authored %d"
				% [iso, int(used[iso]), int(reserve.get(iso, 0))]))
	return found


static func _reserve_used() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT country, COUNT(*) AS n FROM club WHERE reserve_of = '' AND stub = 1 "
			+ "GROUP BY country;"):
		out[str(row["country"])] = int(row["n"])
	return out


static func _reserve_pool() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT country, COUNT(*) AS n FROM club WHERE stub = 1 GROUP BY country;"):
		out[str(row["country"])] = int(row["n"])
	return out


static func _check_determinism(ctx: Dictionary) -> Array:
	var found: Array = []
	var first: Variant = ctx.get("groups")
	var again: Variant = ctx.get("groups_again")
	if not (first is Array) or not (again is Array):
		return found
	if JSON.stringify(first) != JSON.stringify(again):
		found.append(breach(ID_DETERMINISM, "the same seed drew two different group sets"))
	return found


static func _check_projection(ctx: Dictionary) -> Array:
	var expected: Variant = ctx.get("rollover", [])
	var projected: Variant = ctx.get("projected", [])
	if not (expected is Array) or not (projected is Array):
		return []
	var found: Array = []
	for entry in (expected as Array):
		if not (projected as Array).has(str(entry)):
			found.append(breach(ID_PROJECTION,
				"the rollover writes %s, the projection does not" % str(entry)))
	for entry in (projected as Array):
		if not (expected as Array).has(str(entry)):
			found.append(breach(ID_PROJECTION,
				"the projection adds %s, the rollover does not" % str(entry)))
		if found.size() >= 8:
			break
	return found


static func _check_prizes(_ctx: Dictionary) -> Array:
	var found: Array = []
	for cid in LeagueConmebol.IDS:
		var rule := MarketPrize.conmebol_rule(str(cid))
		if rule.is_empty():
			found.append(breach(ID_PRIZES, "%s has no CONMEBOL prize table" % str(cid)))
	for row in PLDatabase.rows(
			"SELECT club_id, counterparty, season_index, COUNT(*) AS n, MIN(amount) AS lo "
			+ "FROM club_ledger WHERE kind = ? AND (counterparty LIKE 'LIB:%' "
			+ "OR counterparty LIKE 'SUD:%' OR counterparty LIKE 'REC:%') "
			+ "GROUP BY club_id, counterparty, season_index;",
			[MarketFinance.KIND_PRIZE]):
		if int(row.get("n", 0)) > 1:
			found.append(breach(ID_PRIZES, "%s paid %d times for %s"
				% [str(row["club_id"]), int(row["n"]), str(row["counterparty"])]))
		if int(row.get("lo", 0)) <= 0:
			found.append(breach(ID_PRIZES, "%s received non-positive prize for %s"
				% [str(row["club_id"]), str(row["counterparty"])]))
	return found


static func _check_live(_ctx: Dictionary) -> Array:
	var found: Array = []
	for cid in LeagueConmebol.IDS:
		var competition_id := str(cid)
		var ids := LeagueConmebol.round_ids(competition_id)
		for i in range(ids.size()):
			var round_id := str(ids[i])
			if not LeagueConmebol.has_stage(competition_id, round_id):
				continue
			if not _round_legs_played(competition_id, round_id):
				continue
			for tie in PLDatabase.rows(
					"SELECT tie_index, winner_club_id FROM cup_tie "
					+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id]):
				if str(tie["winner_club_id"]) == "":
					found.append(breach(ID_LIVE, "%s %s tie %s never recorded a winner"
						% [competition_id, round_id, str(tie["tie_index"])]))
			if i + 1 >= ids.size() or LeagueConmebol.has_stage(competition_id, str(ids[i + 1])):
				continue
			if not _successor_unblocked(competition_id, str(ids[i + 1])):
				continue
			found.append(breach(ID_LIVE, "%s %s is complete but %s was never drawn"
				% [competition_id, round_id, str(ids[i + 1])]))
	return found


static func _round_legs_played(competition_id: String, round_id: String) -> bool:
	var open := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND stage = ? "
		+ "AND status <> 'played';", [competition_id, round_id])
	return int(open.get("n", 0)) == 0 and int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, round_id]).get("n", 0)) > 0


static func _successor_unblocked(competition_id: String, next_round: String) -> bool:
	if competition_id != "SUD" or next_round != "KOPO":
		return true
	return LeagueConmebol.stage_complete("LIB", LeagueConmebol.GROUP_STAGE)


static func checked_ids() -> Array:
	return SCOPES.map(func(scope: String) -> String:
		match scope:
			"access":
				return ID_PLACES
			"pots":
				return ID_POTS
			"recopa":
				return ID_RECOPA
			"reserve":
				return ID_RESERVE
			"determinism":
				return ID_DETERMINISM
			"projection":
				return ID_PROJECTION
			"prizes":
				return ID_PRIZES
			"live":
				return ID_LIVE
		return ID_LIB)


static func context(_save: LeagueSave = null, _played_season: int = 0) -> Dictionary:
	return {}


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
