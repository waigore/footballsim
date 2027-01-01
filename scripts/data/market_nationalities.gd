class_name MarketNationalities
extends RefCounted


const PATH := "res://data/nationalities.json"
const STATELESS := "Stateless"


const ALIASES := {
	"french guiana": "guyana",
	"comoros islands": "comoros",
	"turkey": "türkiye",
}

static var _doc: Dictionary = {}
static var _by_name: Dictionary = {}
static var _by_code: Dictionary = {}
static var _stateless: Dictionary = {}


static func doc() -> Dictionary:
	if not _doc.is_empty():
		return _doc
	var text := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	_doc = parsed if parsed is Dictionary else {}
	_index()
	return _doc


static func _index() -> void:
	_by_name = {}
	_by_code = {}
	for raw in doc().get("rows", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var code := str(row.get("code", ""))
		_by_name[str(row.get("name", "")).to_lower()] = row
		if code != "":
			_by_code[code.to_lower()] = row
		if code == "" and str(row.get("name", "")) == STATELESS:
			_stateless = row
	for alias in ALIASES:
		var target := str(ALIASES[alias])
		if _by_name.has(target):
			_by_name[alias] = _by_name[target]


static func rows() -> Array:
	doc()
	var out: Array = []
	for raw in _doc.get("rows", []):
		if raw is Dictionary:
			out.append(raw)
	out.sort_custom(func(a, b): return str((a as Dictionary).get("name", "")) \
		< str((b as Dictionary).get("name", "")))
	return out


static func row_of(nationality: String) -> Dictionary:
	doc()
	var key := nationality.strip_edges()
	if key == "":
		return _stateless
	var found: Variant = _by_name.get(key.to_lower(), null)
	if found is Dictionary:
		return found
	found = _by_code.get(key.to_lower(), null)
	return found if found is Dictionary else {}


static func code_of(nationality: String) -> String:
	return str(row_of(nationality).get("code", ""))


static func known(nationality: String) -> bool:
	if nationality.strip_edges() == "":
		return false
	return not row_of(nationality).is_empty()


static func same(nationality: String, other: String) -> bool:
	var a := row_of(nationality)
	var b := row_of(other)
	if a.is_empty() or b.is_empty():
		return nationality.strip_edges() == other.strip_edges()
	return a == b


static func association_of(nationality: String) -> String:
	return str(row_of(nationality).get("association", ""))


static func is_eu(nationality: String) -> bool:
	return bool(row_of(nationality).get("eu", false))


static func treaty_group(group: String) -> Array:
	var map: Variant = doc().get("treaty", {})
	if map is Dictionary:
		var codes: Variant = (map as Dictionary).get(group, [])
		return codes if codes is Array else []
	return []


static func exempt(nationality: String, association: String) -> bool:
	var row := row_of(nationality)
	if row.is_empty():
		return false
	var code := str(row.get("code", ""))
	if code != "" and code == association:
		return true
	var map: Variant = doc().get("exempt", {})
	if not (map is Dictionary):
		return false
	var groups: Variant = (map as Dictionary).get(association, [])
	if not (groups is Array):
		return false
	for group in groups:
		var key := str(group)
		if key == code or treaty_group(key).has(code):
			return true
	return false


static func is_home_nation(nationality: String) -> bool:
	return bool(row_of(nationality).get("home", false))


static func permit_floor(association: String) -> int:
	var table: Variant = doc().get("permit_min_ovr", {})
	if table is Dictionary:
		return int((table as Dictionary).get(association, 0))
	return 0


static func display(nationality: String) -> String:
	var row := row_of(nationality)
	if row.is_empty():
		return nationality.strip_edges() if nationality.strip_edges() != "" else STATELESS
	return str(row.get("name", nationality))


static func label(nationality: String) -> String:
	var trimmed := nationality.strip_edges()
	if trimmed == "":
		return STATELESS
	var row := row_of(trimmed)
	if row.is_empty():
		return trimmed
	var name := str(row.get("name", ""))
	var code := str(row.get("code", ""))
	if code == "":
		return name if name != "" else STATELESS
	return "%s (%s)" % [name, code]
