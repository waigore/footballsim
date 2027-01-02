class_name EntitySearch
extends RefCounted


const CAP := 8
const ALL := ""

const CLUB := "club"
const PLAYER := "player"
const MANAGER := "manager"
const LEAGUE := "league"
const CUP := "cup"

const TYPES := [CLUB, PLAYER, MANAGER, LEAGUE, CUP]
const TYPE_LABELS := {
	CLUB: "CLUB", PLAYER: "PLAYER", MANAGER: "MANAGER", LEAGUE: "LEAGUE", CUP: "CUP",
}
const PREFIXES := EntitySearchText.PREFIXES

const BAND_EXACT := EntitySearchText.BAND_EXACT
const BAND_PREFIX := EntitySearchText.BAND_PREFIX
const BAND_SHORT := EntitySearchText.BAND_SHORT
const BAND_ANY := EntitySearchText.BAND_ANY
const BAND_NONE := EntitySearchText.BAND_NONE

const FREE_AGENT := "FREE AGENT"
const UNEMPLOYED := "UNEMPLOYED"
const RETIRED := "RETIRED"

static var _rows: Array = []
static var _path := ""
static var _stamp := -1
static var _dirty := true
static var _types: Array = []
static var _names: Array = []
static var _shorts: Array = []
static var _abbrs: Array = []
static var _full_names: Array = []
static var _hay: Array = []
static var _ranks: Array = []
static var _ids: Array = []


static func invalidate() -> void:
	_dirty = true


static func stale() -> bool:
	return _dirty


static func fold(text: String) -> String:
	return EntitySearchText.fold(text)


static func collapse(text: String) -> String:
	return EntitySearchText.collapse(text)


static func parse(query: String) -> Dictionary:
	return EntitySearchText.parse(query)


static func band_of(query: String, name: String, short: String, abbr: String,
		full_name: String = "") -> int:
	return EntitySearchText.band_of(query, name, short, abbr, full_name)


static func band_prefold(q: String, name: String, short: String, abbr: String,
		full_name: String = "") -> int:
	return EntitySearchText.band_prefold(q, name, short, abbr, full_name)


static func band_hay(q: String, hay: String, name: String, short: String,
		abbr: String, full_name: String = "") -> int:
	return EntitySearchText.band_hay(q, hay, name, short, abbr, full_name)


static func matches(haystacks: Array, query: String) -> bool:
	return EntitySearchText.matches(haystacks, query)


static func run(query: String, type_filter: String = ALL, cap: int = CAP) -> Array:
	var surface := "overlay:search"
	QueryMeter.begin(surface)
	var out := _run(query, type_filter, cap)
	QueryMeter.end(surface)
	return out


static func _run(query: String, type_filter: String, cap: int) -> Array:
	ensure()
	if cap <= 0:
		return []
	if EntitySearchText.collapse(query) == "":
		return []
	var read := EntitySearchText.parse(query)
	var text := str(read["text"])
	var wanted: String = type_filter if type_filter != ALL else str(read["type"])
	if text == "" and wanted == ALL:
		return []
	var q := EntitySearchText.fold(text)
	var any_mode := text == ""
	var count_n := _rows.size()
	var best: Array = []
	for i in range(count_n):
		if wanted != ALL and str(_types[i]) != wanted:
			continue
		var band: int = BAND_ANY if any_mode else EntitySearchText.band_hay(q, str(_hay[i]),
			str(_names[i]), str(_shorts[i]), str(_abbrs[i]), str(_full_names[i]))
		if band == BAND_NONE:
			continue
		if best.size() >= cap and not _ahead(band, _names[i], _ranks[i], _ids[i],
				best[best.size() - 1], any_mode):
			continue
		_insert(best, [band, _names[i], _ranks[i], _ids[i], i], cap, any_mode)
	var out: Array = []
	for pick in best:
		var row: Dictionary = (_rows[int(pick[4])] as Dictionary).duplicate()
		row["band"] = int(pick[0])
		row["matched_full_name"] = _matched_full_name(row, q, any_mode)
		out.append(row)
	return out


static func _matched_full_name(row: Dictionary, q: String, any_mode: bool) -> bool:
	if str(row.get("type", "")) != PLAYER or any_mode:
		return false
	var full := str(row.get("f_full_name", ""))
	var name := str(row.get("f_name", ""))
	if full == "" or full == name:
		return false
	return EntitySearchText.field_band(q, full) < EntitySearchText.field_band(q, name)


static func _ahead(band: int, name: Variant, rank: int, id: Variant, row: Array,
		any_mode: bool) -> bool:
	if not any_mode and band != int(row[0]):
		return band < int(row[0])
	if str(name) != str(row[1]):
		return str(name) < str(row[1])
	if rank != int(row[2]):
		return rank < int(row[2])
	return str(id) < str(row[3])


static func _insert(best: Array, entry: Array, cap: int, any_mode: bool) -> void:
	var low := 0
	var high := best.size()
	while low < high:
		var mid := (low + high) >> 1
		if _ahead(int(entry[0]), entry[1], int(entry[2]), entry[3], best[mid], any_mode):
			high = mid
		else:
			low = mid + 1
	best.insert(low, entry)
	if best.size() > cap:
		best.remove_at(best.size() - 1)


static func ensure() -> void:
	var path := PLDatabase.current_path()
	if not _dirty and path == _path and PLDatabase.write_stamp == _stamp and not _rows.is_empty():
		return
	_path = path
	_stamp = PLDatabase.write_stamp
	_dirty = false
	_rows = EntitySearchIndex.build()
	_types.clear()
	_names.clear()
	_shorts.clear()
	_abbrs.clear()
	_full_names.clear()
	_hay.clear()
	_ranks.clear()
	_ids.clear()
	for row in _rows:
		var item: Dictionary = row
		_types.append(str(item["type"]))
		_names.append(str(item["f_name"]))
		_shorts.append(str(item["f_short"]))
		_abbrs.append(str(item["f_abbr"]))
		_full_names.append(str(item.get("f_full_name", "")))
		_hay.append(str(item["f_hay"]))
		_ranks.append(int(item["type_rank"]))
		_ids.append(str(item["id"]))


static func count() -> int:
	ensure()
	return _rows.size()


static func row_for(type: String, id: String) -> Dictionary:
	ensure()
	for stored in _rows:
		var row: Dictionary = stored
		if str(row["type"]) == type and str(row["id"]) == id:
			return row.duplicate()
	return {}


static func clubs(query: String, exclude: Array = [], cap: int = CAP) -> Array:
	var out: Array = []
	for hit in run(query, CLUB, cap):
		var club_id := str(hit["id"])
		if exclude.has(club_id):
			continue
		out.append({"id": club_id, "name": str(hit["label"]), "abbr": str(hit["abbr"]),
			"caption": str(hit["caption"])})
		if out.size() >= cap:
			break
	return out


static func players(query: String, exclude: Array = [], cap: int = CAP) -> Array:
	var out: Array = []
	for hit in run(query, PLAYER, cap):
		var player_id := str(hit["id"])
		if exclude.has(player_id):
			continue
		out.append({"id": player_id, "name": str(hit["label"]),
			"full_name": str(hit.get("full_name", "")),
			"matched_full_name": bool(hit.get("matched_full_name", false)),
			"abbr": str(hit["abbr"]), "caption": str(hit["caption"])})
		if out.size() >= cap:
			break
	return out
