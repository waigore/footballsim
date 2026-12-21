class_name TestPristineSeasons
extends RefCounted


var SAVE_DIR := ""
var CACHE_DIR := ""
var name := ""
var slug := ""

var _count := 0
var _stacks := {}


static func create(name: String, calendar_mode: String, advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonCore:
	return LeagueSeasonCore.create(name, calendar_mode, advance_mode, seed, competitions,
		cups, cup_countries, uefa, conmebol, season_start)


static func open_slug(slug: String) -> LeagueSeasonReport:
	return LeagueSeasonReport.open(slug)


static func competition_order() -> Array:
	return LeagueSeasonCore.COMPETITION_ORDER


static func is_active(season: LeagueSeasonCore) -> bool:
	return season != null and LeagueSeasonCore.active == season


static func active() -> LeagueSeasonCore:
	return LeagueSeasonCore.active


static func set_active(season: LeagueSeasonCore) -> void:
	LeagueSeasonCore.active = season


func create_and_open(stem: String, season_name: String, calendar_mode: String,
		advance_mode: String = "", seed: int = 0, competitions: Array = ["PL"],
		cups: bool = false, cup_countries: Array = [], uefa: bool = false,
		conmebol: bool = false, season_start: String = "") -> LeagueSeasonReport:
	name = stem
	SAVE_DIR = TestScratch.dir("saves_%s" % stem)
	CACHE_DIR = TestScratch.dir("cache_%s" % stem)
	adopt()
	clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	adopt()
	var built := create(season_name, calendar_mode, advance_mode, seed, competitions,
		cups, cup_countries, uefa, conmebol, season_start)
	if built == null:
		return null
	capture(stem, built)
	built.close()
	return restore(stem)


func open(seasons: LeagueSeasonCore, stem: String) -> void:
	SAVE_DIR = TestScratch.dir("saves_%s" % stem)
	CACHE_DIR = TestScratch.dir("cache_%s" % stem)
	adopt()
	clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	adopt()
	mint(seasons, stem)


func adopt() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR


func release() -> void:
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	TestScratch.release(SAVE_DIR)
	TestScratch.release(CACHE_DIR)
	_stacks.clear()


func clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func next(prefix: String) -> String:
	_count += 1
	return "%s_%d" % [prefix, _count]


func mint(seasons: LeagueSeasonCore, stem: String) -> LeagueSeasonReport:
	name = stem
	capture(stem, seasons)
	if not _stacks.has(stem):
		return null
	return restore(stem)


func capture(stem: String, seasons: LeagueSeasonCore) -> void:
	adopt()
	var bytes := TestScratch.cached(stem)
	if bytes.is_empty() and seasons != null:
		TestSeasonMint.snapshot(seasons, SAVE_DIR)
		bytes = FileAccess.get_file_as_bytes(SAVE_DIR.path_join(String(TestSeasonMint.PRISTINE)))
		if not bytes.is_empty():
			TestScratch.keep(stem, bytes)
	if not bytes.is_empty():
		_stacks[stem] = bytes


func keep_stem(stem: String, path: String) -> void:
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(path)
	_stacks[stem] = bytes
	TestScratch.keep(stem, bytes)


func restore(target: String) -> LeagueSeasonReport:
	adopt()
	if not _stacks.has(target):
		capture(target, null)
	if not _stacks.has(target):
		return null
	var slug := next(target)
	LeagueSeasonCore.active = null
	PLDatabase.close()
	if not write(slug, _stacks[target]):
		return null
	var opened := LeagueSeasonReport.open(slug)
	if opened != null:
		self.slug = slug
	return opened


func write(slug: String, bytes: PackedByteArray) -> bool:
	var out := FileAccess.open(SAVE_DIR.path_join(slug + LeagueSave.EXT), FileAccess.WRITE)
	if out == null:
		return false
	out.store_buffer(bytes)
	out.close()
	return true

