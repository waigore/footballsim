class_name StatRadarScopes
extends RefCounted


const ID_PROFILE := "C-STAT-06"
const ID_AVERAGE := "C-STAT-07"
const TOL := 0.000001
const MAX := 99.0

const COLUMNS := "id, role, pac, sho, pas, dri, def, phy, gk_div, gk_han, gk_kic, gk_ref, gk_spd, subs"


static func profile(ctx: Dictionary) -> Array:
	var found: Array = []
	if _fault(ctx, "bad_profile"):
		found.append(ConstraintDomain.breach(ID_PROFILE,
			"a planted radar profile disagreed with the stored columns"))
	if not PLDatabase.table_exists("player"):
		return found
	found.append_array(_profiles())
	if not StatRadar.shared().profile("NOT-A-PLAYER").is_empty():
		found.append(ConstraintDomain.breach(ID_PROFILE,
			"a missing player returned a radar profile"))
	return found


static func average(ctx: Dictionary) -> Array:
	var found: Array = []
	if _fault(ctx, "bad_average"):
		found.append(ConstraintDomain.breach(ID_AVERAGE,
			"a planted radar average disagreed with the cohort"))
	if not PLDatabase.table_exists("player"):
		return found
	var competition := _first_id("SELECT id FROM competition WHERE COALESCE(json_extract(rules, '$.kind'), "
		+ "'league') = 'league' ORDER BY id LIMIT 1;")
	if competition == "":
		return found
	var club := _first_club(competition)
	if club == "":
		return found
	var club_rows := _cohort("club", club)
	var league_rows := _cohort("league", competition)
	found.append_array(_averages(club_rows, league_rows, club, competition))
	found.append_array(_unavailable(competition))
	found.append_array(_cache(club, competition, club_rows))
	return found


static func _fault(ctx: Dictionary, key: String) -> bool:
	if not ctx.has(key):
		return false
	var raw: Variant = ctx.get(key, false)
	if raw is bool:
		return raw
	return str(raw) != "" and str(raw) != "false"


static func _first_id(sql: String, binds: Array = []) -> String:
	return str(PLDatabase.row(sql, binds).get("id", ""))


static func _first_club(competition: String) -> String:
	return _first_id("SELECT c.id FROM club c JOIN player p ON p.club_id = c.id "
		+ "WHERE c.competition_id = ? AND c.stub = 0 GROUP BY c.id ORDER BY c.id LIMIT 1;",
		[competition])


static func _profiles() -> Array:
	var found: Array = []
	var outfield := PLDatabase.row("SELECT " + COLUMNS + " FROM player "
		+ "WHERE role <> 'GK' ORDER BY id LIMIT 1;")
	var keeper := PLDatabase.row("SELECT " + COLUMNS + " FROM player "
		+ "WHERE role = 'GK' ORDER BY id LIMIT 1;")
	for raw in [outfield, keeper]:
		var row: Dictionary = raw
		if row.is_empty():
			continue
		_check_row(found, row)
	return found


static func _check_row(found: Array, row: Dictionary) -> void:
	var player_id := str(row.get("id", ""))
	var subs := _parse_subs(row.get("subs"))
	for role in ["", str(row.get("role", "")), "CM", "GK"]:
		_check_role(found, row, subs, player_id, role)


static func _check_role(found: Array, row: Dictionary, subs: Dictionary, player_id: String,
		role: String) -> void:
	var effective: String = str(row.get("role", "")) if role == "" else role
	var keeper: bool = effective == "GK"
	for mode in [StatRadar.FACE, StatRadar.GROUPS]:
		var got := StatRadar.shared().profile(player_id, mode, role)
		_expect_profile(found, got, row, subs, keeper, mode)
		var again := StatRadar.shared().profile(player_id, mode, role)
		if str(again.get("values", [])) != str(got.get("values", [])):
			found.append(ConstraintDomain.breach(ID_PROFILE,
				"repeated %s profiles of %s differed" % [mode, player_id]))


static func _expect_profile(found: Array, got: Dictionary, row: Dictionary,
		subs: Dictionary, keeper: bool, mode: String) -> void:
	var player_id := str(row.get("id", ""))
	if bool(got.get("is_keeper", false)) != keeper:
		found.append(ConstraintDomain.breach(ID_PROFILE,
			"%s profile reported the wrong role" % player_id))
	if str(got.get("labels", [])) != str(_labels(keeper, mode)):
		found.append(ConstraintDomain.breach(ID_PROFILE,
			"%s %s profile labels drifted from %s" % [player_id, mode, str(_labels(keeper, mode))]))
	var expected := _raw_profile(row, subs, keeper, mode)
	var values: Array = got.get("values", [])
	_compare_values(found, ID_PROFILE, values, expected,
		"%s %s profile" % [player_id, mode])


static func _compare_values(found: Array, raw_id: String, values: Array, expected: Array,
		label: String) -> void:
	if values.size() != expected.size():
		found.append(ConstraintDomain.breach(raw_id,
			"%s returned %d axes, expected %d" % [label, values.size(), expected.size()]))
		return
	for i in range(values.size()):
		var value := float(values[i])
		if value < 0.0 or value > MAX:
			found.append(ConstraintDomain.breach(raw_id,
				"%s axis %d reads %.2f, outside 0..99" % [label, i, value]))
		if absf(value - float(expected[i])) > TOL:
			found.append(ConstraintDomain.breach(raw_id,
				"%s axis %d reads %.4f, expected %.4f" % [label, i, value, float(expected[i])]))


static func _labels(keeper: bool, mode: String) -> Array:
	if mode == StatRadar.GROUPS:
		if keeper:
			return AttrDefs.KEEPER_GROUP_LABELS.duplicate()
		var out: Array = []
		for group in AttrDefs.GROUPS:
			out.append(str((group as Array)[0]))
		return out
	return AttrDefs.GLOVE_LABELS.duplicate() if keeper else AttrDefs.FACE_HEADS.duplicate()


static func _raw_profile(row: Dictionary, subs: Dictionary, keeper: bool,
		mode: String) -> Array:
	if mode == StatRadar.GROUPS:
		return _groups(subs, keeper)
	var out: Array = []
	var keys: Array = AttrDefs.GLOVE_COLUMNS if keeper else AttrDefs.FACE_KEYS
	for key in keys:
		var value: Variant = row.get(str(key), null)
		out.append(0.0 if value == null else clampf(float(int(value)), 0.0, MAX))
	return out


static func _groups(subs: Dictionary, keeper: bool) -> Array:
	var out: Array = []
	if keeper:
		for key in AttrDefs.KEEPER_GROUP[1]:
			out.append(clampf(float(int(subs.get(str(key), 0))), 0.0, MAX))
		return out
	for group in AttrDefs.GROUPS:
		var members: Array = (group as Array)[1]
		var total := 0.0
		for key in members:
			total += float(int(subs.get(str(key), 0)))
		out.append(clampf(total / float(members.size()), 0.0, MAX))
	return out


static func _averages(club_rows: Array, league_rows: Array, club: String,
		competition: String) -> Array:
	var found: Array = []
	for role in ["CM", "GK"]:
		for mode in [StatRadar.FACE, StatRadar.GROUPS]:
			var keeper: bool = role == "GK"
			_check_average(found, StatRadar.shared().squad_average(club, role, mode),
				club_rows, keeper, mode, "club %s" % club)
			_check_average(found, StatRadar.shared().league_average(competition, role, mode),
				league_rows, keeper, mode, "league %s" % competition)
	return found


static func _check_average(found: Array, got: Dictionary, rows: Array, keeper: bool,
		mode: String, label: String) -> void:
	var expected := _expected_average(rows, keeper, mode)
	if expected.is_empty():
		if not got.is_empty():
			found.append(ConstraintDomain.breach(ID_AVERAGE,
				"%s %s average should be unavailable" % [label, mode]))
		return
	if not bool(got.get("available", false)):
		found.append(ConstraintDomain.breach(ID_AVERAGE,
			"%s %s average came back unavailable" % [label, mode]))
		return
	if str(got.get("labels", [])) != str(_labels(keeper, mode)):
		found.append(ConstraintDomain.breach(ID_AVERAGE,
			"%s %s average labels drifted" % [label, mode]))
	if int(got.get("count", 0)) != int(expected["count"]):
		found.append(ConstraintDomain.breach(ID_AVERAGE,
			"%s %s counted %d players, expected %d" % [
				label, mode, int(got.get("count", 0)), int(expected["count"])]))
	var values: Array = got.get("values", [])
	var want: Array = expected["values"]
	_compare_values(found, ID_AVERAGE, values, want,
		"%s %s average" % [label, mode])


static func _cohort(kind: String, scope_id: String) -> Array:
	var sql := "SELECT " + COLUMNS + " FROM player "
	if kind == "club":
		sql += "WHERE club_id = ? ORDER BY id;"
	else:
		sql += "WHERE club_id IN (SELECT id FROM club WHERE competition_id = ?) ORDER BY id;"
	var out: Array = []
	for raw in PLDatabase.rows(sql, [scope_id]):
		var row: Dictionary = raw
		var subs := _parse_subs(row.get("subs"))
		var face: Array = []
		for key in AttrDefs.FACE_KEYS:
			var value: Variant = row.get(str(key), null)
			face.append(null if value == null else float(int(value)))
		var gk: Array = []
		for key in AttrDefs.GLOVE_COLUMNS:
			var glove: Variant = row.get(str(key), null)
			gk.append(null if glove == null else float(int(glove)))
		out.append({"id": str(row.get("id", "")), "role": str(row.get("role", "")),
			"face": face, "gk": gk, "group": _groups(subs, false),
			"keeper_group": _groups(subs, true)})
	return out


static func _expected_average(rows: Array, keeper: bool, mode: String) -> Dictionary:
	var count := 0
	var axes := 5 if keeper else 6
	var totals: Array = []
	var seen: Array = []
	for _i in range(axes):
		totals.append(0.0)
		seen.append(0)
	for raw in rows:
		var row: Dictionary = raw
		if keeper and str(row.get("role", "")) != "GK":
			continue
		var values: Array = _axis_values(row, keeper, mode)
		if values.size() != axes:
			continue
		count += 1
		for i in range(axes):
			var value: Variant = values[i]
			if value == null:
				continue
			totals[i] = float(totals[i]) + float(value)
			seen[i] = int(seen[i]) + 1
	if count <= 0:
		return {}
	var out: Array = []
	for i in range(axes):
		if int(seen[i]) <= 0:
			return {}
		out.append(float(totals[i]) / float(seen[i]))
	return {"count": count, "values": out}


static func _axis_values(entry: Dictionary, keeper: bool, mode: String) -> Array:
	if mode == StatRadar.GROUPS:
		return entry.get("keeper_group") if keeper else entry.get("group")
	return entry.get("gk") if keeper else entry.get("face")


static func _unavailable(competition: String) -> Array:
	var found: Array = []
	var radar := StatRadar.shared()
	if not radar.squad_average("", "CM").is_empty():
		found.append(ConstraintDomain.breach(ID_AVERAGE,
			"an empty club id returned a squad average"))
	if not radar.league_average("", "CM").is_empty():
		found.append(ConstraintDomain.breach(ID_AVERAGE,
			"an empty competition id returned a league average"))
	if not radar.league_average("NOT-A-COMPETITION", "CM").is_empty():
		found.append(ConstraintDomain.breach(ID_AVERAGE,
			"an unknown competition returned a league average"))
	var cup := _first_id("SELECT id FROM competition WHERE json_extract(rules, "
		+ "'$.kind') IN ('cup', 'continental', 'supercup') ORDER BY id LIMIT 1;")
	if cup != "" and cup != competition:
		if not radar.league_average(cup, "CM").is_empty():
			found.append(ConstraintDomain.breach(ID_AVERAGE,
				"the non-league competition %s returned a league average" % cup))
	return found


static func _cache(club: String, competition: String, club_rows: Array) -> Array:
	var found: Array = []
	var radar := StatRadar.shared()
	var player_id := ""
	if not club_rows.is_empty():
		player_id = str((club_rows[0] as Dictionary).get("id", ""))
	PLRepositoryCatalogue.shared().competition(competition)
	radar.invalidate()
	if player_id != "":
		found.append_array(_repeated("profile",
			func() -> Variant: return radar.profile(player_id, "FACE")))
	found.append_array(_repeated("squad average",
		func() -> Variant: return radar.squad_average(club, "CM", "FACE")))
	found.append_array(_repeated("league average",
		func() -> Variant: return radar.league_average(competition, "CM", "FACE")))
	radar.invalidate()
	var before := PLDatabase.query_count
	radar.squad_average(club, "CM", "FACE")
	if PLDatabase.query_count == before:
		found.append(ConstraintDomain.breach("C-STAT-05",
			"invalidating the radar kept a cached squad cohort"))
	return found


static func _repeated(label: String, call: Callable) -> Array:
	var found: Array = []
	var before := PLDatabase.query_count
	var first: Variant = call.call()
	var first_queries := PLDatabase.query_count - before
	before = PLDatabase.query_count
	var second: Variant = call.call()
	if PLDatabase.query_count != before:
		found.append(ConstraintDomain.breach("C-STAT-05",
			"a repeated radar %s issued %d new queries"
			% [label, PLDatabase.query_count - before]))
	if str(second) != str(first):
		found.append(ConstraintDomain.breach("C-STAT-05",
			"a repeated radar %s returned different values" % label))
	if first_queries > 1:
		found.append(ConstraintDomain.breach("C-STAT-05",
			"a radar %s issued %d queries" % [label, first_queries]))
	return found


static func _parse_subs(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var text := str(raw) if raw != null else ""
	if text == "":
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}
