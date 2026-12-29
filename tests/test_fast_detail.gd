extends GdToolsTest


var fx = null


func before_all() -> void:
	fx = FastDetailFixture.new()
	fx.setup()
	assert_true(bool(fx.ok), "the fast-detail fixture base was not created")


func after_all() -> void:
	if fx != null:
		fx.teardown()
		fx = null


func test_the_schema_version_is_29_and_new_saves_default_full() -> void:
	var season = fx.restore("schema_defaults")
	assert_not_null(season, "the schema save did not restore")
	var info: Dictionary = fx.schema_info(season)
	assert_eq(str(info["db_version"]), "29", "the save did not stamp schema 29")
	assert_eq(str(info["detail_pl"]), "full", "a selected league is not full")
	assert_eq(str(info["detail_ch"]), "fast", "the marked league is not fast")
	assert_eq(str(info["pending_pl"]), "", "a new save queued a switch")
	assert_eq(str(info["detail_default"]), "'full'", "detail does not default full")
	assert_eq(str(info["pending_default"]), "''", "pending_detail does not default empty")


func test_the_save_api_splits_full_and_fast_leagues() -> void:
	var season = fx.restore("api_split")
	assert_not_null(season, "the split save did not restore")
	var info: Dictionary = fx.schema_info(season)
	assert_eq(info["full_ids"], ["PL"], "full_competition_ids kept the fast tier")
	assert_eq(info["fast_ids"], ["CH"], "fast_competition_ids missed the fast tier")
	assert_true(bool(info["is_full_pl"]) and bool(info["is_fast_ch"]),
		"is_full / is_fast disagreed with detail_of")
	assert_true((info["all_ids"] as Array).has("CH"),
		"competition_ids dropped a simulated fast league")
	assert_eq(fx.set_pending(season, "PL", "fast"), "fast",
		"the pending switch was not read")
	assert_eq(fx.set_pending(season, "PL", "bogus"), "",
		"an invalid pending value was not cleared")


func test_a_v28_save_migrates_to_v29_with_full_defaults() -> void:
	var season = fx.restore("migrate_v28")
	assert_not_null(season, "the migration save did not restore")
	var reopened = fx.migrate_v28(season)
	assert_not_null(reopened, "a v28 save did not migrate")
	var info: Dictionary = fx.schema_info(reopened)
	assert_eq(str(info["db_version"]), "29", "the migration did not stamp schema 29")
	assert_true((info["columns"] as Dictionary).has("detail"),
		"the migration did not add detail")
	assert_true((info["columns"] as Dictionary).has("pending_detail"),
		"the migration did not add pending_detail")
	assert_eq(str(info["detail_pl"]), "full", "migrated rows did not default to full")
	assert_eq(str(info["detail_ch"]), "full", "a migrated fast row did not default to full")
	assert_eq(str(info["pending_pl"]), "", "migrated rows did not default pending empty")
