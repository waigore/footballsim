class_name LeagueSaveVacuum
extends RefCounted


static func start(path: String, sqls: Array = [], do_vacuum: bool = true) -> Thread:
	var thread := Thread.new()
	thread.start(vacuum.bind(path, sqls, do_vacuum))
	return thread


static func vacuum(path: String, sqls: Array = [], do_vacuum: bool = true) -> bool:
	var db := SQLite.new()
	db.path = path
	if not db.open_db():
		return false
	var ok := true
	if do_vacuum:
		ok = db.query("VACUUM;")
	for raw in sqls:
		var sql := str(raw)
		if sql == "":
			continue
		if not db.query_with_bindings(sql, []):
			ok = false
	db.close_db()
	return ok
