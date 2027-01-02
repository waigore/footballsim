class_name StatCohortScopes
extends "res://scripts/data/stat_cohort_values.gd"

const LEAGUE := StatMetrics.LEAGUE
const COUNTRY := StatMetrics.COUNTRY
const CONTINENT := StatMetrics.CONTINENT
const WORLD := StatMetrics.WORLD
const POSITION_LEAGUE := StatMetrics.POSITION_LEAGUE
const SCOPES := [LEAGUE, COUNTRY, CONTINENT, WORLD]
const PAGE_SIZE := 50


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
