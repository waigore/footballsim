class_name LeagueSeasonReport
extends "res://scripts/sim/league/league_season_interest.gd"


const SUMMARY_CATCHUP := "CATCH-UP · SUMMARY"
const SUMMARY_FAST := "%s · FAST SIM"


static func create(name: String, calendar_mode: String, _advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonReport:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.create(name, calendar_mode, _advance_mode, seed, competitions, cups,
		cup_countries, uefa, conmebol, season_start) as LeagueSeasonReport


static func open(slug: String) -> LeagueSeasonReport:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.open(slug) as LeagueSeasonReport


static func engine_finished(engine: MatchEngine) -> void:
	if active != null:
		(active as LeagueSeasonReport).record_engine(engine)


func report(fixture_id: String) -> Dictionary:
	if record == null or fixture_id == "":
		return {}
	var fx := record.fixtures.one(fixture_id)
	if fx.is_empty():
		return {}
	var out := {
		"fixture": fx, "score": [int(fx["home_goals"]), int(fx["away_goals"])],
		"events": record.report.events(fixture_id), "highlights": record.report.clips.list(fixture_id),
		"played": str(fx["status"]) == "played",
	}
	if int(fx.get("summary_only", 0)) == 1:
		out["summary_only"] = true
		out["summary_caption"] = summary_caption(str(fx.get("competition_id", "")))
	return out


func summary_caption(competition_id: String) -> String:
	if save != null and save.is_fast(competition_id):
		var short := PLRepository.shared().competition_name(competition_id).to_upper()
		return SUMMARY_FAST % short
	return SUMMARY_CATCHUP


func goal_clip(fixture_id: String, goal_index: int) -> Dictionary:
	if record == null or fixture_id == "":
		return {}
	return LeagueHighlights.pack(record.report.clips, fixture_id, goal_index)


func start_watch(fixture_id: String) -> Dictionary:
	return LeagueSeasonWatch.start(self, fixture_id)


func cancel_watch() -> void:
	LeagueSeasonWatch.cancel(self)


func capture_goal(pack: Dictionary) -> void:
	LeagueSeasonWatch.capture(self, pack)


func record_engine(engine: MatchEngine) -> void:
	LeagueSeasonWatch.record_engine(self, engine)
