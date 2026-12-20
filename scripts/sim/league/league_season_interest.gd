class_name LeagueSeasonInterest
extends "res://scripts/sim/league/league_season_state_door.gd"


static func create(name: String, calendar_mode: String, _advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonInterest:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.create(name, calendar_mode, _advance_mode, seed, competitions, cups,
		cup_countries, uefa, conmebol, season_start) as LeagueSeasonInterest


static func open(slug: String) -> LeagueSeasonInterest:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.open(slug) as LeagueSeasonInterest


func set_interest(club_id: String, follow: bool) -> bool:
	if record == null or not record.interest.has_club(club_id):
		return false
	if not record.interest.set_interest(club_id, follow):
		return false
	state_changed.emit()
	return true


func set_player_interest(player_id: String, star: bool) -> bool:
	if record == null or not record.player_interest.has_player(player_id):
		return false
	if not record.player_interest.set_starred(player_id, star):
		return false
	state_changed.emit()
	return true


func set_watch(fixture_id: String, watch: bool) -> bool:
	if finishing:
		return false


	if not watch and record.interest.holds(fixture_id):
		return false
	var ok := record.fixtures.set_watch(fixture_id, watch)
	if ok:
		state_changed.emit()
	return ok
