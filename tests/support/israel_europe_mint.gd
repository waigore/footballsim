class_name TestIsraelEuropeMint
extends RefCounted


static func create(name: String, seed: int, competitions: Array, cups: bool = false,
		countries: Array = [], uefa: bool = false) -> LeagueSeasonReport:
	return LeagueSeason.create(name, "generated", "fixture_days", seed, competitions, cups,
		countries, uefa)


static func bind_save(save: LeagueSave) -> void:
	LeagueSave.current = save


static func invalidate() -> void:
	PLRepository.shared().invalidate()


static func archive_write(season, index: int) -> Dictionary:
	return SeasonArchive.write(season, index)


static func europe_regenerate(season, played_index: int, cups: Dictionary) -> Dictionary:
	return LeagueEuropeEntries.regenerate(season, played_index, cups)


static func europe_reading(save: LeagueSave, competition_id: String) -> Dictionary:
	return LeagueEuropeEntries.reading(save, competition_id)


static func market_country(club: Dictionary) -> String:
	return MarketWindows.country_of_club(club)


static func market_state(date: String, country: String) -> Dictionary:
	return MarketWindows.state(date, country)
