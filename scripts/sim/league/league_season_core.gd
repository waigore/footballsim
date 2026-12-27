class_name LeagueSeasonCore
extends RefCounted


signal match_recorded(report: Dictionary)
signal state_changed

static var active: LeagueSeasonCore = null
static var COMPETITION_ORDER: Array = LeagueTiers.order()

var save: LeagueSave = null
var record: LeagueRecord = null

var rules: Dictionary = {}
var rules_by: Dictionary = {}
var rng := RandomNumberGenerator.new()

var watching_fixture := ""
var finishing := false

var captured: Array = []
var last_advance: Dictionary = {}
var published_season_label := ""

var market_ticks := 0
var market_date := ""
var market_days := 0
var market_day := ""


static func create(name: String, calendar_mode: String, _advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonCore:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.create(name, calendar_mode, _advance_mode, seed, competitions, cups,
		cup_countries, uefa, conmebol, season_start) as LeagueSeasonCore


static func open(slug: String) -> LeagueSeasonCore:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.open(slug) as LeagueSeasonCore


func close() -> void:
	if active == self:
		active = null
	if save != null:
		LeagueSave.close()


func matches_remaining() -> int:
	return record.fixtures.unplayed() if record != null else 0
