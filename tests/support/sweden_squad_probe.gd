class_name TestSwedenSquadProbe
extends RefCounted


static func market_guard(on: bool) -> void:
	MarketConstraints.assert_on_breach = on


static func windows_reset() -> void:
	MarketWindows.reset()


static func boot_season(name: String, seed: int, competitions: Array,
		countries: Array):
	return LeagueSeasonBoot.create(name, "generated", "", seed, competitions, true,
		countries, false)


static func last_error() -> String:
	return LeagueSave.last_error


static func lineup_limited(pool: Array, competition_id: String, association: String,
		club_id: String) -> Array:
	return LineupSheetCap.limited(pool, competition_id, association, club_id)


static func sheet_breaches(competition_id: String, association: String, xi: Array,
		pool: Array, blocked: Dictionary, club_id: String) -> Array:
	return LineupSheetCap.sheet_breaches(competition_id, association, xi, pool, blocked, club_id)


static func lineup_cap(competition_id: String, association: String, club_id: String) -> int:
	return LineupSheetCap.cap_for(competition_id, association, club_id)


static func bench_rules_for(competition_id: String, round_id: String, leg: int,
		aggregate_level: bool, conditions: Dictionary, fixture: Dictionary) -> Dictionary:
	return MatchBenchRules.for_fixture(competition_id, round_id, leg, aggregate_level,
		conditions, fixture)


static func team_of(club_id: String) -> Dictionary:
	return TeamData.get_team(club_id)


static func named_bench(club_id: String, team: Dictionary, rules: Dictionary) -> Dictionary:
	return MatchBenchSheet.named_bench(club_id, team, rules)


static func listing_ids() -> Array:
	return ConstraintListing.ids()


static func lineup_breaches() -> Array:
	return ConstraintBreaches.breaches_for("lineup")
