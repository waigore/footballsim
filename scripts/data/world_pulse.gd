class_name WorldPulse
extends RefCounted


const CAP := 12
const LENS_WORLD := "world"
const LENS_MY_TEAMS := "my_teams"
const CATEGORY_ALL := "all"
const CATEGORY_HOT_SEAT := "hot_seat"
const CATEGORY_CLUBS := "clubs"
const CATEGORY_PLAYERS := "players"
const CATEGORIES := [CATEGORY_ALL, CATEGORY_HOT_SEAT, CATEGORY_CLUBS, CATEGORY_PLAYERS]
const URGENCY_RANK := {"critical": 0, "high": 1, "watch": 2}
const FAMILY_RANK := {"hot_seat": 0, "club": 1, "player": 2}
const PRESSURE_BANDS := ["on_the_brink", "under_pressure"]

static var _snapshot_key := ""
static var _snapshot_value: Dictionary = {}
static var _bands_key := ""
static var _bands_value: Dictionary = {}


static func clear_cache() -> void:
	_snapshot_key = ""
	_snapshot_value = {}
	_bands_key = ""
	_bands_value = {}


static func _cache_key(save: LeagueSave) -> String:
	return "%s|%s|%d|%d|%d" % [save.path, save.current_date(), save.season_index(),
		PLDatabase.write_stamp, PLDatabase.db_epoch]


static func _empty_bands() -> Dictionary:
	return {}


static func bands(save: LeagueSave) -> Dictionary:
	if save == null:
		return {}
	save.ensure_open()
	var key := _cache_key(save)
	if _bands_key == key:
		return _bands_value.duplicate(true)
	var ctx := WorldPulseLoad.base(save)
	var map := WorldPulseHotSeat.band_map(ctx)
	_bands_key = key
	_bands_value = map
	return map.duplicate(true)


static func band_of(save: LeagueSave, club_id: String) -> Dictionary:
	var map := bands(save)
	return (map.get(club_id, {}) as Dictionary).duplicate(true)


static func snapshot(save: LeagueSave) -> Dictionary:
	if save == null:
		return {"date": "", "season": 0, "bands": {}, "arcs": [],
			"interests": {"clubs": [], "set": {}}, "cap": CAP}
	save.ensure_open()
	var key := _cache_key(save)
	if _snapshot_key == key:
		return _snapshot_value.duplicate(true)
	var ctx := WorldPulseLoad.base(save)
	WorldPulseLoad.extend(save, ctx)
	var band_map := WorldPulseHotSeat.band_map(ctx)
	ctx["bands"] = band_map
	var candidates: Array = []
	candidates.append_array(WorldPulseHotSeat.arcs(ctx, band_map))
	candidates.append_array(WorldPulseClubs.arcs(ctx))
	candidates.append_array(WorldPulsePlayers.arcs(ctx))
	_rank(candidates)
	var arcs := _dedupe(candidates)
	var interests: Dictionary = ctx.get("interests", {"clubs": [], "set": {}})
	var data := {
		"date": str(ctx["date"]), "season": int(ctx["season"]),
		"bands": band_map, "arcs": arcs,
		"interests": {"clubs": (interests.get("clubs", []) as Array).duplicate(),
			"set": (interests.get("set", {}) as Dictionary).duplicate()},
		"cap": CAP,
	}
	_snapshot_key = key
	_snapshot_value = data
	return data.duplicate(true)


static func view(save: LeagueSave, lens: String = LENS_WORLD,
		category: String = CATEGORY_ALL) -> Dictionary:
	var lens_key := LENS_MY_TEAMS if lens == LENS_MY_TEAMS else LENS_WORLD
	var cat_key := category if CATEGORIES.has(category) else CATEGORY_ALL
	var data := snapshot(save)
	var interests: Dictionary = data.get("interests", {})
	var my_set: Dictionary = interests.get("set", {})
	var my_clubs: Array = interests.get("clubs", [])
	var lens_counts := {"world": (data.get("arcs", []) as Array).size(), "my_teams": 0}
	var category_counts := {"all": 0, "hot_seat": 0, "clubs": 0, "players": 0}
	var rows: Array = []
	for raw in data.get("arcs", []):
		var arc: Dictionary = raw
		var followed := _follows(arc, my_set)
		if followed:
			lens_counts["my_teams"] = int(lens_counts["my_teams"]) + 1
		if lens_key == LENS_MY_TEAMS and not followed:
			continue
		var cat := str(arc.get("category", ""))
		category_counts["all"] = int(category_counts["all"]) + 1
		if category_counts.has(cat):
			category_counts[cat] = int(category_counts[cat]) + 1
		if cat_key != CATEGORY_ALL and cat != cat_key:
			continue
		rows.append(_decorate(arc, lens_key, followed))
	var total := rows.size()
	var shown := rows.slice(0, mini(total, CAP))
	return {
		"date": str(data.get("date", "")), "season": int(data.get("season", 0)),
		"lens": lens_key, "category": cat_key, "arcs": shown, "total": total,
		"cap": CAP, "capped": total > CAP,
		"lens_total": int(lens_counts[lens_key]),
		"counts": {"lens": lens_counts, "category": category_counts},
		"my_clubs": my_clubs, "has_followed": not my_clubs.is_empty(),
	}


static func jobs_pressure(save: LeagueSave, limit: int = 8) -> Array:
	if save == null:
		return []
	var map := bands(save)
	var keys: Array = map.keys()
	keys.sort()
	var rows: Array = []
	for raw in keys:
		var info: Dictionary = map[raw]
		if not bool(info.get("seated", false)):
			continue
		var band := str(info.get("band", ""))
		if not PRESSURE_BANDS.has(band):
			continue
		rows.append({
			"club_id": str(info.get("club_id", "")),
			"club_name": str(info.get("club_name", "")),
			"manager_id": str(info.get("manager_id", "")),
			"manager_name": str(info.get("manager_name", "")),
			"position": int(info.get("position", 0)),
			"target": int(info.get("target", 0)),
			"band": band, "band_label": str(info.get("band_label", "")),
			"band_tone": str(info.get("band_tone", "gold")),
			"pressure": float(info.get("pressure", 0.0)),
		})
	rows.sort_custom(func(left, right):
		var a: Dictionary = left
		var b: Dictionary = right
		var ba := PRESSURE_BANDS.find(str(a.get("band", "")))
		var bb := PRESSURE_BANDS.find(str(b.get("band", "")))
		if ba != bb:
			return ba < bb
		if float(a.get("pressure", 0.0)) != float(b.get("pressure", 0.0)):
			return float(a.get("pressure", 0.0)) > float(b.get("pressure", 0.0))
		return str(a.get("club_id", "")) < str(b.get("club_id", "")))
	return rows.slice(0, mini(rows.size(), maxi(limit, 0)))


static func _follows(arc: Dictionary, my_set: Dictionary) -> bool:
	if my_set.is_empty():
		return false
	for raw in arc.get("club_ids", []):
		if my_set.has(str(raw)):
			return true
	return false


static func _rank(arcs: Array) -> void:
	arcs.sort_custom(func(left, right):
		var a: Dictionary = left
		var b: Dictionary = right
		var ua := int(URGENCY_RANK.get(str(a.get("urgency", "watch")), 2))
		var ub := int(URGENCY_RANK.get(str(b.get("urgency", "watch")), 2))
		if ua != ub:
			return ua < ub
		var fa := int(FAMILY_RANK.get(str(a.get("family", "player")), 2))
		var fb := int(FAMILY_RANK.get(str(b.get("family", "player")), 2))
		if fa != fb:
			return fa < fb
		var sa := int(a.get("severity_rank", 0))
		var sb := int(b.get("severity_rank", 0))
		if sa != sb:
			return sa > sb
		if str(a.get("club_id", "")) != str(b.get("club_id", "")):
			return str(a.get("club_id", "")) < str(b.get("club_id", ""))
		return str(a.get("arc_key", "")) < str(b.get("arc_key", "")))


static func _dedupe(arcs: Array) -> Array:
	var seen := {}
	var out: Array = []
	for raw in arcs:
		var arc: Dictionary = raw
		if (arc.get("beats", []) as Array).is_empty():
			continue
		var family := str(arc.get("family", ""))
		var entity := str(arc.get("player_id", "")) if family == "player" \
			else str(arc.get("club_id", ""))
		var key := "%s|%s" % [family, entity]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(arc)
	return out


static func _decorate(arc: Dictionary, lens: String, followed: bool) -> Dictionary:
	var out: Dictionary = arc.duplicate(true)
	out["followed"] = followed
	out["star"] = lens == LENS_WORLD and followed
	out["family_label"] = WorldPulseCopy.family_label(str(out.get("family", "")))
	out["badge"] = "%s · %s" % [str(out["family_label"]),
		str(out.get("severity_label", ""))]
	out["date_label"] = WorldPulseCopy.short_date(str(out.get("date", "")))
	var beats: Array = out.get("beats", [])
	for raw in beats:
		var beat: Dictionary = raw
		beat["date_label"] = WorldPulseCopy.short_date(str(beat.get("date", "")))
	return out
