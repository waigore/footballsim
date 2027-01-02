class_name ConmebolAccessFieldScopes
extends RefCounted


static func access(ctx: Dictionary) -> Array:
	var found: Array = []
	var field: Dictionary = ctx["field"] if ctx.has("field") else _association_places()
	var holders: Dictionary = ctx["title_holder"] if ctx.has("title_holder") \
		else _recopa_holders()
	for iso in ConmebolAccessConstraints.BASE_ACCESS:
		var expected := int((ConmebolAccessConstraints.BASE_ACCESS[iso] as Array)[0])
		var bound := int(field.get(iso, 0))
		var bonus := int(holders.get(iso, 0))
		if bound != expected and bound != expected + bonus and bound != expected + 1:
			found.append(_breach(ConmebolAccessConstraints.ID_PLACES,
				"%s holds %d Libertadores places, the statute names %d%s"
				% [iso, bound, expected, " (+1 title holder)" if bonus else ""]))
	found.append_array(fallback_breaches(ctx, ConmebolAccessConstraints.ID_PLACES))
	return found


static func fallback_breaches(ctx: Dictionary, id: String) -> Array:
	var found: Array = []
	if not bool(ctx.get("world", _live_world())):
		return found
	var carried: Dictionary = ctx["carried"] if ctx.has("carried") else _live_carried()
	var shipped: Array = ctx["shipped"] if ctx.has("shipped") \
		else LeagueConmebolEntries.PLAYABLE
	for raw_iso in shipped:
		var iso := str(raw_iso)
		var count := int(carried.get(iso, 0))
		if count > 0:
			found.append(_breach(id,
				"%s carried %d CARRIED OVER clubs in a world save" % [iso, count]))
	return found


static func _live_world() -> bool:
	var save := LeagueSave.current
	return save != null and save.is_world()


static func _live_carried() -> Dictionary:
	var save := LeagueSave.current
	if save == null or not save.is_world():
		return {}
	var stored := str(save.meta.get(LeagueConmebolEntries.META, ""))
	if stored == "":
		return {}
	return LeagueConmebolEntries.carried(save, int(stored) - 1)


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


static func composition(_ctx: Dictionary) -> Array:
	return _stages("LIB", ConmebolAccessConstraints.LIB_STAGES) \
		+ _stages("SUD", ConmebolAccessConstraints.SUD_STAGES)


static func _stages(competition_id: String, expected: Dictionary) -> Array:
	var found: Array = []
	var counts := _field_counts("")
	for stage in expected.keys():
		var want := int(expected[stage])
		var got := int(counts.get("%s|%s" % [competition_id, str(stage)], 0))
		if got == 0:
			continue
		var id := ConmebolAccessConstraints.ID_LIB if competition_id == "LIB" \
			else ConmebolAccessConstraints.ID_SUD
		if got != want:
			found.append(_breach(id, "%s %s holds %d clubs, the law names %d"
				% [competition_id, str(stage), got, want]))
		if got % 2 != 0 and str(stage) != "GS":
			found.append(_breach(id, "%s %s is not an even field (%d)"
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


static func reserve(ctx: Dictionary) -> Array:
	var found: Array = []
	var used: Dictionary = ctx.get("used", _reserve_used())
	var reserve_pool: Dictionary = ctx.get("reserve", _reserve_pool())
	for iso in used.keys():
		if int(used[iso]) > int(reserve_pool.get(iso, 0)):
			found.append(_breach(ConmebolAccessConstraints.ID_RESERVE,
				"%s used %d stubs, the seed authored %d"
				% [iso, int(used[iso]), int(reserve_pool.get(iso, 0))]))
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


static func _breach(id: String, detail: String) -> Dictionary:
	return ConmebolAccessConstraints.breach(id, detail)
