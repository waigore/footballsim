class_name PLDatabase
extends RefCounted


const SEED_PATH := "res://data/pl_seed.sqlite"
const CACHE_DIR := "user://cache"
const CACHE_PREFIX := "pl_seed_v"

static var cache_dir := CACHE_DIR
static var _db: SQLite = null
static var _open_path := ""
static var _version := -1
static var _depth := 0
static var _savepoints := 0
static var _tables := {}
static var _tables_key := ""

static var write_stamp := 0
static var db_epoch := 0
static var query_count := 0
static var trace_enabled := false
static var trace_log := []
static var defer_schedule := false

const BATCH_LIMIT := 500


static func cache_directory() -> String:
	return cache_dir


static func seed_version() -> int:
	if _version >= 0:
		return _version
	if not FileAccess.file_exists(SEED_PATH):
		push_error("Premier League seed is missing: %s" % SEED_PATH)
		return -1
	DirAccess.make_dir_recursive_absolute(cache_directory())


	var probe := cache_directory().path_join("_seed_probe_%d.sqlite" % OS.get_process_id())
	var out := FileAccess.open(probe, FileAccess.WRITE)
	if out == null:
		push_error("cannot stage the seed for reading: %s" % probe)
		return -1
	out.store_buffer(FileAccess.get_file_as_bytes(SEED_PATH))
	out.close()
	var probe_db := SQLite.new()
	probe_db.path = probe
	if not probe_db.open_db():
		push_error("cannot read the shipped seed: %s" % probe_db.error_message)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(probe))
		return -1
	var version := -1
	if probe_db.query("SELECT value FROM metadata WHERE key = 'db_version';") and not probe_db.query_result.is_empty():
		version = int(str(probe_db.query_result[0]["value"]))
	probe_db.close_db()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(probe))
	_version = version
	return version

static func invalidate_caches() -> void:
	db_epoch += 1
	forget_tables()


static func ensure_cache() -> String:
	var version := seed_version()
	if version < 0:
		return ""
	var target := cache_directory().path_join("%s%d.sqlite" % [CACHE_PREFIX, version])
	var target_name := target.get_file()
	DirAccess.make_dir_recursive_absolute(cache_directory())
	for name in DirAccess.get_files_at(cache_directory()):
		if name.begins_with(CACHE_PREFIX) and name != target_name:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(cache_directory().path_join(name)))
	if not FileAccess.file_exists(target):


		var tmp := cache_directory().path_join("_seed_copy_%d.sqlite" % OS.get_process_id())
		var out := FileAccess.open(tmp, FileAccess.WRITE)
		if out == null:
			push_error("cannot write the cached seed: %s" % tmp)
			return ""
		out.store_buffer(FileAccess.get_file_as_bytes(SEED_PATH))
		out.close()
		if not FileAccess.file_exists(target):
			if DirAccess.rename_absolute(
				ProjectSettings.globalize_path(tmp),
				ProjectSettings.globalize_path(target)
			) != OK and not FileAccess.file_exists(target):
				push_error("cannot publish the cached seed: %s" % target)
				DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
				return ""
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return target


static func get_db() -> SQLite:
	if _db != null:
		return _db
	var path := ensure_cache()
	if path == "":
		return null
	var db := SQLite.new()
	db.path = path
	db.foreign_keys = true
	if not db.open_db():
		push_error("cannot open the cached seed: %s" % db.error_message)
		return null
	_db = db
	_open_path = path
	return _db

static func close() -> void:
	if _db != null:
		_db.close_db()
	_db = null
	_open_path = ""
	db_epoch += 1
	defer_schedule = false
	forget_tables()


static func open_path(path: String) -> bool:
	if path == "" or not FileAccess.file_exists(path):
		push_error("save database is missing: %s" % path)
		return false
	close()
	var db := SQLite.new()
	db.path = path
	db.foreign_keys = true
	if not db.open_db():
		push_error("cannot open the save: %s" % db.error_message)
		return false
	_db = db
	_open_path = path
	db_epoch += 1
	return true


static func rows(sql: String, bindings: Array = []) -> Array:
	var db := get_db()
	if db == null:
		return []
	query_count += 1
	if trace_enabled:
		trace_log.append(sql)
	var ok: bool = db.query(sql) if bindings.is_empty() else db.query_with_bindings(sql, bindings)
	if not ok:
		push_error("seed query failed: %s (%s)" % [sql, db.error_message])
		return []
	var out: Array = []
	for row in db.query_result:
		var clean := {}
		for key in row:
			clean[str(key)] = row[key]
		out.append(clean)
	return out

static func row(sql: String, bindings: Array = []) -> Dictionary:
	var found := rows(sql, bindings)
	return found[0] if not found.is_empty() else {}


static func execute(sql: String, bindings: Array = []) -> bool:
	var db := get_db()
	if db == null:
		return false
	query_count += 1
	if trace_enabled:
		trace_log.append(sql)
	if not db.query_with_bindings(sql, bindings):
		push_error("seed write failed: %s (%s)" % [sql, db.error_message])
		return false
	var head := sql.strip_edges().to_upper()
	if head.begins_with("SAVEPOINT "):
		_savepoints += 1
	elif head.begins_with("RELEASE "):
		_savepoints = maxi(_savepoints - 1, 0)
	write_stamp += 1
	if _schema_change(sql):
		forget_tables()
	EntitySearch.invalidate()
	return true

static func record_external_query(sql := "") -> void:
	query_count += 1
	if trace_enabled:
		trace_log.append(sql)


static func insert_many(table: String, columns: Array, rows: Array,
		conflict_mode := "") -> bool:
	if table == "" or columns.is_empty() or rows.is_empty():
		return true
	var db := get_db()
	if db == null:
		return false
	var verb := "INSERT" if conflict_mode == "" else "INSERT OR " + conflict_mode
	var cols := ", ".join(PackedStringArray(columns))
	var group := "(%s)" % _placeholders(columns.size())
	var per := maxi(1, 900 / maxi(columns.size(), 1))
	var outer := _depth == 0 and _savepoints == 0
	if outer:
		db.query_with_bindings("BEGIN TRANSACTION;", [])
	var ok := true
	var i := 0
	while i < rows.size():
		var stop := mini(i + per, rows.size())
		var groups := PackedStringArray()
		var bindings: Array = []
		for r in range(i, stop):
			groups.append(group)
			bindings.append_array(rows[r])
		var sql := "%s INTO %s (%s) VALUES %s;" % [verb, table, cols, ", ".join(groups)]
		query_count += 1
		if not db.query_with_bindings(sql, bindings):
			push_error("insert_many failed: %s (%s)" % [table, db.error_message])
			ok = false
			break
		i = stop
	if not ok:
		if outer:
			db.query_with_bindings("ROLLBACK;", [])
		return false
	if outer:
		db.query_with_bindings("COMMIT;", [])
	write_stamp += 1
	EntitySearch.invalidate()
	return true


static func update_many(sql: String, bindings_list: Array) -> bool:
	if bindings_list.is_empty():
		return true
	var db := get_db()
	if db == null:
		return false
	var outer := _depth == 0 and _savepoints == 0
	if outer:
		db.query_with_bindings("BEGIN TRANSACTION;", [])
	for batch in bindings_list:
		query_count += 1
		if not db.query_with_bindings(sql, batch):
			push_error("update_many failed: %s (%s)" % [sql, db.error_message])
			if outer:
				db.query_with_bindings("ROLLBACK;", [])
			return false
	if outer:
		db.query_with_bindings("COMMIT;", [])
	write_stamp += 1
	EntitySearch.invalidate()
	return true


static func select_in(base_sql: String, column: String, ids: Array, tail := "") -> Array:
	var out: Array = []
	if ids.is_empty():
		return out
	var i := 0
	while i < ids.size():
		var stop := mini(i + BATCH_LIMIT, ids.size())
		var chunk: Array = ids.slice(i, stop)
		var sql := "%s %s IN (%s)%s" % [base_sql, column, _placeholders(chunk.size()), tail]
		out.append_array(rows(sql, chunk))
		i = stop
	return out


static func _placeholders(count: int) -> String:
	var parts := PackedStringArray()
	for i in range(count):
		parts.append("?")
	return ",".join(parts)


static func transaction(sql: String) -> bool:
	if sql.begins_with("BEGIN"):
		_depth += 1
		return true if _depth > 1 else execute(sql)
	if sql.begins_with("ROLLBACK"):
		_depth = 0
		return execute(sql)
	var outer := _depth <= 1
	_depth = maxi(_depth - 1, 0)
	return execute(sql) if outer else true


static func reset() -> void:
	close()
	_depth = 0
	_savepoints = 0

static func current_path() -> String:
	return _open_path


static func table_exists(name: String) -> bool:
	if name == "" or get_db() == null:
		return false
	var key := "%s:%d" % [current_path(), db_epoch]
	if key != _tables_key:
		_tables.clear()
		_tables_key = key
		for r in rows("SELECT name FROM sqlite_master WHERE type = 'table';"):
			_tables[str(r.get("name", ""))] = true
	return _tables.has(name)


static func _schema_change(sql: String) -> bool:
	var head := sql.strip_edges(true, false).to_upper()
	return head.begins_with("CREATE") or head.begins_with("DROP") or head.begins_with("ALTER")


static func forget_tables() -> void:
	_tables.clear()
	_tables_key = ""
