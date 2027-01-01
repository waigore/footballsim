class_name TestSwedenMint
extends RefCounted


static func create(name: String, seed: int, competitions: Array, cups: bool = false,
		countries: Array = [], uefa: bool = false) -> LeagueSeasonReport:
	return LeagueSeason.create(name, "generated", "fixture_days", seed, competitions, cups,
		countries, uefa)


static func settle_build(season) -> Dictionary:
	return SeasonSettle.build(season)


static func settle_apply(season) -> Dictionary:
	return SeasonSettle.apply(season)


static func rollover_fixture(name: String, seed: int, competitions: Array,
		uefa: bool = false):
	return TestRolloverFixtures.create(name, "generated", "fixture_days", seed,
		competitions, false, [], uefa)


static func hemisphere(competition_id: String) -> String:
	return SeasonHemisphere.of(competition_id)


static func cup_cycle(competition_id: String) -> String:
	return SeasonHemisphere.cup_cycle(competition_id)


static func hemisphere_europe() -> String:
	return SeasonHemisphere.EUROPE


static func hemisphere_sweden() -> String:
	return SeasonHemisphere.SWEDEN


static func hemisphere_norway() -> String:
	return SeasonHemisphere.NORWAY


static func multi_cycle(season) -> bool:
	return SeasonCycleState.multi_cycle(season)


static func cycles(season) -> Array:
	return SeasonHemisphere.cycles(season)


static func competitions(season, hemisphere_id: String) -> Array:
	return SeasonCycleState.competitions(season, hemisphere_id)


static func finished_cycle(season) -> String:
	return SeasonCycleState.finished_cycle(season)


static func cycle_over(season) -> bool:
	return SeasonCycleState.cycle_over(season)


static func scoped(season, comps: Array, fn: Callable):
	return SeasonCycleState.scoped(season, comps, fn)


static func label_of(save, hemisphere_id: String) -> String:
	return SeasonHemisphereRollover.label_of(save, hemisphere_id)


static func index_of(save, hemisphere_id: String) -> int:
	return SeasonHemisphereRollover.index_of(save, hemisphere_id)


static func rollover(season) -> Dictionary:
	return SeasonRollover.apply(season)


static func europe_live(save, league: String) -> bool:
	return LeagueEuropeCalendar.live(save, league)


static func europe_archived(league: String) -> Array:
	return LeagueEuropeCalendar.archived(league)


static func association_places(season, iso: String) -> Array:
	return CompetitionProjectionTables.association_places(season, iso, {})


static func europe_entries(season, played_index: int, cups: Dictionary) -> Dictionary:
	return LeagueEuropeEntries.regenerate(season, played_index, cups)


static func set_uefa_guard(on: bool) -> void:
	UefaAccessConstraints.assert_on_breach = on
