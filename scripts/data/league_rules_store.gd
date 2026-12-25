class_name LeagueRulesStore
extends RefCounted


const CREATE_SQL := (
	"CREATE TABLE IF NOT EXISTS league_rules (competition_id TEXT PRIMARY KEY, "
	+ "win_points INTEGER NOT NULL, draw_points INTEGER NOT NULL, "
	+ "relegation_places INTEGER NOT NULL, ucl_places INTEGER NOT NULL, "
	+ "uel_places INTEGER NOT NULL, uecl_places INTEGER NOT NULL, "
	+ "matchdays INTEGER NOT NULL, season_start TEXT NOT NULL, season_end TEXT NOT NULL, "
	+ "weekend_bias REAL NOT NULL, midweek_matchdays INTEGER NOT NULL, "
	+ "calendar_mode TEXT NOT NULL, "
	+ "clubs INTEGER NOT NULL DEFAULT 20, promotion_places INTEGER NOT NULL DEFAULT 0, "
	+ "promotion_playoff_places INTEGER NOT NULL DEFAULT 0, "
	+ "relegation_playoff_places INTEGER NOT NULL DEFAULT 0, "
	+ "promotion_skip_gap INTEGER NOT NULL DEFAULT 0, "
	+ "playout_places INTEGER NOT NULL DEFAULT 0, "
	+ "europe_playoff_places INTEGER NOT NULL DEFAULT 0, "
	+ "floor_places INTEGER NOT NULL DEFAULT 0, "
	+ "period_rounds TEXT NOT NULL DEFAULT '', "
	+ "wins_before_gd INTEGER NOT NULL DEFAULT 0, "
	+ "groups INTEGER NOT NULL DEFAULT 1, "
	+ "permanence_places INTEGER NOT NULL DEFAULT 0, "
	+ "playoff_format TEXT NOT NULL DEFAULT '', "
	+ "afc TEXT NOT NULL DEFAULT '');"
)

const UPSERT_SQL := (
	"INSERT INTO league_rules (competition_id, win_points, draw_points, relegation_places, "
	+ "ucl_places, uel_places, uecl_places, matchdays, season_start, season_end, weekend_bias, "
	+ "midweek_matchdays, calendar_mode, clubs, promotion_places, "
	+ "promotion_playoff_places, relegation_playoff_places, promotion_skip_gap, playout_places, "
	+ "europe_playoff_places, floor_places, period_rounds, playoff_format, wins_before_gd, "
	+ "groups, permanence_places, afc) "
	+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) "
	+ "ON CONFLICT(competition_id) DO UPDATE SET win_points = excluded.win_points, "
	+ "draw_points = excluded.draw_points, relegation_places = excluded.relegation_places, "
	+ "ucl_places = excluded.ucl_places, uel_places = excluded.uel_places, "
	+ "uecl_places = excluded.uecl_places, matchdays = excluded.matchdays, "
	+ "season_start = excluded.season_start, season_end = excluded.season_end, "
	+ "weekend_bias = excluded.weekend_bias, midweek_matchdays = excluded.midweek_matchdays, "
	+ "calendar_mode = excluded.calendar_mode, "
	+ "clubs = excluded.clubs, promotion_places = excluded.promotion_places, "
	+ "promotion_playoff_places = excluded.promotion_playoff_places, "
	+ "relegation_playoff_places = excluded.relegation_playoff_places, "
	+ "promotion_skip_gap = excluded.promotion_skip_gap, "
	+ "playout_places = excluded.playout_places, "
	+ "europe_playoff_places = excluded.europe_playoff_places, "
	+ "floor_places = excluded.floor_places, "
	+ "period_rounds = excluded.period_rounds, "
	+ "wins_before_gd = excluded.wins_before_gd, "
	+ "groups = excluded.groups, "
	+ "permanence_places = excluded.permanence_places, "
	+ "playoff_format = excluded.playoff_format, "
	+ "afc = excluded.afc;"
)


const LINK_COLUMNS := [
	"clubs", "promotion_places", "promotion_playoff_places", "relegation_playoff_places",
	"promotion_skip_gap", "playout_places", "europe_playoff_places", "floor_places",
	"wins_before_gd", "groups", "permanence_places",
]


const TEXT_COLUMNS := ["playoff_format", "period_rounds", "afc"]

const COLUMNS := [
	"win_points", "draw_points", "relegation_places", "ucl_places", "uel_places",
	"uecl_places", "matchdays", "season_start", "season_end", "weekend_bias",
	"midweek_matchdays", "calendar_mode", "clubs", "promotion_places",
	"promotion_playoff_places", "relegation_playoff_places", "promotion_skip_gap",
	"playout_places", "europe_playoff_places", "floor_places", "period_rounds", "playoff_format",
	"wins_before_gd", "groups", "permanence_places",
]


static func read(competition_id: String = "") -> Dictionary:
	var row := {}
	if competition_id == "":
		row = PLDatabase.row("SELECT * FROM league_rules ORDER BY rowid LIMIT 1;")
	else:
		row = PLDatabase.row("SELECT * FROM league_rules WHERE competition_id = ?;", [competition_id])
	if row.is_empty() and competition_id != "" \
			and not shipped(competition_id):
		var custom := declared(competition_id)
		custom["competition_id"] = competition_id
		custom["calendar_mode"] = "generated"
		return normalize(custom)
	if row.is_empty():
		return LeagueRulesTemplates.defaults(
			"generated", "", competition_id if competition_id != "" else "PL")
	return normalize(row)


static func shipped(competition_id: String) -> bool:
	return LeagueRulesTemplates.TEMPLATES.has(competition_id) \
		or LeagueRulesTemplates.template(competition_id) != LeagueRulesTemplates.DEFAULTS


static func declared(competition_id: String) -> Dictionary:
	if competition_id == "" or shipped(competition_id):
		return LeagueRulesTemplates.template(competition_id)
	var out: Dictionary = LeagueRulesTemplates.DEFAULTS.duplicate(true)
	var stored := CompetitionRules.rules(competition_id)
	for key in stored.keys():
		out[key] = stored[key]
	return out


static func read_all() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT * FROM league_rules ORDER BY rowid;"):
		var cid := str(row.get("competition_id", "PL"))
		out[cid] = normalize(row)
	return out


static func normalize(raw: Dictionary) -> Dictionary:
	var out: Dictionary = LeagueRulesTemplates.DEFAULTS.duplicate(true)
	var competition_id := str(raw.get("competition_id", ""))
	if competition_id != "":
		var template := declared(competition_id)
		for key in template.keys():
			if not out.has(key):
				out[key] = template[key]
	var raw_afc: Variant = raw.get("afc", null)
	if raw_afc is Dictionary:
		out["afc"] = (raw_afc as Dictionary).duplicate(true)
	elif raw_afc is String and str(raw_afc) != "":
		var parsed: Variant = JSON.parse_string(str(raw_afc))
		if parsed is Dictionary:
			out["afc"] = parsed
	out["period_rounds"] = str(out.get("period_rounds", ""))
	out["europe_playoff_places"] = int(out.get("europe_playoff_places", 0))
	out["floor_places"] = int(out.get("floor_places", 0))
	for key in ["win_points", "draw_points", "relegation_places", "ucl_places",
			"uel_places", "uecl_places", "matchdays", "midweek_matchdays", "clubs",
			"promotion_places", "promotion_playoff_places", "relegation_playoff_places",
			"promotion_skip_gap", "playout_places", "europe_playoff_places", "floor_places",
			"wins_before_gd", "groups", "permanence_places"]:
		out[key] = int(raw.get(key, out.get(key, 1 if key == "groups" else 0)))
	if int(out.get("groups", 1)) < 1:
		out["groups"] = 1
	for key in ["season_start", "season_end", "calendar_mode", "playoff_format",
			"period_rounds"]:
		if raw.has(key):
			out[key] = str(raw[key])
	if raw.has("weekend_bias"):
		out["weekend_bias"] = float(raw["weekend_bias"])
	return out


static func write(competition_id: String, rules: Dictionary) -> bool:
	var r := normalize(rules)
	var bindings: Array = [competition_id]
	for key in COLUMNS:
		bindings.append(r[key])
	var afc: Variant = r.get("afc", null)
	bindings.append(JSON.stringify(afc) if afc is Dictionary else "")
	return PLDatabase.execute(UPSERT_SQL, bindings)


