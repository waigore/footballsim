class_name LeagueEuropeEntries
extends RefCounted


const META := "uefa_entries"
const ASSOCIATION_LEAGUE := LeagueEuropePicks.ASSOCIATION_LEAGUE
const EXCLUDED := LeagueUefaAccess.EXCLUDED
const REBUILT_CAPTION := "TITLE HOLDER ALREADY QUALIFIED · PATH REBUILT"


static func published(competition_id: String) -> bool:
	return not LeagueUefa.round_ids(competition_id).is_empty()


static func regenerate(season: LeagueSeason, played_index: int, cups: Dictionary) -> Dictionary:
	var out := {"ok": false, "carried": [], "entries": {}}
	if season == null or season.save == null or not season.save.ensure_open():
		return out
	if LeagueUefa.active_ids(season.save).is_empty():
		return out
	if not published("UCL"):
		return out
	var effective := played_index + 1
	LeagueUefaAccess.bootstrap(season.save, effective)
	LeagueUefaAccess.bootstrap(season.save, effective + 1)
	var bound := LeagueUefaAccess.binding(season.save, effective)
	if bound.is_empty():
		return out
	var entries: Dictionary = {}
	var carried: Array = []
	for iso in _associations(bound):
		if EXCLUDED.has(iso):
			continue
		var picks := _association_picks(iso, bound, played_index, cups,
			not season.save.is_world() or not ASSOCIATION_LEAGUE.has(iso))
		if picks.is_empty():
			var places := _places(played_index, str(ASSOCIATION_LEAGUE.get(iso, "")))
			if places.is_empty():
				carried.append(iso)
			continue
		_write(iso, picks)
		for pick in picks:
			var target := str((pick as Dictionary).get("comp", ""))
			var rows: Dictionary = entries.get(target, {})
			rows[str(pick["club"])] = {"round": str(pick["round"]),
				"source": str(pick["source"]), "kind": str(pick["kind"]),
				"association": iso}
			entries[target] = rows
	out["ok"] = true
	out["carried"] = carried
	out["entries"] = entries
	season.save.put_meta(META, JSON.stringify({"season": played_index,
		"effective": effective, "carried": carried, "entries": entries}))
	season.save.reload()
	return out


static func _association_picks(iso: String, bound: Dictionary, played_index: int,
		cups: Dictionary, allow_carried: bool = true) -> Array:
	var picks: Array = []
	var taken := {}
	var places := _places(played_index, str(ASSOCIATION_LEAGUE.get(iso, "")))
	for cid in LeagueUefa.IDS:
		var competition_id := str(cid)
		var rows: Variant = bound.get(competition_id, {})
		if not (rows is Dictionary) or not (rows as Dictionary).has(iso):
			continue
		picks.append_array(_fill(iso, competition_id, (rows as Dictionary)[iso], places,
			cups, taken, allow_carried))
	return picks


static func reading(save: LeagueSave, competition_id: String) -> Dictionary:
	return _all_entries(save).get(competition_id, {})


static func carried(save: LeagueSave) -> Array:
	var parsed := _parsed(save)
	var list: Variant = parsed.get("carried", [])
	return list if list is Array else []


static func sources(save: LeagueSave, competition_id: String) -> Array:
	var rows := reading(save, competition_id)
	var out: Array = []
	for key in rows:
		var source := str((rows[key] as Dictionary).get("source", ""))
		if source != "" and not out.has(source):
			out.append(source)
	return out


static func summary(save: LeagueSave, competition_id: String) -> String:
	if save == null:
		return "SEASON ONE ENTRY LIST"
	var rows := reading(save, competition_id)
	if rows.is_empty():
		return "SEASON ONE ENTRY LIST"
	var places := 0
	var cups := 0
	var eps := 0
	var holders := 0
	for key in rows:
		var row: Dictionary = rows[key]
		var source := str(row.get("source", ""))
		if source == "EPS":
			eps += 1
		elif source.ends_with("TITLE HOLDER"):
			holders += 1
		elif str(row.get("kind", "")) == "cup":
			cups += 1
		else:
			places += 1
	var parts: Array = []
	if places > 0:
		parts.append("%d FROM PLACES" % places)
	if cups > 0:
		parts.append("%d CUP WINNER%s" % [cups, "" if cups == 1 else "S"])
	if eps > 0:
		parts.append("%d EPS" % eps)
	if holders > 0:
		parts.append("%d TITLE HOLDER%s" % [holders, "" if holders == 1 else "S"])
	var carried_count := 0
	var moving: Array = carried(save)
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club';", [competition_id]):
		if moving.has(LeagueUefa.association_of(str(row["member_id"]))):
			carried_count += 1
	if carried_count > 0:
		parts.append("%d CARRIED OVER" % carried_count)
	return " · ".join(PackedStringArray(parts))


static func caption(save: LeagueSave, competition_id: String, rows: Array = []) -> String:
	if save == null or competition_id != "UCL":
		return ""
	var list: Array = rows
	if list.is_empty():
		list = entrants(save, competition_id)
	var holders := title_holders(save)
	if list.is_empty() or holders.is_empty():
		return ""
	var listed := {}
	for row in list:
		listed[str((row as Dictionary).get("club", ""))] = str((row as Dictionary).get("source", ""))
	var rebuilt := false
	for club_id in holders:
		if not listed.has(club_id):
			continue
		if str(listed[club_id]).ends_with("TITLE HOLDER"):
			return ""
		rebuilt = true
	return REBUILT_CAPTION if rebuilt else ""


static func title_holders(save: LeagueSave) -> Array:
	var out: Array = []
	if save == null or not save.ensure_open():
		return out
	var seasons: Array = []
	var at := save.season_index() - 1
	while at >= -5:
		seasons.append(at)
		at -= 1
	var by_season: Dictionary = {}
	for row in PLDatabase.select_in(
			"SELECT season_index, winner_club_id FROM uefa_honours WHERE", "season_index",
			seasons, " AND competition_id IN ('UCL', 'UEL') AND winner_club_id <> '' "
			+ "ORDER BY competition_id;"):
		var index := int(row["season_index"])
		var bucket: Array = by_season.get(index, [])
		bucket.append(str(row["winner_club_id"]))
		by_season[index] = bucket
	for season in seasons:
		for club_id in (by_season.get(season, []) as Array):
			out.append(str(club_id))
		if not out.is_empty():
			break
	return out


static func _parsed(save: LeagueSave) -> Dictionary:
	if save == null:
		return {}
	var parsed: Variant = JSON.parse_string(str(save.meta.get(META, "{}")))
	return parsed if parsed is Dictionary else {}


static func _all_entries(save: LeagueSave) -> Dictionary:
	var rows: Variant = _parsed(save).get("entries", {})
	return rows if rows is Dictionary else {}


static func _associations(bound: Dictionary) -> Array:
	var out: Array = []
	for cid in LeagueUefa.IDS:
		var rows: Variant = bound.get(str(cid), {})
		if not (rows is Dictionary):
			continue
		for iso in (rows as Dictionary).keys():
			if not out.has(str(iso)):
				out.append(str(iso))
	return out


static func _places(played_index: int, league: String) -> Array:
	var out: Array = []
	if league == "":
		return out
	var rows: Array = LeagueEuropeCalendar.archived(league) \
		if LeagueEuropeCalendar.calendar(league) else SeasonArchive.table(played_index, league)
	for row in rows:
		out.append(str(row["club_id"]))
	return out


static func _fill(iso: String, competition_id: String, rounds: Dictionary, places: Array,
		cups: Dictionary, taken: Dictionary = {}, allow_carried: bool = true) -> Array:
	return LeagueEuropePicks.fill(iso, competition_id, rounds, places, cups, taken,
		allow_carried)


static func entrants(save: LeagueSave, competition_id: String) -> Array:
	var notes := _all_entries(save)
	var season_index := save.season_index() if save != null else 0
	var rounds := LeagueUefa.round_ids(competition_id)
	rounds.reverse()
	var members := LeagueMembership.members_by_role(competition_id)
	var listed: Array = []
	var club_ids: Array = []
	for rid in rounds:
		var round_id := str(rid)
		for raw in (members.get(round_id, []) as Array):
			var club_id := str(raw)
			listed.append({"round": round_id, "club": club_id})
			club_ids.append(club_id)
	var banded: Array = _competition_clubs(competition_id)
	var batch_ids: Array = club_ids.duplicate()
	batch_ids.append_array(banded)
	var names := PLRepository.shared().club_names_by_ids(batch_ids)
	var countries := PLRepository.shared().club_countries_by_ids(batch_ids)
	var bands := LeagueUefaPots.bands(save, competition_id, season_index, banded)
	var out: Array = []
	for raw in listed:
		var entry: Dictionary = raw
		var club_id := str(entry["club"])
		var round_id := str(entry["round"])
		var note: Dictionary = _note(notes, competition_id, club_id)
		var iso := str(countries.get(club_id, ""))
		var club_name := str(names.get(club_id, ""))
		if club_name == "":
			club_name = club_id
		var source := str(note.get("source", ""))
		if source == "":
			source = _fallback_source(save, notes, iso)
		out.append({"club": club_id, "name": club_name,
			"association": iso, "round": round_id,
			"badge": LeagueEurope.badge(round_id),
			"source": source, "kind": str(note.get("kind", "")),
			"band": int(bands.get(club_id, LeagueUefaPots.POTS))})
	return out


static func _note(notes: Dictionary, competition_id: String, club_id: String) -> Dictionary:
	var comp: Variant = notes.get(competition_id, {})
	if not (comp is Dictionary):
		return {}
	var row: Variant = (comp as Dictionary).get(club_id, {})
	return row if row is Dictionary else {}


static func _fallback_source(save: LeagueSave, notes: Dictionary, iso: String) -> String:
	if save == null or notes.is_empty():
		return "SEASON ONE LIST"
	if carried(save).has(iso):
		return "CARRIED OVER"
	return "STUB SLOT"


static func _competition_clubs(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id FROM league_table WHERE competition_id = ? "
			+ "UNION SELECT DISTINCT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' ORDER BY 1;", [competition_id, competition_id]):
		out.append(str(row["club_id"]))
	return out


static func ordinal(place: int) -> String:
	return LeagueEuropePicks.ordinal(place)


static func _write(iso: String, picks: Array) -> void:
	var drop: Array = []
	for row in PLDatabase.rows(
			"SELECT competition_id, member_id FROM competition_member WHERE member_kind = 'club';"):
		var cid := str(row["competition_id"])
		if not LeagueUefa.is_continental(cid):
			continue
		if LeagueUefa.association_of(str(row["member_id"])) == iso:
			drop.append([cid, str(row["member_id"])])
	LeagueMembership.clear_members(drop)
	var entries: Array = []
	for pick in picks:
		entries.append([str(pick["comp"]), str(pick["club"]), str(pick["round"])])
	LeagueMembership.add_roles(entries, false)
