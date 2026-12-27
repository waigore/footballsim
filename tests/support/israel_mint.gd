class_name TestIsraelMint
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


static func bind_save(save: LeagueSave) -> void:
	LeagueSave.current = save


static func apply_geometry_plant(name: String) -> bool:
	var text := FileAccess.get_file_as_string("res://data/season_geometry_plants.json")
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if not (parsed is Dictionary):
		return false
	for raw in (parsed as Dictionary).get("plants", []):
		if str((raw as Dictionary).get("name", "")) != name:
			continue
		for step in (raw as Dictionary).get("sql", []):
			PLDatabase.execute(str((step as Dictionary).get("sql", "")))
		PLDatabase.invalidate_caches()
		return true
	return false


static func cup_is_neutral(competition_id: String, round_id: String) -> bool:
	return LeagueCup.is_neutral(competition_id, round_id)


static func cup_venue(competition_id: String, round_id: String) -> String:
	return LeagueCup.venue_of(competition_id, round_id)


static func cup_round_rule(competition_id: String, round_id: String) -> Dictionary:
	return LeagueCup.round_rule(competition_id, round_id)


static func market_country(club: Dictionary) -> String:
	return MarketWindows.country_of_club(club)


static func market_state(date: String, country: String) -> Dictionary:
	return MarketWindows.state(date, country)


static func europe_regenerate(season, played_index: int, cups: Dictionary) -> Dictionary:
	return LeagueEuropeEntries.regenerate(season, played_index, cups)


static func europe_reading(save: LeagueSave, competition_id: String) -> Dictionary:
	return LeagueEuropeEntries.reading(save, competition_id)
