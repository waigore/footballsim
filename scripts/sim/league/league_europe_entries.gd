class_name LeagueEuropeEntries
extends RefCounted


const META := "uefa_entries"
const ASSOCIATION_LEAGUE := {"ENG": "PL", "ESP": "LL", "GER": "BL", "ITA": "SA"}
const CUP_NAMES := {
	"FAC": "FA CUP", "EFLC": "LEAGUE CUP", "CDR": "COPA DEL REY",
	"DFBP": "DFB POKAL", "CI": "COPPA ITALIA",
}
const SOURCES := ["EPS", "UCL TITLE HOLDER", "UEL TITLE HOLDER", "LEAGUE PLACE",
	"CUP WINNER", "CASCADE FALLBACK", "CARRIED OVER", "STUB SLOT"]
const CUP_ONLY := ["LIE"]
const EXCLUDED := ["RUS"]


static func published(competition_id: String) -> bool:
	return not LeagueUefa.round_ids(competition_id).is_empty()


static func regenerate(season: LeagueSeason, played_index: int, cups: Dictionary) -> Dictionary:
	var out := {"ok": false, "carried": [], "entries": {}}
	if season == null or season.save == null or not season.save.ensure_open():
		return out
	if str(season.save.meta.get("uefa", "off")) != "on":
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
		var picks := _association_picks(iso, bound, played_index, cups)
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
		cups: Dictionary) -> Array:
	var picks: Array = []
	var taken := {}
	var places := _places(played_index, str(ASSOCIATION_LEAGUE.get(iso, "")))
	for cid in LeagueUefa.IDS:
		var competition_id := str(cid)
		var rows: Variant = bound.get(competition_id, {})
		if not (rows is Dictionary) or not (rows as Dictionary).has(iso):
			continue
		picks.append_array(_fill(iso, competition_id, (rows as Dictionary)[iso], places,
			cups, taken))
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
	for row in SeasonArchive.table(played_index, league):
		out.append(str(row["club_id"]))
	return out


static func _fill(iso: String, competition_id: String, rounds: Dictionary, places: Array,
		cups: Dictionary, taken: Dictionary = {}) -> Array:
	var picks: Array = []
	var league := str(ASSOCIATION_LEAGUE.get(iso, iso))
	for round_id in rounds.keys():
		var entry: Dictionary = rounds[round_id]
		var slots := int(entry.get("slots", 0))
		var source := str(entry.get("source", "base"))
		var kind := str(entry.get("slot_kind", "place"))
		for _slot in range(slots):
			var pick := _one(iso, str(round_id), source, kind, places, taken, league,
				competition_id, cups)
			if pick.is_empty():
				continue
			taken[str(pick["club"])] = true
			picks.append(pick)
	return picks


static func _one(iso: String, round_id: String, source: String, slot_kind: String,
		places: Array, taken: Dictionary, league: String, competition_id: String,
		cups: Dictionary = {}) -> Dictionary:
	if source == "eps":
		var holder := _best_unentered(iso, taken)
		if holder == "":
			return {}
		return {"comp": competition_id, "round": round_id, "club": holder,
			"source": "EPS", "kind": "eps"}
	if source == "th":
		var champion := _title_holder(iso, taken)
		if champion == "":
			return {}
		return {"comp": competition_id, "round": round_id, "club": champion,
			"source": _holder_label(champion, competition_id), "kind": "holder"}
	if slot_kind == "cup":
		var cup := _cup_of(competition_id, round_id)
		var winner := str(cups.get(cup, ""))
		if winner != "" and not taken.has(winner):
			return {"comp": competition_id, "round": round_id, "club": winner,
				"source": str(CUP_NAMES.get(cup, cup)) + " WINNER", "kind": "cup"}
	var club := _first(places, taken)
	var label := ""
	var kind := "place"
	if club == "":
		if iso in ASSOCIATION_LEAGUE:
			club = _carried(iso, taken)
			label = "CARRIED OVER"
			kind = "fallback"
		if club == "":
			return {}
	elif iso in ASSOCIATION_LEAGUE:
		label = "%s %s" % [league, ordinal(_place_index(places, club) + 1)]
		kind = "place"
	else:
		label = "STUB SLOT"
		kind = "place"
	if slot_kind == "cup":
		kind = "fallback"
		label = "CASCADE FALLBACK · " + label
	return {"comp": competition_id, "round": round_id, "club": club,
		"source": label, "kind": kind}


static func _cup_of(competition_id: String, round_id: String) -> String:
	for row in PLDatabase.rows(
			"SELECT slot_detail FROM uefa_access_rank WHERE competition_id = ? "
			+ "AND round_id = ? AND slot_kind = 'cup' LIMIT 1;", [competition_id, round_id]):
		return str(row["slot_detail"])
	return ""


static func _place_index(places: Array, club_id: String) -> int:
	var at := places.find(club_id)
	return maxi(at, 0)


static func _first(places: Array, taken: Dictionary) -> String:
	for club_id in places:
		if not taken.has(str(club_id)):
			return str(club_id)
	return ""


static func _best_unentered(iso: String, taken: Dictionary) -> String:
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE country = ? ORDER BY id;", [iso]):
		ids.append(str(row["id"]))
	ids.sort_custom(func(a: String, b: String) -> bool:
		return _strength(a) > _strength(b)
	)
	for club_id in ids:
		if taken.has(club_id):
			continue
		if _has_entry(club_id):
			continue
		return club_id
	return ""


static func _strength(club_id: String) -> float:
	var row := PLDatabase.row(
		"SELECT AVG(ovr) AS s FROM player WHERE club_id = ? AND squad = 'starter';", [club_id])
	return float(row.get("s", 0.0))


static func _has_entry(club_id: String) -> bool:
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM competition_member WHERE member_kind = 'club' AND member_id = ? "
		+ "AND role NOT LIKE 'drop:%' LIMIT 1;", [club_id])
	return not row.is_empty()


static func _title_holder(iso: String, taken: Dictionary) -> String:
	var row := PLDatabase.row(
		"SELECT winner_club_id, competition_id FROM uefa_honours WHERE winner_club_id <> '' "
		+ "ORDER BY season_index DESC, competition_id LIMIT 1;")
	var club_id := str(row.get("winner_club_id", ""))
	if club_id == "" or taken.has(club_id):
		return ""
	if club_id != "" and LeagueUefa.association_of(club_id) != iso:
		return ""
	return club_id


static func _holder_label(club_id: String, competition_id: String) -> String:
	if club_id == "":
		return ""
	var row := PLDatabase.row(
		"SELECT competition_id FROM uefa_honours WHERE winner_club_id = ? "
		+ "ORDER BY season_index DESC, competition_id LIMIT 1;", [club_id])
	var won := str(row.get("competition_id", ""))
	if won == "UCL":
		return "UCL TITLE HOLDER"
	if won == "UEL":
		return "UEL TITLE HOLDER"
	return competition_id + " TITLE HOLDER"


static func _carried(iso: String, taken: Dictionary) -> String:
	for row in PLDatabase.rows(
			"SELECT m.member_id FROM competition_member m WHERE m.member_kind = 'club' "
			+ "AND m.role NOT LIKE 'drop:%' AND m.competition_id IN ('UCL','UEL','UECL') "
			+ "AND m.member_id IN (SELECT id FROM club WHERE country = ?) "
			+ "ORDER BY m.competition_id, m.member_id;", [iso]):
		var club_id := str(row["member_id"])
		if taken.has(club_id):
			continue
		return club_id
	return ""


static func entrants(save: LeagueSave, competition_id: String) -> Array:
	var notes := _all_entries(save)
	var season_index := save.season_index() if save != null else 0
	var rounds := LeagueUefa.round_ids(competition_id)
	rounds.reverse()
	var clubs: Array = []
	for rid in rounds:
		clubs.append_array(LeagueUefa.entrants(competition_id, str(rid)))
	var out: Array = []
	for rid in rounds:
		var round_id := str(rid)
		for club_id in LeagueUefa.entrants(competition_id, round_id):
			var note: Dictionary = _note(notes, competition_id, club_id)
			var iso := LeagueUefa.association_of(club_id)
			var source := str(note.get("source", ""))
			if source == "":
				source = _fallback_source(save, notes, iso)
			out.append({"club": club_id, "name": LeagueUefa.club_name(club_id),
				"association": iso, "round": round_id,
				"badge": LeagueEurope.badge(round_id),
				"source": source, "kind": str(note.get("kind", "")),
				"band": LeagueUefaPots.band(save, competition_id, season_index,
					_competition_clubs(competition_id), club_id)})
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
	match place:
		1:
			return "1ST"
		2:
			return "2ND"
		3:
			return "3RD"
	return "%dTH" % place


static func _write(iso: String, picks: Array) -> void:
	var drop: Array = []
	for row in PLDatabase.rows(
			"SELECT competition_id, member_id FROM competition_member WHERE member_kind = 'club';"):
		var cid := str(row["competition_id"])
		if not LeagueUefa.is_continental(cid):
			continue
		if LeagueUefa.association_of(str(row["member_id"])) == iso:
			drop.append([cid, str(row["member_id"])])
	for pair in drop:
		PLDatabase.execute(
			"DELETE FROM competition_member WHERE competition_id = ? AND member_kind = 'club' "
			+ "AND member_id = ?;", [str((pair as Array)[0]), str((pair as Array)[1])])
	for pick in picks:
		PLDatabase.execute(
			"INSERT OR IGNORE INTO competition_member (competition_id, member_kind, member_id, role) "
			+ "VALUES (?, 'club', ?, ?);",
			[str(pick["comp"]), str(pick["club"]), str(pick["round"])])
