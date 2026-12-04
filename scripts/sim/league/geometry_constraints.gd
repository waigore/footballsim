class_name SeasonGeometryConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["league", "europe", "pyramid", "cup"]
const DOMAIN := "season-geometry"

const ID_MEMBERSHIP := "C-GEOM-01"
const ID_EUROPE := "C-GEOM-02"
const ID_DEEPEST := "C-GEOM-03"
const ID_BALANCE := "C-GEOM-04"
const ID_CUP := "C-GEOM-05"
const ID_HOST := "C-GEOM-06"
const ID_PERIODS := "C-GEOM-07"
const ID_ACCESS := "C-GEOM-08"

const FAC_EARLY := ["R1", "R2", "R3", "R4", "R5"]

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	return _finish(scope, _collect(scope))


static func after_geometry() -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "world"}
	var found: Array = []
	for scope in SCOPES:
		found.append_array(_collect(str(scope)))
	return _finish("world", found)


static func _collect(scope: String) -> Array:
	match scope:
		"league":
			return _league_breaches()
		"europe":
			return _europe_breaches()
		"pyramid":
			return _balance_breaches()
		"cup":
			return _cup_breaches()
	return []


static func _league_breaches() -> Array:
	var found: Array = []
	for cid in active_leagues():
		var want := int(LeagueRules.read(str(cid)).get("clubs", 0))
		if want <= 0:
			continue
		var have := clubs_in(str(cid))
		if have != want:
			found.append(breach(ID_MEMBERSHIP,
				"%s holds %d clubs but the rules say %d" % [str(cid), have, want]))
	var known := {}
	for cid in LeagueTiers.order():
		known[str(cid)] = true
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0;"):
		var comp := str(row.get("competition_id", ""))
		if not known.has(comp):
			found.append(breach(ID_DEEPEST,
				"%s sits in %s, outside every league tier" % [str(row.get("id", "")), comp]))
	return found


static func _europe_breaches() -> Array:
	var found: Array = []
	var ids := "'" + "', '".join(PackedStringArray(LeagueUefa.IDS)) + "'"
	for row in PLDatabase.rows(
			"SELECT member_id, COUNT(*) AS n FROM competition_member "
			+ "WHERE member_kind = 'club' AND competition_id IN (" + ids + ") "
			+ "AND role NOT LIKE 'drop:%' GROUP BY member_id HAVING n > 1;"):
		found.append(breach(ID_EUROPE,
			"%s holds %d live European entries" % [str(row.get("member_id", "")),
			int(row.get("n", 0))]))
	found.append_array(_access_breaches())
	return found


static func _access_breaches() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null:
		return found
	var rows := LeagueEuropeEntries.reading(save, "UECL")
	for club_id in rows.keys():
		var note: Dictionary = rows[club_id]
		var kind := str(note.get("kind", ""))
		if kind == "playoff" and str(note.get("source", "")) != "ECL PLAY-OFF WINNER":
			found.append(breach(ID_ACCESS,
				"%s holds the UECL play-off slot but is not the play-off winner" % str(club_id)))
	var entries := LeagueEuropeEntries.reading(save, "UEL")
	var cup_winners := 0
	for club_id in entries.keys():
		if str((entries[club_id] as Dictionary).get("kind", "")) == "cup":
			cup_winners += 1
	if cup_winners > 1:
		found.append(breach(ID_ACCESS,
			"%d clubs hold a cup slot in the Europa League" % cup_winners))
	return found


static func _balance_breaches() -> Array:
	var found: Array = []
	for pair in LeagueTiers.pairs(active_leagues()):
		var top := str((pair as Array)[0])
		var bottom := str((pair as Array)[1])
		var lower := LeagueRules.read(bottom)
		if str(lower.get("playoff_format", "")) == "":
			continue
		var down := int(LeagueRules.read(top).get("relegation_places", 0))
		if DutchNacompetitie.format(lower):
			found.append_array(_dutch_balance(top, bottom, lower, down))
			continue
		var up := int(lower.get("promotion_places", 0)) + 1
		if up != down:
			found.append(breach(ID_BALANCE,
				"%s promotes %d but %s relegates %d" % [bottom, up, top, down]))
	found.append_array(_period_breaches())
	return found


static func _dutch_balance(top: String, bottom: String, lower: Dictionary,
		down: int) -> Array:
	var found: Array = []
	var up := int(lower.get("promotion_places", 0)) + 1
	var down_total := down + int(LeagueRules.read(top).get("relegation_playoff_places", 0))
	if up != down_total:
		found.append(breach(ID_BALANCE,
			"%s promotes %d but %s drops %d (direct plus the play-off)"
			% [bottom, up, top, down_total]))
	return found


static func _period_breaches() -> Array:
	var found: Array = []
	for cid in active_leagues():
		var rules := LeagueRules.read(str(cid))
		if str(rules.get("period_rounds", "")) == "":
			continue
		var spans := DutchPeriods.breaks(str(cid))
		if spans.is_empty():
			found.append(breach(ID_PERIODS, "%s declares period_rounds but reads none" % str(cid)))
			continue
		var clubs := _period_clubs(str(cid), rules)
		var unique := {}
		var auto := int(rules.get("promotion_places", 0))
		var final_rows := _final_table(str(cid))
		var automatic := {}
		for i in range(mini(auto, final_rows.size())):
			automatic[str((final_rows[i] as Dictionary)["club_id"])] = true
		var held := 0
		for club in clubs:
			if unique.has(club):
				found.append(breach(ID_PERIODS, "%s entered the period pool twice" % club))
			if _is_filial(club):
				found.append(breach(ID_PERIODS, "%s is a Jong side with a period place" % club))
			unique[club] = true
			held += 1
		var want := spans.size() + 2
		if held != want:
			found.append(breach(ID_PERIODS,
				"%s holds %d period entrants, the four periods plus two by place say %d"
				% [str(cid), held, want]))
	return found


static func _period_clubs(competition_id: String, rules: Dictionary) -> Array:
	return DutchEurope.seven_club_entrants(competition_id, int(rules.get("promotion_places", 0)))


static func _final_table(competition_id: String) -> Array:
	var rows: Array = PLDatabase.rows(
		"SELECT t.club_id AS club_id FROM league_table t JOIN club c ON c.id = t.club_id "
		+ "WHERE t.competition_id = ? ORDER BY t.points DESC, (t.gf - t.ga) DESC, "
		+ "t.gf DESC, c.name ASC;", [competition_id])
	return rows


static func _is_filial(club_id: String) -> bool:
	return str(PLRepository.shared().club(club_id).get("reserve_of", "")) != ""


static func _cup_breaches() -> Array:
	var found: Array = []
	for row in PLRepository.shared().cups():
		var cid := str(row.get("id", ""))
		var rules: Variant = (row as Dictionary).get("rules", {})
		if not (rules is Dictionary):
			continue
		var entrants: Dictionary = (rules as Dictionary).get("entrants", {})
		var rounds := _cup_rounds(cid)
		if rounds.is_empty():
			continue
		var seen := {}
		for rnd in rounds.keys():
			for club in (rounds[rnd] as Array):
				var key := str(club)
				if seen.has(key):
					found.append(breach(ID_CUP,
						"%s enters %s twice (%s and %s)" % [key, cid, str(seen[key]), str(rnd)]))
					continue
				seen[key] = str(rnd)
		for rnd in entrants.keys():
			var want := int((entrants as Dictionary)[rnd])
			if want <= 0:
				continue
			var have := (rounds.get(str(rnd), []) as Array).size()
			if have != want:
				found.append(breach(ID_CUP,
					"%s %s holds %d clubs but the rules say %d" % [cid, str(rnd), have, want]))
		for club in seen.keys():
			if PLDatabase.row("SELECT 1 AS n FROM club WHERE id = ?;", [str(club)]).is_empty():
				found.append(breach(ID_CUP, "%s enters %s but is not a club" % [str(club), cid]))
	found.append_array(_host_breaches())
	return found


static func _host_breaches() -> Array:
	var found: Array = []
	for rid in FAC_EARLY:
		var rule := LeagueCup.round_rule("FAC", rid)
		if rule.is_empty():
			continue
		var host := str(rule.get("host", "draw"))
		if host != "draw":
			found.append(breach(ID_HOST,
				"FA Cup %s is marked %s, but its early rounds keep the first club drawn at home"
				% [rid, host]))
	for row in PLRepository.shared().cups():
		var cid := str(row.get("id", ""))
		var pair := _tier_pair(cid)
		if pair.is_empty():
			continue
		for entry in LeagueCup.rounds(cid):
			var rnd: Dictionary = entry
			var rid := str(rnd.get("id", ""))
			var host := str(rnd.get("host", "draw"))
			var probes := [[pair[0], pair[1]], [pair[1], pair[0]]]
			for probe in probes:
				var first := str((probe as Array)[0])
				var second := str((probe as Array)[1])
				var order := LeagueCup.host_order(cid, rid, first, second)
				var want := _host_home(host, first, second)
				if str(order[0]) != want:
					found.append(breach(ID_HOST,
						"%s %s hosts %s under its %s rule" % [cid, rid, str(order[0]), host]))
	return found


static func _host_home(host: String, first: String, second: String) -> String:
	if host != "lower":
		return first
	var tier_first := LeagueCup.tier_of(first)
	var tier_second := LeagueCup.tier_of(second)
	if tier_first == tier_second:
		return first
	return first if tier_first > tier_second else second


static func _tier_pair(competition_id: String) -> Array:
	var picks: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' ORDER BY member_id;", [competition_id]):
		var club := str(row.get("member_id", ""))
		if club == "" or picks.has(club):
			continue
		if picks.is_empty():
			picks.append(club)
			continue
		if LeagueCup.tier_of(club) != LeagueCup.tier_of(str(picks[0])):
			return [str(picks[0]), club]
	return []


static func _cup_rounds(competition_id: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT role, member_id FROM competition_member "
			+ "WHERE competition_id = ? AND member_kind = 'club' ORDER BY role, member_id;",
			[competition_id]):
		var role := str(row.get("role", ""))
		if role == "" or role.begins_with("drop:"):
			continue
		var cell: Variant = out.get(role, [])
		var list: Array = cell if cell is Array else []
		list.append(str(row.get("member_id", "")))
		out[role] = list
	return out


static func active_leagues() -> Array:
	var out: Array = []
	var known := LeagueTiers.order()
	for row in PLDatabase.rows(
			"SELECT competition_id FROM save_competition WHERE active = 1 "
			+ "ORDER BY position, competition_id;"):
		var cid := str(row.get("competition_id", ""))
		if known.has(cid) and not out.has(cid):
			out.append(cid)
	if not out.is_empty():
		return out
	for cid in known:
		if clubs_in(str(cid)) > 0:
			out.append(str(cid))
	return out


static func clubs_in(competition_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[competition_id]).get("n", 0))


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("season_geometry")


static func checked_ids() -> Array:
	return [ID_MEMBERSHIP, ID_EUROPE, ID_DEEPEST, ID_BALANCE, ID_CUP, ID_HOST, ID_PERIODS,
		ID_ACCESS]


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _record(found: Array) -> void:
	ConstraintBreaches.record(DOMAIN, found)


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
