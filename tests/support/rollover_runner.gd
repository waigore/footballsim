class_name TestRolloverRunner
extends RefCounted

var fx: Variant


func _init(saves: String, cache: String) -> void:
	fx = TestRolloverFixtures.new(saves, cache)


static func create(name: String, calendar_mode: String, advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false):
	return TestRolloverFixtures.create(name, calendar_mode, advance_mode, seed, competitions,
		cups, cup_countries, uefa)


static func apply(season):
	return SeasonRollover.apply(season)


func setup(with_open: bool = true) -> void:
	fx.setup(with_open)


func teardown() -> void:
	fx.teardown()


func finished(name: String, cups: bool = false, comps: Array = ["PL"], uefa: bool = false):
	return fx.finished(name, cups, comps, uefa)


func mark_finished(season) -> void:
	fx.mark_finished(season)


func archive_table(season_index: int, competition_id: String) -> Array:
	return SeasonArchive.table(season_index, competition_id)
