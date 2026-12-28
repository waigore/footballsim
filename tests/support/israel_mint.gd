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


static func pyramid_balance(actives: Array) -> Array:
	return GeometryPyramidScopes.balance_breaches(actives)


static func wiki_league_page(competition_id: String) -> Dictionary:
	return WikiLeague.page(competition_id)
