class_name TestMarketFixture
extends RefCounted


const SEED := 6150
const DATE := "2026-08-20"
const CLOSED := "2026-12-20"
const CACHE_STEM := "market_fixture"
const UNFUNDED_STEM := "market_fixture_unfunded"

static var _ready := false
static var _save_dir := ""
static var _cache_dir := ""


static func create(name: String, calendar_mode: String, advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonReport:
	return LeagueSeasonReport.create(name, calendar_mode, advance_mode, seed, competitions,
		cups, cup_countries, uefa, conmebol, season_start)


static func active() -> LeagueSeasonCore:
	return LeagueSeasonCore.active


static func open(name: String, seed_value: int = SEED, funded: bool = true) -> void:
	if _ready:
		return
	_save_dir = TestScratch.new_dir(name)
	_cache_dir = TestScratch.new_dir("cache_%s" % name)
	PLDatabase.cache_dir = _cache_dir
	LeagueSave.dir = _save_dir
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	_ready = true
	var stem := CACHE_STEM if funded else UNFUNDED_STEM
	if seed_value != SEED or not _adopt(stem):
		TestScratch.clear(_cache_dir)
		var built := LeagueSeasonCore.create("_%s_pristine" % name, "generated", "fixture_days",
			seed_value, ["PL"], false)
		if built == null:
			_ready = false
			return
		if funded:
			fund_wage_room(built)
		TestSeasonMint.snapshot(built, _save_dir)
		_capture(stem, seed_value)
		built.close()


static func _adopt(stem: String) -> bool:
	var pristine := TestSharedCache.cached(stem)
	if pristine.is_empty():
		return false
	var out := FileAccess.open(_save_dir.path_join(TestSeasonMint.PRISTINE), FileAccess.WRITE)
	if out == null:
		return false
	out.store_buffer(pristine)
	out.close()
	return true


static func _capture(stem: String, seed_value: int) -> void:
	if seed_value != SEED:
		return
	var pristine := FileAccess.get_file_as_bytes(_save_dir.path_join(TestSeasonMint.PRISTINE))
	TestSharedCache.keep(stem, pristine)


static func ready() -> bool:
	return _ready


static func save_dir() -> String:
	return _save_dir


static func cache_dir() -> String:
	return _cache_dir


static func fund_wage_room(season: LeagueSeasonCore, multiplier: int = 2) -> int:
	if season == null or season.save == null:
		return 0
	season.save.ensure_open()
	return PLDatabase.execute(
		"UPDATE club_finance SET wage_budget = MAX(wage_budget, ? * (SELECT COALESCE("
		+ "SUM(wage), 0) * 52 FROM player_contract c WHERE c.club_id = club_finance.club_id "
		+ "AND c.status = 'active'));", [multiplier])


static func fresh(name: String) -> LeagueSeasonReport:
	if not _ready:
		return null
	var season := TestSeasonMint.restore(_save_dir, name)
	if season == null:
		return null
	LeagueSave.dir = _save_dir
	PLDatabase.cache_dir = _cache_dir
	return season


static func close(season: LeagueSeasonCore = null) -> void:
	if season != null:
		season.close()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	_ready = false


static func close_all(seasons: Array) -> void:
	for season in seasons:
		if season != null:
			(season as LeagueSeasonCore).close()
	seasons.clear()
	close()
