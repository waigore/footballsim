class_name LeagueSave
extends RefCounted


const DEFAULT_DIR := "user://saves"
const EXT := ".sqlite"
const SCHEMA_VERSION := 27
const MIN_MIGRATE_VERSION := 26
const NEW_SAVE_MESSAGE := "This save predates the day-by-day clock. Start a new league."


static var dir := DEFAULT_DIR
static var current: LeagueSave = null

var slug := ""
var path := ""
var meta: Dictionary = {}


var rules: Dictionary = {}
var rules_by: Dictionary = {}

var actives: Array = []
static var last_error: String = "":
	get:
		return LeagueSaveErrors.last
	set(value):
		LeagueSaveErrors.last = value


static func create(name: String, rules: Dictionary, seed: int = 0,
		competitions: Array = ["PL"]) -> LeagueSave:
	return LeagueSaveBoot.create(name, rules, seed, competitions)


static func open(slug_or_path: String) -> LeagueSave:
	return LeagueSaveBoot.open(slug_or_path)


static func close() -> void:
	LeagueSaveBoot.close()


func ensure_open() -> bool:
	if PLDatabase.current_path() == path and PLDatabase.get_db() != null:
		return true
	if not PLDatabase.open_path(path):
		return false
	PLRepository.shared().invalidate()
	return true

func read_meta() -> Dictionary:
	if not ensure_open():
		return {}
	var out := {}
	for row in PLDatabase.rows("SELECT key, value FROM save_meta;"):
		out[str(row["key"])] = str(row["value"])
	return out

func put_meta(key: String, value: String) -> bool:
	if not ensure_open():
		return false
	var ok := PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES (?, ?) "
		+ "ON CONFLICT(key) DO UPDATE SET value = excluded.value;",
		[key, value],
	)
	if ok:
		meta[key] = value
	return ok


func touch() -> bool:
	return LeagueSavePersist.touch(self)


func write_copy(name: String) -> String:
	return LeagueSavePersist.write_copy(self, name)


func name() -> String:
	return LeagueSaveMeta.display_name(self)


func season_label() -> String:
	return LeagueSaveMeta.season_label(self)


func matchday() -> int:
	return LeagueSaveMeta.matchday(self)


func theme_ready() -> bool:
	return LeagueSaveMeta.theme_ready(self)


func set_season(index: int, label: String) -> bool:
	return LeagueSaveMeta.set_season(self, index, label)


func set_matchday(value: int) -> void:
	LeagueSaveMeta.set_matchday(self, value)


func season_index() -> int:
	return int(str(meta.get("season_index", "0")))


func status() -> String:
	return str(meta.get("status", "in_progress"))

func set_status(value: String) -> void:
	put_meta("status", value)

func current_date() -> String:
	return str(meta.get("current_date", ""))

func set_date(value: String) -> bool:
	return put_meta("current_date", value)


func competition_ids() -> Array:
	return actives.duplicate()


func rules_for(competition_id: String) -> Dictionary:
	if rules_by.has(competition_id):
		return rules_by[competition_id]
	return rules


func reload() -> void:
	if not ensure_open():
		return
	meta = read_meta()
	actives = LeagueSaveSchema.valid(LeagueSaveSchema.active_from_disk())
	rules_by = LeagueRules.read_all()
	if not actives.is_empty():
		rules = rules_for(str(actives[0]))
