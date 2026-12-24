class_name TestDenmarkMint
extends RefCounted


static func create(name: String, seed: int, competitions: Array, cups: bool = false,
		countries: Array = [], uefa: bool = false) -> LeagueSeasonReport:
	return LeagueSeason.create(name, "generated", "fixture_days", seed, competitions, cups,
		countries, uefa)


static func settle_payload(season) -> Dictionary:
	return SeasonSettle.build(season)
