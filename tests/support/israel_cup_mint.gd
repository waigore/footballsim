class_name TestIsraelCupMint
extends RefCounted


static func create(name: String, seed: int, competitions: Array, cups: bool = false,
		countries: Array = [], uefa: bool = false) -> LeagueSeasonReport:
	return TestWorldCache.open(name, "generated", "fixture_days", seed, competitions, cups,
		countries, uefa)


static func bind_save(save: LeagueSave) -> void:
	LeagueSave.current = save


static func invalidate() -> void:
	PLRepository.shared().invalidate()


static func cup_is_neutral(competition_id: String, round_id: String) -> bool:
	return LeagueCup.is_neutral(competition_id, round_id)


static func cup_venue(competition_id: String, round_id: String) -> String:
	return LeagueCup.venue_of(competition_id, round_id)


static func cup_round_rule(competition_id: String, round_id: String) -> Dictionary:
	return LeagueCup.round_rule(competition_id, round_id)


static func members(competition_id: String, role: String) -> Array:
	return LeagueMembership.members(competition_id, role)
