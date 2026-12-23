class_name CompetitionProjectionConmebol
extends RefCounted


const IDS := ["LIB", "SUD", "REC"]
const STATUTE := {
	"BRA": {"LIB": 7, "SUD": 6},
	"ARG": {"LIB": 6, "SUD": 6},
	"BOL": {"LIB": 4, "SUD": 4},
	"CHI": {"LIB": 4, "SUD": 4},
	"COL": {"LIB": 4, "SUD": 4},
	"ECU": {"LIB": 4, "SUD": 4},
	"PAR": {"LIB": 4, "SUD": 4},
	"PER": {"LIB": 4, "SUD": 4},
	"URU": {"LIB": 4, "SUD": 4},
	"VEN": {"LIB": 4, "SUD": 4},
}


static func runs(season: LeagueSeason) -> bool:
	return season != null and season.save != null \
		and str(season.save.meta.get("conmebol", "off")) == "on"


static func tables(season: LeagueSeason) -> Dictionary:
	var out: Dictionary = {}
	if season == null or season.save == null:
		return out
	for iso in LeagueConmebolEntries.ASSOCIATIONS:
		var code := str(iso)
		var league_id := LeagueConmebolEntries.top_flight_for(season.save, code)
		if league_id == "":
			continue
		var rows := CompetitionProjectionTables.table(season, league_id)
		if not rows.is_empty():
			out[code] = {"league_id": league_id, "rows": rows}
	return out


static func field(season: LeagueSeason, competition_id: String, overrides: Dictionary = {}) -> Array:
	if not runs(season):
		return []
	return _field_of(LeagueConmebolEntries.plan(season, tables(season), overrides), competition_id)


static func _field_of(planned: Dictionary, competition_id: String) -> Array:
	var by_round: Variant = planned.get(competition_id, {})
	if not (by_round is Dictionary):
		return []
	var rounds := LeagueConmebolEntries.LIB_ROUNDS if competition_id == "LIB" \
		else (LeagueConmebolEntries.SUD_ROUNDS if competition_id == "SUD" else ["F"])
	var out: Array = []
	for round_id in rounds:
		var rows: Variant = (by_round as Dictionary).get(str(round_id), [])
		if rows is Array:
			out.append_array(rows as Array)
	return out


static func has_club(rows: Array, club: String) -> bool:
	for row in rows:
		if str((row as Dictionary).get("club_id", "")) == club:
			return true
	return false


static func entries(season: LeagueSeason, overrides: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {}
	if not runs(season):
		return out
	var planned := LeagueConmebolEntries.plan(season, tables(season), overrides)
	for cid in IDS:
		var rows := _field_of(planned, str(cid))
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
	var iso := _iso_for_competition(competition_id)
	if iso != "":
		out.append(statute_text(iso, "LIB"))
		out.append(statute_text(iso, "SUD"))
	out.append("THE CONTINENTAL FIELD REBUILDS FROM ACTIVE SOUTH AMERICAN TABLES AND CUPS")
	if not runs(season):
		out.append("CONMEBOL OFF IN THIS SAVE")
	out.append("RECOPA IS THE LIB WINNER VERSUS THE SUD WINNER")
	return out.filter(func(text: String) -> bool:
		return text != ""
	)


static func _iso_for_competition(competition_id: String) -> String:
	var country := LeagueTiers.country_of(competition_id)
	for iso in LeagueConmebolEntries.ASSOCIATION_NAMES.keys():
		if str(LeagueConmebolEntries.ASSOCIATION_NAMES[iso]) == country:
			return str(iso)
	return ""


static func ordinal(place: int) -> String:
	return LeagueEuropePicks.ordinal(place)
