class_name LeagueSeason
extends "res://scripts/sim/league/league_season_report.gd"


static func create(name: String, calendar_mode: String, _advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeason:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.create(name, calendar_mode, _advance_mode, seed, competitions, cups,
		cup_countries, uefa, conmebol, season_start) as LeagueSeason


static func open(slug: String) -> LeagueSeason:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.open(slug) as LeagueSeason
