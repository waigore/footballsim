class_name NewsIngestMatch
extends RefCounted


const MATCH_TAGS := ["FINAL", "SEMI-FINAL", "SHOOTOUT", "EXTRA TIME", "LATE WINNER",
	"10-MAN WIN", "COMEBACK", "HAT-TRICK", "STREAK SNAPPED", "STREAK", "DERBY"]
const TROPHY_KINDS := ["cup_final", "title_swing", "relegation_swing", "continental_round",
	"cup_draw"]


static func qualify(season: Variant, fx: Dictionary, events: Array) -> String:
	var cid := str(fx.get("competition_id", ""))
	if cid == "" or CompetitionRules.kind(cid) == "friendly":
		return ""
	var stage := str(fx.get("stage", ""))
	var kind := CompetitionRules.kind(cid)
	if stage == "F" and (CompetitionRules.is_cup(cid) or kind == "continental"):
		return "cup_final"
	if kind == "continental" and stage != "" and stage != "LP":
		return "continental_round"
	var tag := str(MatchStorylines.story(fx, events).get("tag", ""))
	if tag == "NEW LEADERS":
		return "title_swing"
	if tag == "UPSET":
		return "upset"
	if _relegation(season, fx):
		return "relegation_swing"
	if _worthy(fx, tag):
		return "match_result"
	return ""


static func from_match(season: Variant, fx: Dictionary, events: Array) -> int:
	if NewsIngest.quiet or season == null or season.save == null or not NewsStore.available():
		return 0
	var fixture_id := str(fx.get("id", ""))
	if fixture_id == "":
		return 0
	var row := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])
	if row.is_empty() or str(row.get("status", "")) != "played":
		return 0
	var kind := qualify(season, row, events)
	if kind == "":
		return 0
	var date := str(row.get("kickoff", "")).substr(0, 10)
	var scorers := _scorers(fixture_id)
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.fixture(facts, row)
	facts["scorers"] = scorers
	facts["shots"] = []
	NewsIngestFacts.seal(facts, "competitions", kind, date)
	var visual := "trophy" if TROPHY_KINDS.has(kind) else "match"
	var id := NewsStore.ingest({"category": "competitions", "kind": kind, "date": date,
		"dedupe": "match|" + fixture_id, "facts": facts, "ref_kind": "fixture",
		"ref_id": fixture_id, "visual_kind": visual,
		"season_index": season.save.season_index()}, season.save)
	NewsIngestMilestones.from_match(season, row, scorers, date)
	return id


static func from_fast_match(season: Variant, fixture: Dictionary) -> int:
	if NewsIngest.quiet or season == null or season.save == null or not NewsStore.available():
		return 0
	var fixture_id := str(fixture.get("id", ""))
	if fixture_id == "":
		return 0
	var row := fixture.duplicate(true)
	var db := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])
	if not db.is_empty():
		row = db
	row["status"] = "played"
	row["summary_only"] = 1
	var kind := qualify(season, row, [])
	if kind == "":
		return 0
	var date := str(row.get("kickoff", "")).substr(0, 10)
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.fixture(facts, row)
	facts["scorers"] = []
	facts["shots"] = []
	NewsIngestFacts.seal(facts, "competitions", kind, date)
	var visual := "trophy" if TROPHY_KINDS.has(kind) else "match"
	return NewsStore.ingest({"category": "competitions", "kind": kind, "date": date,
		"dedupe": "match|" + fixture_id, "facts": facts, "ref_kind": "fixture",
		"ref_id": fixture_id, "visual_kind": visual,
		"season_index": season.save.season_index()}, season.save)


static func from_cup_draw(season: Variant, competition_id: String, round_id: String) -> int:
	if NewsIngest.quiet or season == null or season.save == null or not NewsStore.available():
		return 0
	if competition_id == "" or round_id == "":
		return 0
	var date: String = str(season.save.current_date())
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.competition(facts, competition_id)
	facts["stage"] = round_id
	facts["stage_name"] = CompetitionRules.badge(round_id)
	NewsIngestFacts.seal(facts, "competitions", "cup_draw", date)
	return NewsStore.ingest({"category": "competitions", "kind": "cup_draw", "date": date,
		"dedupe": "cup_draw|%s|%s" % [competition_id, round_id], "facts": facts,
		"ref_kind": "competition", "ref_id": competition_id, "visual_kind": "trophy",
		"season_index": season.save.season_index()}, season.save)


static func _worthy(fx: Dictionary, tag: String) -> bool:
	if int(fx.get("watched", 0)) == 1:
		return true
	if MatchStorylines.is_derby(str(fx.get("home_club_id", "")),
			str(fx.get("away_club_id", ""))):
		return true
	if absi(int(fx.get("home_goals", 0)) - int(fx.get("away_goals", 0))) >= 4:
		return true
	return MATCH_TAGS.has(tag)


static func _relegation(season: Variant, fx: Dictionary) -> bool:
	var cid := str(fx.get("competition_id", ""))
	if CompetitionRules.kind(cid) != "league" or not PLDatabase.table_exists("league_table"):
		return false
	var rules := CompetitionRules.rules(cid)
	if season != null and season.save != null:
		rules = season.save.rules_for(cid)
	var down := maxi(int(rules.get("relegation_places", 0)),
		int(rules.get("floor_places", 0)))
	if down <= 0:
		return false
	var sql := "SELECT t.club_id AS club_id FROM league_table t JOIN club c ON c.id = t.club_id "
	sql += "WHERE t.competition_id = ? ORDER BY " + LeagueStandings.order_sql(cid) + ";"
	var rows := PLDatabase.rows(sql, [cid])
	if rows.size() <= down:
		return false
	var bottom := {}
	for i in range(rows.size() - down, rows.size()):
		bottom[str(rows[i].get("club_id", ""))] = true
	return bottom.has(str(fx.get("home_club_id", ""))) \
		or bottom.has(str(fx.get("away_club_id", "")))


static func _scorers(fixture_id: String) -> Array:
	var rows := PLDatabase.rows(
		"SELECT e.player_id AS player_id, COALESCE(p.name, '') AS player_name, "
		+ "e.club_id AS club_id, COALESCE(c.name, '') AS club_name, e.minute AS minute, "
		+ "e.penalty AS penalty, e.own_goal AS own_goal FROM match_event e "
		+ "LEFT JOIN player p ON p.id = e.player_id LEFT JOIN club c ON c.id = e.club_id "
		+ "WHERE e.fixture_id = ? AND e.kind = 'goal' ORDER BY e.minute, e.id;", [fixture_id])
	var out: Array = []
	for row in rows:
		out.append({
			"player_id": str(row.get("player_id", "")),
			"player_name": str(row.get("player_name", "")),
			"club_id": str(row.get("club_id", "")),
			"club_name": str(row.get("club_name", "")),
			"minute": int(row.get("minute", 0)),
			"penalty": int(row.get("penalty", 0)) != 0,
			"own_goal": int(row.get("own_goal", 0)) != 0,
		})
	return out
