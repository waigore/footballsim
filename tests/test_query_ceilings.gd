extends GdToolsTest


const CACHE_DIR := "user://cache_test_query_ceilings"

var saved_dir := ""


func before_all() -> void:
	saved_dir = PLDatabase.cache_dir
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	QueryMeter.reset()

func after_all() -> void:
	PLDatabase.reset()
	PLDatabase.cache_dir = saved_dir
	QueryMeter.reset()
	TestScratch.clear(CACHE_DIR)

func before_each() -> void:
	PLDatabase.query_count = 0
	PLDatabase.trace_log.clear()
	PLDatabase.trace_enabled = false
	PLDatabase.reset()
	QueryMeter.reset()
	QueryMeter.trace_enabled = false

func test_rows_and_row_count_one_query_each() -> void:
	var before := PLDatabase.query_count
	assert_eq(PLDatabase.rows("SELECT 1 AS n;").size(), 1, "the probe row went missing")
	assert_eq(PLDatabase.query_count - before, 1, "rows() did not count one query")
	before = PLDatabase.query_count
	assert_eq(int(PLDatabase.row("SELECT 2 AS n;").get("n", 0)), 2, "the probe row was wrong")
	assert_eq(PLDatabase.query_count - before, 1, "row() counted its delegated query twice")

func test_execute_and_external_queries_count() -> void:
	var before := PLDatabase.query_count
	assert_true(PLDatabase.execute("CREATE TEMP TABLE IF NOT EXISTS qm_probe (id INTEGER);"),
		"the probe table was not created")
	assert_eq(PLDatabase.query_count - before, 1, "execute() did not count one query")
	PLDatabase.record_external_query("save_meta peek")
	assert_eq(PLDatabase.query_count - before, 2, "an external query was not counted")

func test_a_meter_window_is_the_query_delta() -> void:
	QueryMeter.begin("surface:a")
	PLDatabase.rows("SELECT 1;")
	PLDatabase.rows("SELECT 2;")
	assert_eq(QueryMeter.end("surface:a"), 2, "the window did not read its two queries")
	assert_eq(QueryMeter.measured("surface:a"), 2, "the measured count was not stored")

func test_nested_windows_measure_the_outer_span_once() -> void:
	QueryMeter.begin("surface:a")
	PLDatabase.rows("SELECT 1;")
	QueryMeter.begin("surface:a")
	PLDatabase.rows("SELECT 2;")
	assert_eq(QueryMeter.end("surface:a"), 0, "the inner close ended the outer window")
	PLDatabase.rows("SELECT 3;")
	QueryMeter.end("surface:a")
	assert_eq(QueryMeter.measured("surface:a"), 3, "the nested span lost or doubled a query")

func test_nested_surfaces_each_read_the_same_span() -> void:
	QueryMeter.begin("outer")
	PLDatabase.rows("SELECT 1;")
	QueryMeter.begin("inner")
	PLDatabase.rows("SELECT 2;")
	QueryMeter.end("inner")
	QueryMeter.end("outer")
	assert_eq(QueryMeter.measured("inner"), 1, "the inner surface lost its own query")
	assert_eq(QueryMeter.measured("outer"), 2, "the outer surface lost the nested query")

func test_trace_records_the_sql_inside_the_window() -> void:
	QueryMeter.trace_enabled = true
	QueryMeter.begin("surface:trace")
	PLDatabase.rows("SELECT 7;")
	QueryMeter.end("surface:trace")
	assert_eq(QueryMeter.trace().size(), 1, "the trace did not keep the window's SQL")
	assert_eq(str(QueryMeter.trace()[0]), "SELECT 7;", "the trace kept another statement")
	assert_false(PLDatabase.trace_enabled, "the trace stayed on after the window")

func test_reset_clears_starts_measurements_and_the_trace() -> void:
	QueryMeter.begin("surface:trace")
	PLDatabase.rows("SELECT 7;")
	QueryMeter.end("surface:trace")
	QueryMeter.begin("surface:open")
	QueryMeter.reset()
	assert_true(QueryMeter.surfaces().is_empty(), "reset kept a measurement")
	assert_true(QueryMeter.trace().is_empty(), "reset kept the trace")
	QueryMeter.end("surface:open")
	assert_eq(QueryMeter.measured("surface:open"), 0, "reset kept an open window")

func test_an_empty_surface_id_is_not_metered() -> void:
	QueryMeter.begin("")
	PLDatabase.rows("SELECT 1;")
	QueryMeter.end("")
	assert_true(QueryMeter.surfaces().is_empty(), "an empty id created a surface")
