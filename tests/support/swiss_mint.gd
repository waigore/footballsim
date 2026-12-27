class_name TestSwissMint
extends RefCounted


static func create(name: String, seed: int, competitions: Array, cups: bool = false,
		countries: Array = [], uefa: bool = false) -> LeagueSeasonReport:
	return LeagueSeason.create(name, "generated", "fixture_days", seed, competitions, cups,
		countries, uefa)


static func settle_build(season) -> Dictionary:
	return SeasonSettle.build(season)


static func settle_apply(season) -> Dictionary:
	return SeasonSettle.apply(season)


static func archive_write(season, index: int) -> Dictionary:
	return SeasonArchive.write(season, index)


static func archive_clear(season) -> bool:
	return SeasonArchive.clear_live(season)


static func rollover_apply(season) -> Dictionary:
	return SeasonRollover.apply(season)


static func invalidate() -> void:
	PLRepository.shared().invalidate()


static func market_country(club: Dictionary) -> String:
	return MarketWindows.country_of_club(club)


static func market_state(date: String, country: String) -> Dictionary:
	return MarketWindows.state(date, country)


static func cup_is_neutral(competition_id: String, round_id: String) -> bool:
	return LeagueCup.is_neutral(competition_id, round_id)


static func cup_venue(competition_id: String, round_id: String) -> String:
	return LeagueCup.venue_of(competition_id, round_id)


static func cup_round_rule(competition_id: String, round_id: String) -> Dictionary:
	return LeagueCup.round_rule(competition_id, round_id)
