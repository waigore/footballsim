class_name SeasonFastCache
extends RefCounted


static var _caches: Dictionary = {}


var path := ""
var cache: SeasonMidseasonCache = null
var chunks: Array = []
var chunk_index := 0
var primed := false
var ready := false
var signature := ""


static func acquire(save: LeagueSave) -> SeasonFastCache:
	if save == null or not save.ensure_open():
		return null
	var key := save.path
	var want := _signature(save)
	if _caches.has(key):
		var current: Variant = _caches[key]
		if current is SeasonFastCache and (current as SeasonFastCache).signature == want:
			return current as SeasonFastCache
		_drop(key)
	var fresh := SeasonFastCache.new()
	fresh.path = key
	fresh.signature = want
	fresh.cache = SeasonMidseasonCache.new()
	fresh.cache.install_repo = false
	_caches[key] = fresh
	return fresh


static func invalidate(save_path: String = "") -> void:
	if save_path == "":
		for key in _caches.keys():
			_drop(str(key))
		return
	_drop(save_path)


static func reset() -> void:
	for key in _caches.keys():
		_drop(str(key))
	_caches.clear()


static func _signature(save: LeagueSave) -> String:
	var gen := str(save.meta.get("fast_roster_gen", "0"))
	if PLDatabase.get_db() != null and PLDatabase.table_exists("save_meta"):
		gen = str(PLDatabase.row(
			"SELECT value FROM save_meta WHERE key = 'fast_roster_gen';").get("value", "0"))
	return gen + "|" + ",".join(PackedStringArray(save.fast_competition_ids()))


static func _drop(key: String) -> void:
	if not _caches.has(key):
		return
	var entry: Variant = _caches[key]
	_caches.erase(key)
	if not entry is SeasonFastCache:
		return
	var cache: SeasonMidseasonCache = (entry as SeasonFastCache).cache
	if cache == null:
		return
	for comp in cache._comps.keys():
		PoissonModel._means_cache.erase(key + "|" + str(comp))
	cache.clubs.clear()
	cache.stubs.clear()
	cache.attrs.clear()
	cache.means.clear()


func step_load(save: LeagueSave, budget_usec: int = 0) -> bool:
	if ready:
		return true
	if not primed:
		primed = true
		var ids := SeasonMidseasonCache.club_ids(save.fast_competition_ids(), save)
		chunks = cache.prepare(ids)
		chunk_index = 0
	var started := Time.get_ticks_usec()
	while true:
		if cache.has_pending():
			cache.process_pending(SeasonMidseasonCache.PROCESS_STEP)
		elif chunk_index < chunks.size():
			cache.fetch_chunk(chunks[chunk_index])
			chunk_index += 1
		else:
			cache.process_pending(0)
			cache.finish()
			ready = true
			chunks = []
			chunk_index = 0
			return true
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			return false
		if ready:
			return true
	return false


func loaded() -> bool:
	return ready
