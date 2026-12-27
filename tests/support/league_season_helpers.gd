class_name TestLeagueSeasonHelpers
extends RefCounted


static func create(name: String, calendar_mode: String, advance_mode: String = "",
		seed: int = 0):
	return LeagueSeason.create(name, calendar_mode, advance_mode, seed)


static func clear_active() -> void:
	LeagueSeason.active = null
