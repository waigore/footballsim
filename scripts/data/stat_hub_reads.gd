class_name StatHubReads
extends RefCounted


const PAGE_SIZE := 50
const SCOPES := [StatMetrics.LEAGUE, StatMetrics.COUNTRY,
	StatMetrics.CONTINENT, StatMetrics.WORLD]


static func eff_scope(scope: String) -> String:
	if scope == StatMetrics.POSITION_LEAGUE:
		return StatMetrics.LEAGUE
	if SCOPES.has(scope):
		return scope
	return ""


static func resolve(scope: String, scope_id: String) -> Array:
	var eff := eff_scope(scope)
	if eff == "":
		return ["", ""]
	if eff == StatMetrics.WORLD:
		return [eff, ""]
	if str(scope_id) == "":
		return [eff, ""]
	return [eff, str(scope_id)]


static func valid_scope(eff: String, scope_id: String) -> bool:
	if eff == "":
		return false
	if eff == StatMetrics.WORLD:
		return true
	return scope_id != ""


static func scope_ids(scope: String) -> Array:
	return StatCohortIndex.shared().scope_ids(scope)


static func scope_club_ids(clubs: Dictionary, eff: String, scope_id: String) -> Array:
	var out: Array = []
	for raw in clubs.keys():
		var cid := str(raw)
		var row: Dictionary = clubs[raw]
		var keep := false
		if eff == StatMetrics.WORLD:
			keep = true
		elif eff == StatMetrics.LEAGUE:
			keep = str(row.get("competition_id", "")) == scope_id
		elif eff == StatMetrics.COUNTRY:
			keep = str(row.get("country", "")) == scope_id
		elif eff == StatMetrics.CONTINENT:
			keep = str(row.get("continent", "")) == scope_id
		if keep:
			out.append(cid)
	out.sort()
	return out


static func scope_competitions(clubs: Dictionary, club_ids: Array) -> Array:
	var seen := {}
	for raw in club_ids:
		var cid := str(raw)
		if not clubs.has(cid):
			continue
		var comp := str((clubs[cid] as Dictionary).get("competition_id", ""))
		if comp != "":
			seen[comp] = true
	var out: Array = seen.keys()
	out.sort()
	return out


static func slice(full: Array, page: int, played: int,
		extra: Dictionary = {}) -> Dictionary:
	var total := full.size()
	var total_pages := maxi(1, int(ceil(float(total) / float(PAGE_SIZE))))
	var current := clampi(int(page), 1, total_pages)
	var from := (current - 1) * PAGE_SIZE
	var rows: Array = full.slice(from, mini(from + PAGE_SIZE, total))
	var out := {
		"rows": rows, "total": total, "page": current, "page_size": PAGE_SIZE,
		"total_pages": total_pages, "played_matches": played,
	}
	for key in extra.keys():
		out[key] = extra[key]
	return out


static func empty_slice(extra: Dictionary = {}) -> Dictionary:
	return slice([], 1, 0, extra)


static func cached_slice(prefix: String, scope: String, scope_id: String,
		page: int, build: Callable, variant: String = "",
		extra: Dictionary = {}) -> Dictionary:
	var bounds := resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not valid_scope(eff, sid):
		return empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := prefix + "|" + eff + "|" + sid
	if variant != "":
		key += "|" + variant
	var found: Variant = store.cached(key, func() -> Array:
		return build.call(store, eff, sid))
	var full: Array = found if found is Array else []
	return slice(full, page, store._played_matches(eff, sid), extra)


static func is_keeper(row: Dictionary) -> bool:
	return str(row.get("role", "")) == "GK" or str(row.get("pos", "")) == "GK"


static func position_group(row: Dictionary) -> String:
	var pos := str(row.get("pos", row.get("role", "")))
	return str(MarketValuation.FAMILY.get(pos, pos))


static func name_ci(row: Dictionary) -> String:
	return str(row.get("name", "")).to_lower()


static func compare_name(a: Dictionary, b: Dictionary) -> int:
	var na := name_ci(a)
	var nb := name_ci(b)
	if na < nb:
		return -1
	if na > nb:
		return 1
	var ia := str(a.get("id", ""))
	var ib := str(b.get("id", ""))
	if ia < ib:
		return -1
	if ia > ib:
		return 1
	return 0


static func table_rows(clubs: Dictionary) -> Dictionary:
	var out := {}
	var save := LeagueSave.current
	if save != null and PLDatabase.table_exists("league_table"):
		for raw in LeagueLedger.table(""):
			var row: Dictionary = raw
			var cid := str(row.get("club_id", ""))
			if not clubs.has(cid):
				continue
			var comp := str(row.get("competition_id", ""))
			if comp != str((clubs[cid] as Dictionary).get("competition_id", "")):
				continue
			out[cid] = normalize_table_row(row, clubs[cid], comp)
		return out
	var source := StatCohortReads.season_table()
	for raw_id in source.keys():
		var cid := str(raw_id)
		if not clubs.has(cid):
			continue
		var row: Dictionary = source[raw_id]
		out[cid] = normalize_table_row(row, clubs[cid],
			str((clubs[cid] as Dictionary).get("competition_id", "")))
	return out


static func normalize_table_row(row: Dictionary, club: Dictionary,
		competition_id: String) -> Dictionary:
	var win_pts := 3
	var draw_pts := 1
	var save := LeagueSave.current
	if save != null and competition_id != "":
		var rules: Dictionary = save.rules_for(competition_id)
		win_pts = int(rules.get("win_points", 3))
		draw_pts = int(rules.get("draw_points", 1))
	var home_won := int(row.get("home_won", 0))
	var home_drawn := int(row.get("home_drawn", 0))
	var away_won := int(row.get("away_won", 0))
	var away_drawn := int(row.get("away_drawn", 0))
	return {
		"id": str(club.get("id", "")),
		"name": str(row.get("club_name", club.get("name", ""))),
		"abbr": str(row.get("club_abbr", club.get("abbr", ""))),
		"country": str(club.get("country", "")),
		"continent": str(club.get("continent", "")),
		"competition_id": competition_id,
		"position": int(row.get("position", 0)),
		"played": int(row.get("played", 0)),
		"won": int(row.get("won", 0)),
		"drawn": int(row.get("drawn", 0)),
		"lost": int(row.get("lost", 0)),
		"gf": int(row.get("gf", 0)),
		"ga": int(row.get("ga", 0)),
		"points": int(row.get("points", 0)),
		"home_played": int(row.get("home_played", 0)),
		"home_won": home_won, "home_drawn": home_drawn,
		"home_lost": int(row.get("home_lost", 0)),
		"home_gf": int(row.get("home_gf", 0)),
		"home_ga": int(row.get("home_ga", 0)),
		"home_points": home_won * win_pts + home_drawn * draw_pts,
		"away_played": int(row.get("away_played", 0)),
		"away_won": away_won, "away_drawn": away_drawn,
		"away_lost": int(row.get("away_lost", 0)),
		"away_gf": int(row.get("away_gf", 0)),
		"away_ga": int(row.get("away_ga", 0)),
		"away_points": away_won * win_pts + away_drawn * draw_pts,
	}


static func club_identity(club_id: String, clubs: Dictionary) -> Dictionary:
	var club: Dictionary = clubs.get(club_id, {})
	return {
		"id": club_id,
		"name": str(club.get("name", "")),
		"abbr": str(club.get("abbr", "")),
		"country": str(club.get("country", "")),
		"continent": str(club.get("continent", "")),
		"competition_id": str(club.get("competition_id", "")),
	}


static func player_identity(pid: String, prow: Dictionary,
		clubs: Dictionary) -> Dictionary:
	var club_id := str(prow.get("club_id", ""))
	var club: Dictionary = clubs.get(club_id, {})
	var pos := str(prow.get("pos", prow.get("role", "")))
	var age: Variant = prow.get("age", null)
	return {
		"id": pid,
		"name": str(prow.get("name", "")),
		"club_id": club_id,
		"club_name": str(club.get("name", "")),
		"club_abbr": str(club.get("abbr", "")),
		"country": str(club.get("country", "")),
		"position": pos,
		"position_group": str(MarketValuation.FAMILY.get(pos, pos)),
		"age": int(age) if age != null else 0,
		"ovr": int(round(float(prow.get("ovr", 0)))),
	}


static func assign_ranks(rows: Array) -> Array:
	for i in range(rows.size()):
		(rows[i] as Dictionary)["rank"] = i + 1
	return rows


static func season_stats_for(stats: Dictionary, pid: String) -> Dictionary:
	return stats.get(pid, {})


static func fixture_time(row: Dictionary) -> String:
	return str(row.get("kickoff", "")) + " " + str(row.get("kickoff_time", ""))


static func table_row(club: Dictionary, source: Dictionary) -> Dictionary:
	var comp := str(club.get("competition_id", ""))
	return normalize_table_row(source if not source.is_empty() else {}, club, comp)


static func side_block(row: Dictionary, prefix: String) -> Dictionary:
	var gf := int(row.get(prefix + "_gf", 0))
	var ga := int(row.get(prefix + "_ga", 0))
	return {
		"played": int(row.get(prefix + "_played", 0)),
		"won": int(row.get(prefix + "_won", 0)),
		"drawn": int(row.get(prefix + "_drawn", 0)),
		"lost": int(row.get(prefix + "_lost", 0)),
		"gf": gf, "ga": ga, "gd": gf - ga,
		"points": int(row.get(prefix + "_points", 0)),
	}
