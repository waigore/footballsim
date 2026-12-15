class_name CompetitionProjectionConmebol
extends RefCounted


const IDS := ["LIB", "SUD", "REC"]
const STATUTE := {
	"BRA": {"LIB": 7, "SUD": 6},
	"ARG": {"LIB": 6, "SUD": 6},
}
const SOURCES := ["BSA", "APD"]


static func runs(season: LeagueSeason) -> bool:
	return season != null and season.save != null \
		and str(season.save.meta.get("conmebol", "off")) == "on"


static func tables(season: LeagueSeason) -> Dictionary:
	var out: Dictionary = {}
	for cid in SOURCES:
		var rows: Array = []
		if season != null and season.save != null and season.save.actives.has(str(cid)):
			rows = CompetitionProjectionTables.table(season, str(cid))
		out[str(cid)] = rows
	return out


static func field(season: LeagueSeason, competition_id: String, overrides: Dictionary = {}) -> Array:
	if not runs(season):
		return []
	if competition_id == "REC":
		return _recopa(season)
	var first := LeagueConmebol.first_round(competition_id)
	if first == "":
		return []
	var need := LeagueCup.entrants(competition_id, first).size()
	if need == 0:
		return []
	var by_comp := tables(season)
	overrides.erase("club_id")
	var taken: Array = []
	var out: Array = []
	for cid in SOURCES:
		var rows: Variant = by_comp.get(str(cid), [])
		if not (rows is Array):
			continue
		var at := 0
		for row in rows:
			at += 1
			if out.size() >= need:
				break
			var source_club := str((row as Dictionary).get("club_id", ""))
			if taken.has(source_club):
				continue
			taken.append(source_club)
			out.append(_row(competition_id, first, source_club, "%s %s" % [
				str(cid), ordinal(int((row as Dictionary).get("position", at)))]))
	for carried in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, first]):
		if out.size() >= need:
			break
		var carried_club := str(carried["member_id"])
		if taken.has(carried_club):
			continue
		taken.append(carried_club)
		out.append(_row(competition_id, first, carried_club, "CARRIED OVER"))
	return out


static func _recopa(season: LeagueSeason) -> Array:
	var out: Array = []
	for cid in ["LIB", "SUD"]:
		var winner := LeagueCupState.winner(str(cid))
		if winner == "" or has_club(out, winner):
			continue
		var first := LeagueConmebol.first_round("REC")
		out.append(_row("REC", first, winner, "%s WINNER" % str(cid)))
	return out


static func _row(competition_id: String, round_id: String, club: String,
		reason: String) -> Dictionary:
	return {
		"club_id": club,
		"competition": competition_id,
		"round": round_id,
		"round_label": LeagueEurope.badge(round_id),
		"reason": reason,
		"provisional": false,
	}


static func has_club(rows: Array, club: String) -> bool:
	for row in rows:
		if str((row as Dictionary).get("club_id", "")) == club:
			return true
	return false


static func entries(season: LeagueSeason, overrides: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {}
	for cid in IDS:
		var rows := field(season, str(cid), overrides)
		if rows.is_empty():
			continue
		var by_club: Dictionary = {}
		for row in rows:
			by_club[str((row as Dictionary)["club_id"])] = row
		out[str(cid)] = by_club
	return out


static func statute_text(iso: String, competition_id: String) -> String:
	var row: Variant = STATUTE.get(iso, {})
	if not (row is Dictionary):
		return ""
	var slots := int((row as Dictionary).get(competition_id, 0))
	if slots <= 0:
		return ""
	return "%s · %d %s SLOTS IN THE 2026 STATUTE" % [iso, slots, competition_id]


static func notes(season: LeagueSeason, competition_id: String) -> Array:
	var out: Array = []
	var iso := "BSA" if competition_id == "BSA" or competition_id == "BSB" else "APD"
	var other := "APD" if iso == "BSA" else "BSA"
	out.append(statute_text(iso, "LIB"))
	out.append(statute_text(iso, "SUD"))
	out.append("THE %s STARTS FROM THE %s AND %s TABLES" % ["CONTINENTAL FIELD", "BSA", "APD"])
	if not runs(season):
		out.append("CONMEBOL OFF IN THIS SAVE")
	if competition_id == "BSA" or competition_id == other:
		out.append("RECOPA IS THE LIB WINNER VERSUS THE SUD WINNER")
	return out.filter(func(text: String) -> bool:
		return text != ""
	)


static func ordinal(place: int) -> String:
	return LeagueEuropePicks.ordinal(place)
