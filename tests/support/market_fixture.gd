class_name TestMarketFixture
extends RefCounted


const SEED := 6150
const DATE := "2026-08-20"
const CLOSED := "2026-12-20"

static var _ready := false
static var _save_dir := ""
static var _cache_dir := ""


static func open(name: String, seed_value: int = SEED) -> void:
	_save_dir = TestScratch.dir("saves_%s" % name)
	_cache_dir = TestScratch.dir("cache_%s" % name)
	PLDatabase.cache_dir = _cache_dir
	LeagueSave.dir = _save_dir
	TestScratch.clear(_save_dir)
	TestScratch.clear(_cache_dir)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_%s_pristine" % name, "generated", "fixture_days",
		seed_value, ["PL"], false)
	if built == null:
		_ready = false
		return
	fund_wage_room(built)
	TestSeasonMint.snapshot(built, _save_dir)
	built.close()
	_ready = true


static func ready() -> bool:
	return _ready


static func fund_wage_room(season: LeagueSeason, multiplier: int = 2) -> int:
	if season == null or season.save == null:
		return 0
	season.save.ensure_open()
	return PLDatabase.execute(
		"UPDATE club_finance SET wage_budget = MAX(wage_budget, ? * (SELECT COALESCE("
		+ "SUM(wage), 0) * 52 FROM player_contract c WHERE c.club_id = club_finance.club_id "
		+ "AND c.status = 'active'));", [multiplier])


static func fresh(name: String) -> LeagueSeason:
	if not _ready:
		return null
	var season := TestSeasonMint.restore(_save_dir, name)
	if season == null:
		return null
	LeagueSave.dir = _save_dir
	PLDatabase.cache_dir = _cache_dir
	return season


static func close(season: LeagueSeason = null) -> void:
	if season != null:
		season.close()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	TestScratch.release(_save_dir)
	TestScratch.release(_cache_dir)
	_ready = false


static func close_all(seasons: Array) -> void:
	for season in seasons:
		if season != null:
			(season as LeagueSeason).close()
	seasons.clear()
	close()
