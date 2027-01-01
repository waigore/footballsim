class_name TestFriendliesFixture
extends RefCounted


const SEED := 1471
const CACHE_STEM := "friendlies_pl_ll"
const COMPETITIONS := ["PL", "LL"]

static var _ready := false
static var _save_dir := ""
static var _cache_dir := ""


static func open(stem: String) -> void:
	if _ready:
		_bind()
		return
	_save_dir = TestScratch.new_dir("saves_%s" % stem)
	_cache_dir = TestScratch.new_dir("cache_%s" % stem)
	_bind()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	_ready = true
	if _adopt():
		return
	TestScratch.clear(_cache_dir)
	var built := LeagueSeasonCore.create("_%s_pristine" % stem, "generated", "fixture_days",
		SEED, COMPETITIONS, true, [], false)
	if built == null:
		_ready = false
		return
	TestSeasonMint.snapshot(built, _save_dir)
	_capture()
	built.close()


static func _bind() -> void:
	PLDatabase.cache_dir = _cache_dir
	TestScratch.save_dir = _save_dir
	LeagueSave.dir = _save_dir


static func _adopt() -> bool:
	var pristine := TestSharedCache.cached(CACHE_STEM)
	if pristine.is_empty():
		return false
	var out := FileAccess.open(_save_dir.path_join(TestSeasonMint.PRISTINE), FileAccess.WRITE)
	if out == null:
		return false
	out.store_buffer(pristine)
	out.close()
	return true


static func _capture() -> void:
	var pristine := FileAccess.get_file_as_bytes(_save_dir.path_join(TestSeasonMint.PRISTINE))
	TestSharedCache.keep(CACHE_STEM, pristine)


static func ready() -> bool:
	return _ready


static func save_dir() -> String:
	return _save_dir


static func cache_dir() -> String:
	return _cache_dir


static func fresh(name: String) -> LeagueSeasonReport:
	if not _ready:
		return null
	_bind()
	return TestSeasonMint.restore(_save_dir, name)


static func close(seasons: Array = []) -> void:
	for season in seasons:
		if season != null:
			(season as LeagueSeasonCore).close()
	seasons.clear()
	TestScratch.clear(_save_dir)
	TestScratch.clear(_cache_dir)
	TestScratch.save_dir = ""
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	_ready = false


static func force_friendly(season: LeagueSeasonCore, fx: Dictionary) -> void:
	if season == null:
		return
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var score := Vector2i(2, 1)
	var pens := Vector2i(-1, -1)
	var winner := home
	if Friendlies.is_knockout_fixture(fx):
		var tie_index := LeagueTieStore.tie_index_of(fixture_id)
		var tie := LeagueTieStore.one(cid, stage, tie_index)
		if not tie.is_empty():
			LeagueTieStore.store(cid, stage, tie_index, score.x, score.y, winner, pens, false)
	season.record.report.save_result(fixture_id, score.x, score.y, home, away, null, cid,
		pens.x, pens.y, false, winner)
	FriendlyCups.after_played(season, fx)


static func advance_friendlies_to(season: LeagueSeasonCore, target: String) -> Dictionary:
	if season == null or season.save == null or target == "":
		return {"ok": false, "stopped": true}
	var date := season.save.current_date()
	if date >= target:
		return {"ok": true, "stopped": false}
	var sample: Dictionary = {}
	var guard := 0
	while guard < 64:
		guard += 1
		var pending: Array = PLDatabase.rows(
			"SELECT f.* FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
			+ "WHERE f.status <> 'played' AND f.kickoff < ? AND c.rules LIKE '%"
			+ '"kind":"friendly"' + "%' ORDER BY f.kickoff, f.id;", [target])
		if pending.is_empty():
			break
		if sample.is_empty() and not pending.is_empty():
			sample = pending[0] as Dictionary
		PLDatabase.transaction("BEGIN TRANSACTION;")
		for raw in pending:
			force_friendly(season, raw as Dictionary)
		PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	LeagueClock.move(season, date, target)
	if not sample.is_empty():
		var home := str(sample.get("home_club_id", ""))
		var away := str(sample.get("away_club_id", ""))
		var cid := str(sample.get("competition_id", ""))
		var stage := str(sample.get("stage", ""))
		var hxi := FriendlyLineup.pick(TeamData.get_team(home), cid, stage)
		var axi := FriendlyLineup.pick(TeamData.get_team(away), cid, stage)
		SeasonCondition.apply_auto_many([hxi, axi])
	return {"ok": true, "stopped": false}
