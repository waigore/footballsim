class_name MidseasonTestFixture
extends RefCounted


static func begin_epoch(name: String, mode: String, wanted: Array, cups: bool,
		countries: Array, uefa: bool, conmebol: bool, afc: bool, epoch: String,
		seed: int):
	return LeagueSeasonBoot.begin_create(name, mode, "", seed, wanted, cups, countries, uefa,
		conmebol, epoch, [], afc)


static func cup_countries() -> Array:
	return LeagueCup.countries()


static func cup_rounds(competition_id: String) -> Array:
	return LeagueCup.rounds(competition_id)
