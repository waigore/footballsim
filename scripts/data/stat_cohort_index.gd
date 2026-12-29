class_name StatCohortIndex
extends "res://scripts/data/stat_cohort_values.gd"

const LEAGUE := StatMetrics.LEAGUE
const COUNTRY := StatMetrics.COUNTRY
const CONTINENT := StatMetrics.CONTINENT
const WORLD := StatMetrics.WORLD
const POSITION_LEAGUE := StatMetrics.POSITION_LEAGUE
const SCOPES := [LEAGUE, COUNTRY, CONTINENT, WORLD]

static var _shared: StatCohortIndex = null


static func shared() -> StatCohortIndex:
	if _shared == null:
		_shared = StatCohortIndex.new()
	return _shared


func invalidate() -> void:
	_cache.clear()
	_base.clear()
	_epoch = -1
	_stamp = -1


func available() -> bool:
	_sync()
	return StatCohortReads.available()


func scope_ids(scope: String) -> Array:
	_sync()
	var eff := _eff_scope(scope)
	if eff == WORLD:
		return [""]
	if eff == "":
		return []
	var clubs := _clubs()
	if eff == LEAGUE:
		var present := {}
		for raw_id in clubs.keys():
			present[str((clubs[raw_id] as Dictionary).get("competition_id", ""))] = true
		var out: Array = []
		var save := LeagueSave.current
		if save != null:
			for raw in save.actives:
				var cid := str(raw)
				if present.has(cid):
					out.append(cid)
			return out
		if not _base.has("competitions"):
			_base["competitions"] = StatCohortReads.competition_rows()
		var comps: Variant = _base["competitions"]
		if comps is Array:
			for row in (comps as Array):
				var cid := str((row as Dictionary).get("id", ""))
				if str((row as Dictionary).get("kind", "")) == "league" and present.has(cid):
					out.append(cid)
		return out
	if eff == COUNTRY:
		var present := {}
		for raw_id in clubs.keys():
			present[str((clubs[raw_id] as Dictionary).get("country", ""))] = true
		var out: Array = []
		var seen := {}
		for region in LeagueRegions.regions():
			for name in ((region as Dictionary).get("countries", []) as Array):
				var code := MarketNationalities.code_of(str(name))
				if code != "" and present.has(code) and not seen.has(code):
					seen[code] = true
					out.append(code)
		var rest: Array = []
		for raw_code in present.keys():
			var code := str(raw_code)
			if code != "" and not seen.has(code):
				rest.append(code)
		rest.sort()
		out.append_array(rest)
		return out
	var present_regions := {}
	for raw_id in clubs.keys():
		present_regions[str((clubs[raw_id] as Dictionary).get("continent", ""))] = true
	var out: Array = []
	for region in LeagueRegions.regions():
		var rid := str((region as Dictionary).get("id", ""))
		if present_regions.has(rid):
			out.append(rid)
	return out


func scope_id_of(metric_id: String, entity_id: String, scope: String) -> String:
	_sync()
	var meta := StatMetrics.meta(metric_id)
	if meta.is_empty():
		return ""
	var resolved := str(scope)
	if resolved == "":
		resolved = str(meta.get("default_scope", ""))
	var eff := _eff_scope(resolved)
	if eff == "" or eff == WORLD:
		return ""
	if str(meta["kind"]) == StatMetrics.PLAYER:
		var info := _player_info(entity_id)
		if info.is_empty():
			return ""
		var club_id := str(info.get("club_id", ""))
		if club_id == "" or not _clubs().has(club_id):
			return ""
		return _scope_id_for_club(club_id, eff)
	if not _clubs().has(entity_id):
		return ""
	return _scope_id_for_club(entity_id, eff)


func scope_label(metric_id: String, scope: String, scope_id: String,
		position: String = "") -> String:
	_sync()
	var eff := _eff_scope(scope)
	if eff == "":
		return ""
	var base := ""
	if eff == WORLD:
		base = "WORLD"
	elif eff == LEAGUE:
		if not _base.has("competitions"):
			_base["competitions"] = StatCohortReads.competition_rows()
		var label := scope_id
		var comps: Variant = _base["competitions"]
		if comps is Array:
			for row in (comps as Array):
				if str((row as Dictionary).get("id", "")) == scope_id:
					label = str((row as Dictionary).get("short_name",
						(row as Dictionary).get("name", scope_id)))
					break
		base = label.to_upper()
	elif eff == COUNTRY:
		base = str(MarketNationalities.row_of(scope_id).get("name", scope_id)).to_upper()
	else:
		var region := LeagueRegions.label(scope_id)
		base = (region if region != "" else scope_id).to_upper()
	if position != "" and StatMetrics.kind_of(metric_id) == StatMetrics.PLAYER:
		return "%s IN %s" % [position, base]
	return base


func reading(metric_id: String, entity_id: String, scope: String = "",
		position: String = "") -> Dictionary:
	_sync()
	var meta := StatMetrics.meta(metric_id)
	if meta.is_empty() or not StatCohortReads.available():
		return {}
	var kind := str(meta["kind"])
	var resolved := str(scope)
	if resolved == "":
		resolved = str(meta.get("default_scope", ""))
	var eff := _eff_scope(resolved)
	if eff == "":
		return {}
	var scope_id := ""
	var family_pos := ""
	if kind == StatMetrics.CLUB:
		if not _clubs().has(entity_id):
			return {}
		scope_id = _scope_id_for_club(entity_id, eff)
	else:
		var info := _player_info(entity_id)
		if info.is_empty():
			return {}
		var club_id := str(info.get("club_id", ""))
		if eff != WORLD and (club_id == "" or not _clubs().has(club_id)):
			return {}
		scope_id = _scope_id_for_club(club_id, eff)
		var raw_pos := str(info.get("pos", info.get("role", "")))
		family_pos = str(MarketValuation.FAMILY.get(raw_pos, raw_pos))
	if eff != WORLD and scope_id == "":
		return {}
	var pos := str(position)
	if kind == StatMetrics.PLAYER and resolved == POSITION_LEAGUE and pos == "":
		pos = family_pos
	var dist := distribution(metric_id, resolved, scope_id, pos)
	if dist.is_empty():
		return {}
	var values: Dictionary = dist["values"]
	if not values.has(entity_id):
		return {}
	var sorted: Array = dist["sorted"]
	var direction := str(meta["direction"])
	var value := float(values[entity_id])
	return {
		"metric": metric_id, "kind": kind, "entity_id": entity_id, "value": value,
		"percentile": StatPercentiles.percentile_of(value, sorted, direction),
		"rank": StatPercentiles.rank_of(value, sorted, direction),
		"count": int(dist["count"]), "median": float(dist["median"]),
		"mean": float(dist["mean"]), "scope": resolved, "scope_id": scope_id,
		"cohort_label": scope_label(metric_id, resolved, scope_id, pos),
	}


func distribution(metric_id: String, scope: String, scope_id: String,
		position: String = "") -> Dictionary:
	_sync()
	var meta := StatMetrics.meta(metric_id)
	if meta.is_empty() or not StatCohortReads.available():
		return {}
	var eff := _eff_scope(scope)
	if eff == "":
		return {}
	var resolved_id := str(scope_id)
	if eff == WORLD:
		resolved_id = ""
	elif resolved_id == "":
		return {}
	var pos := str(position) if str(meta["kind"]) == StatMetrics.PLAYER else ""
	var key := "%s|%s|%s|%s" % [metric_id, eff, resolved_id, pos]
	if _cache.has(key):
		var cached: Variant = _cache[key]
		return cached if cached is Dictionary else {}
	var values := _values_for(metric_id, meta, eff, resolved_id, pos)
	var out := {}
	if not values.is_empty():
		var summary := StatPercentiles.summarize(values.values())
		out = {"values": values, "sorted": summary["sorted"],
			"count": int(summary["count"]), "median": float(summary["median"]),
			"mean": float(summary["mean"])}
	_cache[key] = out
	return out


func leaderboard(metric_id: String, scope: String, scope_id: String,
		position: String = "", query: String = "", descending: bool = true) -> Array:
	_sync()
	var meta := StatMetrics.meta(metric_id)
	var dist := distribution(metric_id, scope, scope_id, position)
	if meta.is_empty() or dist.is_empty():
		return []
	var eff := _eff_scope(scope)
	if eff == "":
		return []
	var values: Dictionary = dist["values"]
	var sorted: Array = dist["sorted"]
	var direction := str(meta["direction"])
	var kind := str(meta["kind"])
	var clubs := _clubs()
	var players := {}
	if kind == StatMetrics.PLAYER:
		players = _players(eff, "" if eff == WORLD else str(scope_id))
	var q := EntitySearchText.fold(str(query))
	var rows: Array = []
	for raw_id in values.keys():
		var id := str(raw_id)
		var value := float(values[raw_id])
		var row := {"id": id, "kind": kind, "value": value,
			"percentile": StatPercentiles.percentile_of(value, sorted, direction),
			"rank": StatPercentiles.rank_of(value, sorted, direction)}
		if kind == StatMetrics.CLUB:
			var club: Dictionary = clubs.get(id, {})
			row["name"] = str(club.get("name", ""))
			row["abbr"] = str(club.get("abbr", ""))
			row["club_id"] = id
			row["club_name"] = str(club.get("name", ""))
			row["country"] = str(club.get("country", ""))
			row["position_group"] = ""
		else:
			var prow: Dictionary = players.get(id, {})
			var club_id := str(prow.get("club_id", ""))
			var club: Dictionary = clubs.get(club_id, {})
			var pos := str(prow.get("pos", prow.get("role", "")))
			row["name"] = str(prow.get("name", ""))
			row["abbr"] = str(club.get("abbr", ""))
			row["club_id"] = club_id
			row["club_name"] = str(club.get("name", ""))
			row["country"] = str(club.get("country", ""))
			row["position_group"] = str(MarketValuation.FAMILY.get(pos, pos))
		if q != "":
			var hay := EntitySearchText.fold("%s|%s|%s" % [str(row["name"]),
				str(row["club_name"]), str(row["abbr"])])
			if hay.find(q) < 0:
				continue
		rows.append(row)
	return _sort_rows(rows, direction, descending)


func _eff_scope(scope: String) -> String:
	if scope == POSITION_LEAGUE:
		return LEAGUE
	if SCOPES.has(scope):
		return scope
	return ""


func _player_info(entity_id: String) -> Dictionary:
	_sync()
	var key := "player|" + entity_id
	if not _base.has(key):
		if PLDatabase.get_db() == null or not PLDatabase.table_exists("player"):
			_base[key] = {}
		else:
			_base[key] = PLDatabase.row(
				"SELECT id, club_id, name, pos, role FROM player WHERE id = ?;", [entity_id])
	var found: Variant = _base[key]
	return found if found is Dictionary else {}


func _scope_id_for_club(club_id: String, eff: String) -> String:
	if eff == WORLD:
		return ""
	if club_id == "" or not _clubs().has(club_id):
		return ""
	var row: Dictionary = _clubs()[club_id]
	if eff == LEAGUE:
		return str(row.get("competition_id", ""))
	if eff == COUNTRY:
		return str(row.get("country", ""))
	if eff == CONTINENT:
		return str(row.get("continent", ""))
	return ""


func _sort_rows(rows: Array, direction: String, descending: bool) -> Array:
	var sign := 1.0
	if direction == StatMetrics.LOWER:
		sign = -1.0
	if not descending:
		sign = -sign
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va := float(a.get("value", 0.0)) * sign
		var vb := float(b.get("value", 0.0)) * sign
		if absf(va - vb) > 1e-6:
			return va > vb
		var na := str(a.get("name", "")).to_lower()
		var nb := str(b.get("name", "")).to_lower()
		if na != nb:
			return na < nb
		return str(a.get("id", "")) < str(b.get("id", "")))
	return rows
