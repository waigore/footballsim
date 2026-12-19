extends GdToolsTest


func test_a_stale_scratch_dir_is_reaped_at_first_use() -> void:
	var stem := "scratch_reap_dir"
	var stale := "user://%s_900001" % stem
	DirAccess.make_dir_recursive_absolute(stale)
	_write(stale.path_join("leftover.sqlite"))
	_mark(stale, -TestScratch.STALE_SECONDS - 60)
	assert_true(DirAccess.dir_exists_absolute(stale), "the expired fixture was never made")
	var folder := TestScratch.dir(stem)
	assert_false(DirAccess.dir_exists_absolute(stale), "an old scratch dir survived the sweep")
	assert_true(DirAccess.dir_exists_absolute(folder), "the claimed scratch dir is missing")
	assert_eq(folder, "user://%s_%d" % [stem, OS.get_process_id()],
		"the claimed dir is not namespaced by the process")
	TestScratch.release(folder)


func test_a_stale_dir_of_another_suite_is_reaped_too() -> void:
	var expired := "user://scratch_expired_elsewhere_900004"
	DirAccess.make_dir_recursive_absolute(expired)
	_write(expired.path_join("kept.sqlite"))
	_mark(expired, -TestScratch.STALE_SECONDS - 60)
	assert_true(DirAccess.dir_exists_absolute(expired), "the expired fixture was never made")
	var folder := TestScratch.dir("scratch_sweep_trigger")
	assert_false(DirAccess.dir_exists_absolute(expired),
		"an old dir of another stem survived the sweep")
	TestScratch.release(folder)


func test_a_scratch_dir_of_another_process_is_kept() -> void:
	var live := "user://scratch_keep_dir_900002"
	DirAccess.make_dir_recursive_absolute(live)
	_write(live.path_join("held.sqlite"))
	_mark(live, 0)
	var folder := TestScratch.dir("scratch_keep_trigger")
	assert_true(DirAccess.dir_exists_absolute(live), "a live scratch dir was reaped")
	assert_true(FileAccess.file_exists(live.path_join("held.sqlite")),
		"a live scratch dir lost its payload")
	TestScratch.release(live)
	TestScratch.release(folder)


func test_an_unmarked_dir_is_kept_while_it_looks_alive() -> void:
	var warm := "user://scratch_unmarked_900003"
	DirAccess.make_dir_recursive_absolute(warm)
	_write(warm.path_join("warm.sqlite"))
	var folder := TestScratch.dir("scratch_unmarked_trigger")
	assert_true(DirAccess.dir_exists_absolute(warm),
		"a dir an older run is still writing to was reaped")
	TestScratch.release(warm)
	TestScratch.release(folder)


func test_clear_keeps_the_live_marker_and_drops_payloads() -> void:
	var folder := TestScratch.dir("scratch_clear_marker")
	_write(folder.path_join("payload.sqlite"))
	TestScratch.clear(folder)
	assert_true(FileAccess.file_exists(folder.path_join(TestScratch.LIVE)),
		"clear dropped the live marker")
	assert_false(FileAccess.file_exists(folder.path_join("payload.sqlite")),
		"clear left a payload behind")
	TestScratch.release(folder)


func test_release_tolerates_a_dir_that_vanished() -> void:
	var gone := "user://scratch_vanished_%d" % OS.get_process_id()
	TestScratch.release(gone)
	assert_false(DirAccess.dir_exists_absolute(gone), "a vanished scratch dir was recreated")


func test_release_drops_the_whole_tree() -> void:
	var folder := TestScratch.dir("scratch_release_tree")
	assert_eq(DirAccess.make_dir_recursive_absolute(folder.path_join("nested")), OK,
		"the nested scratch dir was never made")
	_write(folder.path_join("nested").path_join("deep.sqlite"))
	TestScratch.release(folder)
	assert_false(DirAccess.dir_exists_absolute(folder), "release left the scratch tree behind")


func test_a_scratch_file_is_namespaced_by_the_process() -> void:
	var path := TestScratch.file("scratch_prefs_probe.cfg")
	assert_eq(path, "user://scratch_prefs_probe_%d.cfg" % OS.get_process_id(),
		"a scratch file is not namespaced by the process")
	_write(path)
	assert_true(FileAccess.file_exists(path), "the scratch file was never written")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _mark(folder: String, offset: int) -> void:
	var out := FileAccess.open(folder.path_join(TestScratch.LIVE), FileAccess.WRITE)
	assert_not_null(out, "could not mark %s" % folder)
	if out == null:
		return
	out.store_string(str(int(Time.get_unix_time_from_system()) + offset))
	out.close()


func _write(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var out := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(out, "could not write %s" % path)
	if out == null:
		return
	out.store_string("x")
	out.close()
