class_name TestClubLinksFixture
extends RefCounted


const SEED := 6150

static var _ready := false
static var _save_dir := ""
static var _cache_dir := ""


static func open(name: String, seed_value: int = SEED) -> void:
	if _ready:
		return
	_save_dir = TestScratch.new_dir(name)
	_cache_dir = TestScratch.new_dir("cache_%s" % name)
	PLDatabase.cache_dir = _cache_dir
	LeagueSave.dir = _save_dir
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	_ready = true
	TestScratch.clear(_cache_dir)
	var built := LeagueSeasonCore.create("_%s_pristine" % name, "generated", "fixture_days",
		seed_value, ["PL"], false)
	if built == null:
		_ready = false
		return
	built.save.ensure_open()
	PLDatabase.execute(
		"UPDATE club_finance SET wage_budget = MAX(wage_budget, 2 * (SELECT COALESCE("
		+ "SUM(wage), 0) * 52 FROM player_contract c WHERE c.club_id = club_finance.club_id "
		+ "AND c.status = 'active'));")
	TestSeasonMint.snapshot(built, _save_dir)
	built.close()


static func fresh(name: String) -> LeagueSeasonReport:
	if not _ready:
		return null
	var season := TestSeasonMint.restore(_save_dir, name)
	if season == null:
		return null
	LeagueSave.dir = _save_dir
	LeagueSave.current = season.save
	PLDatabase.cache_dir = _cache_dir
	return season


static func reset_rules() -> void:
	MarketRules._rules = {}


static func set_prospect_share(value: float) -> void:
	var pipeline: Dictionary = MarketRules.section("pipeline")
	pipeline["prospect_share"] = value


static func scan(scope: String, deal_id: String = "") -> Dictionary:
	return MarketConstraints.scan(scope, deal_id)


static func tick_day(seed_value: int, war_id: String, count: int, wanted: int,
		date: String) -> String:
	for offset in range(1, 200):
		var day := FixtureCalendar.add_days(date, offset)
		if absi(MarketSeed.mix(seed_value, "%s|%s" % [day, war_id], 25)) % count == wanted:
			return day
	return FixtureCalendar.add_days(date, 1)


static func close_all(seasons: Array) -> void:
	for season in seasons:
		if season != null:
			(season as LeagueSeasonCore).close()
	seasons.clear()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	_ready = false
