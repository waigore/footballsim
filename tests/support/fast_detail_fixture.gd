class_name FastDetailFixture
extends RefCounted


const SEED := 4421
const BASE := "_base.sqlite"

var save_dir := ""
var cache_dir := ""
var opened: Array = []
var ok := false


func setup() -> void:
	save_dir = TestScratch.dir("saves_fast_detail_2884")
	cache_dir = TestScratch.dir("cache_fast_detail_2884")
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base = LeagueSeason.create("Fast Detail Base", "generated", "", SEED, ["PL", "CH"])
	if base == null:
		ok = false
		return
	mark_fast(base, ["CH"])
	TestSeasonMint.snapshot(base, save_dir, BASE)
	base.close()
	ok = true


func teardown() -> void:
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)


func restore(name: String):
	var season = TestSeasonMint.restore(save_dir, name, BASE)
	if season != null:
		opened.append(season)
	return season


func mark_fast(season, ids: Array) -> void:
	for raw in ids:
		PLDatabase.execute(
			"UPDATE save_competition SET detail = 'fast' WHERE competition_id = ?;",
			[str(raw)])
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules


func schema_info(season) -> Dictionary:
	var save = season.save
	var detail := PLDatabase.row(
		"SELECT dflt_value FROM pragma_table_info('save_competition') WHERE name = 'detail';")
	var pending := PLDatabase.row(
		"SELECT dflt_value FROM pragma_table_info('save_competition') "
		+ "WHERE name = 'pending_detail';")
	return {
		"db_version": str(save.meta.get("db_version", "")),
		"detail_pl": save.detail_of("PL"), "detail_ch": save.detail_of("CH"),
		"pending_pl": save.pending_detail_of("PL"),
		"full_ids": save.full_competition_ids(), "fast_ids": save.fast_competition_ids(),
		"all_ids": save.competition_ids(),
		"is_full_pl": save.is_full("PL"), "is_fast_ch": save.is_fast("CH"),
		"detail_default": str(detail.get("dflt_value", "")),
		"pending_default": str(pending.get("dflt_value", "")),
		"columns": LeagueSaveSchema.columns("save_competition"),
	}


func set_pending(season, cid: String, value: String) -> String:
	PLDatabase.execute(
		"UPDATE save_competition SET pending_detail = ? WHERE competition_id = ?;",
		[value, cid])
	season.save.reload()
	return season.save.pending_detail_of(cid)


func migrate_v28(season):
	PLDatabase.execute("ALTER TABLE save_competition DROP COLUMN detail;")
	PLDatabase.execute("ALTER TABLE save_competition DROP COLUMN pending_detail;")
	season.save.put_meta("db_version", "28")
	var slug: String = str(season.save.slug)
	season.close()
	var reopened = LeagueSeason.open(slug)
	if reopened != null:
		opened.append(reopened)
	return reopened
