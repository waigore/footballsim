class_name LeagueSeasonStateDoor
extends "res://scripts/sim/league/league_season_clock.gd"


static func create(name: String, calendar_mode: String, _advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonStateDoor:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.create(name, calendar_mode, _advance_mode, seed, competitions, cups,
		cup_countries, uefa, conmebol, season_start) as LeagueSeasonStateDoor


static func open(slug: String) -> LeagueSeasonStateDoor:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.open(slug) as LeagueSeasonStateDoor


func state() -> Dictionary:
	return LeagueSeasonState.build(self)


func plan() -> Array:
	if save == null or record == null:
		return []
	var out: Array = []
	for fx in record.fixtures.on(save.current_date()):
		var item: Dictionary = fx.duplicate()
		item["watch"] = int(fx["watched"]) == 1
		item["suggested"] = int(fx["suggested"]) == 1
		item["live"] = finishing and str(fx["id"]) == watching_fixture
		if str(fx["status"]) == "played":
			item["events"] = record.report.events(str(fx["id"]))
		out.append(item)
	return out


func suggest() -> Array:
	return LeaguePlanner.suggest(self)


func summary() -> Dictionary:
	SeasonSettle.apply(self)
	return LeagueSeasonSummary.build(self)
