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
const PREFIXES := {
	"club": CLUB, "team": CLUB, "player": PLAYER, "manager": MANAGER,
	"league": LEAGUE, "cup": CUP,
}

const BAND_EXACT := 0
const BAND_PREFIX := 1
const BAND_SHORT := 2
const BAND_ANY := 3
const BAND_NONE := 9

const FREE_AGENT := "FREE AGENT"
const UNEMPLOYED := "UNEMPLOYED"
const RETIRED := "RETIRED"

const FOLD_CHARS := {
	"à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a", "ā": "a", "ă": "a",
	"ą": "a", "æ": "ae", "ç": "c", "ć": "c", "č": "c", "ĉ": "c", "ċ": "c",
	"ď": "d", "đ": "d", "ð": "d", "è": "e", "é": "e", "ê": "e", "ë": "e",
	"ē": "e", "ė": "e", "ę": "e", "ě": "e", "ĝ": "g", "ğ": "g", "ġ": "g",
	"ħ": "h", "ì": "i", "í": "i", "î": "i", "ï": "i", "ī": "i", "į": "i",
	"ı": "i", "ĵ": "j", "ł": "l", "ľ": "l", "ñ": "n", "ń": "n", "ň": "n",
	"ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o", "ø": "o", "ō": "o",
	"ő": "o", "œ": "oe", "ř": "r", "ś": "s", "š": "s", "ş": "s", "ș": "s",
	"ß": "ss", "ť": "t", "ţ": "t", "ț": "t", "þ": "th", "ù": "u", "ú": "u",
	"û": "u", "ü": "u", "ū": "u", "ů": "u", "ű": "u", "ý": "y", "ÿ": "y",
	"ź": "z", "ż": "z", "ž": "z", "’": "'",
}

static var _rows: Array = []
static var _path := ""
static var _stamp := -1
static var _dirty := true
static var _fold_cache := {}
static var _types: Array = []
static var _names: Array = []
static var _shorts: Array = []
static var _abbrs: Array = []
static var _hay: Array = []
static var _ranks: Array = []
static var _ids: Array = []


static func invalidate() -> void:
	_dirty = true


static func stale() -> bool:
	return _dirty


static func fold(text: String) -> String:
	var key := text.to_lower()
	if _fold_cache.has(key):
		return str(_fold_cache[key])
	var out := ""
	for i in range(key.length()):
		out += str(FOLD_CHARS.get(key.substr(i, 1), key.substr(i, 1)))
	_fold_cache[key] = out
	return out


static func collapse(text: String) -> String:
	var out: Array = []
	for part in text.strip_edges().split(" ", false):
		if str(part) != "":
			out.append(str(part))
	return " ".join(PackedStringArray(out))


static func parse(query: String) -> Dictionary:
	var text := collapse(query)
	var cut := text.find(":")
	if cut > 0:
		var head := fold(text.substr(0, cut))
		if PREFIXES.has(head):
			return {"type": str(PREFIXES[head]), "text": collapse(text.substr(cut + 1))}
	return {"type": ALL, "text": text}


static func band_of(query: String, name: String, short: String, abbr: String) -> int:
	var q := fold(collapse(query))
	if q == "":
		return BAND_NONE
	var wide: Array = [fold(name), fold(short)]
	if wide.has(q) or fold(abbr) == q:
		return BAND_EXACT
	if str(wide[0]).begins_with(q) or str(wide[1]).begins_with(q):
		return BAND_PREFIX
	if fold(abbr).begins_with(q):
		return BAND_SHORT
	for field in [wide[0], wide[1], fold(abbr)]:
		if str(field).find(q) >= 0:
			return BAND_ANY
	return BAND_NONE


static func band_prefold(q: String, name: String, short: String, abbr: String) -> int:
	if q == "":
		return BAND_NONE
	if name == q or short == q or abbr == q:
		return BAND_EXACT
	if name.begins_with(q) or short.begins_with(q):
		return BAND_PREFIX
	if abbr.begins_with(q):
		return BAND_SHORT
	if name.find(q) >= 0 or short.find(q) >= 0 or abbr.find(q) >= 0:
		return BAND_ANY
	return BAND_NONE


static func band_hay(q: String, hay: String, name: String, short: String,
		abbr: String) -> int:
	if q == "":
		return BAND_NONE
	if hay.find(q) < 0:
		return BAND_NONE
	return band_prefold(q, name, short, abbr)


static func matches(haystacks: Array, query: String) -> bool:
	var q := fold(collapse(query))
	if q == "":
		return false
	for hay in haystacks:
		if fold(str(hay)).find(q) >= 0:
			return true
	return false


static func run(query: String, type_filter: String = ALL, cap: int = CAP) -> Array:
	ensure()
	if cap <= 0:
		return []
	if collapse(query) == "":
		return []
	var read := parse(query)
	var text := str(read["text"])
	var wanted: String = type_filter if type_filter != ALL else str(read["type"])
	if text == "" and wanted == ALL:
		return []
	var q := fold(text)
	var any_mode := text == ""
	var count_n := _rows.size()
	var best: Array = []
	for i in range(count_n):
		if wanted != ALL and str(_types[i]) != wanted:
			continue
		var band: int = BAND_ANY if any_mode else band_hay(q, str(_hay[i]),
			str(_names[i]), str(_shorts[i]), str(_abbrs[i]))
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
		out.append(row)
	return out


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
	_rows = _build()
	_types.clear()
	_names.clear()
	_shorts.clear()
	_abbrs.clear()
	_hay.clear()
	_ranks.clear()
	_ids.clear()
	for row in _rows:
		var item: Dictionary = row
		_types.append(str(item["type"]))
		_names.append(str(item["f_name"]))
		_shorts.append(str(item["f_short"]))
		_abbrs.append(str(item["f_abbr"]))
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


static func _build() -> Array:
	var out: Array = []
	var cups := _cup_ids()
	var names := {}
	for row in PLDatabase.rows("SELECT id, name, short_name, country FROM competition ORDER BY id;"):
		var cid := str(row.get("id", ""))
		if cid == "":
			continue
		names[cid] = str(row.get("short_name", cid))
		var comp_type: String = CUP if cups.has(cid) else LEAGUE
		out.append(_row(comp_type, cid, str(row.get("name", cid)),
			str(row.get("short_name", "")), "", "", str(row.get("country", ""))))
	var abbrs := {}
	for row in PLDatabase.rows(
			"SELECT id, name, short, abbr, nickname, competition_id FROM club ORDER BY id;"):
		var club_id := str(row.get("id", ""))
		abbrs[club_id] = str(row.get("abbr", ""))
		out.append(_row(CLUB, club_id, str(row.get("name", "")), str(row.get("short", "")),
			str(row.get("abbr", "")), str(row.get("nickname", "")),
			str(names.get(str(row.get("competition_id", "")), ""))))
	_player_rows(out, abbrs)
	_manager_rows(out, abbrs)
	return out


static func _player_rows(out: Array, abbrs: Dictionary) -> void:
	for row in PLDatabase.rows("SELECT id, name, club_id, pos FROM player ORDER BY id;"):
		var club_id := str(row.get("club_id", ""))
		var abbr := str(abbrs.get(club_id, ""))
		var caption: String = FREE_AGENT if club_id == "" else \
			"%s · %s" % [abbr, str(row.get("pos", ""))]
		out.append(_row(PLAYER, str(row.get("id", "")), str(row.get("name", "")), abbr,
			str(row.get("pos", "")), "", caption))


static func _manager_rows(out: Array, abbrs: Dictionary) -> void:
	if not JobPeople.available():
		return
	var seats := {}
	for row in PLDatabase.rows(
			"SELECT club_id, state, manager_id, caretaker_id FROM club_seat;"):
		var seated := str(row.get("manager_id", ""))
		if seated == "" and str(row.get("state", "")) == "vacant":
			seated = str(row.get("caretaker_id", ""))
		if seated != "":
			seats[seated] = str(row.get("club_id", ""))
	for row in PLDatabase.rows(
			"SELECT manager_id, name, status FROM manager ORDER BY manager_id;"):
		var manager_id := str(row.get("manager_id", ""))
		var status := str(row.get("status", ""))
		var caption: String = RETIRED if status == "retired" else UNEMPLOYED
		if seats.has(manager_id):
			caption = str(abbrs.get(str(seats[manager_id]), ""))
		out.append(_row(MANAGER, manager_id, str(row.get("name", "")), status, "", "",
			caption))


static func _row(type: String, id: String, name: String, short: String, abbr: String,
		nickname: String, caption: String) -> Dictionary:
	return {"type": type, "id": id, "name": name, "short": short, "abbr": abbr,
		"nickname": nickname, "label": name, "caption": caption,
		"f_name": fold(name), "f_short": fold(short), "f_abbr": fold(abbr),
		"f_hay": fold("%s %s %s" % [name, short, abbr]),
		"type_rank": TYPES.find(type)}


static func _cup_ids() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY id;"):
		var rules: Variant = row.get("rules", "{}")
		var parsed: Variant = rules if rules is Dictionary else JSON.parse_string(str(rules))
		if not parsed is Dictionary:
			continue
		var kind := str((parsed as Dictionary).get("kind", "league"))
		if kind == "cup" or kind == "supercup":
			out[str(row.get("id", ""))] = true
	return out
