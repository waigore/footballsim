class_name WikiSquadColumns
extends RefCounted


const PINNED := ["num", "player"]
const CORE_IDS := ["num", "player", "pos", "nat", "age", "ovr", "cond", "avg5"]
const REG_IDS := ["reg", "note", "status"]
const FACE_OUTFIELD := ["pac", "sho", "pas", "dri", "def", "phy"]
const FACE_KEEPER := ["div", "han", "kic", "ref", "spd"]
const EXTRAS_IDS := ["pot", "wf", "sm", "rep"]
const SEASON_IDS := ["apps", "gls", "ast", "yc", "rc"]
const CONTRACT_IDS := ["wage", "expires"]
const DEFAULT_IDS := ["num", "player", "pos", "nat", "age", "ovr", "cond", "avg5",
	"reg", "note", "status"]
const PRESET_NAMES := ["Default", "Face Stats", "All Attributes"]

const DETAIL_HEADS := {
	"dribbling": "DRB", "sprint_speed": "SPR",
	"gk_diving": "G-DIV", "gk_handling": "G-HAN", "gk_kicking": "G-KIC",
	"gk_positioning": "G-POS", "gk_reflexes": "G-REF",
}

const EXTRA_FIELDS := {
	"pot": "potential", "wf": "weak_foot", "sm": "skill_moves",
	"rep": "international_reputation",
}

const SEASON_FIELDS := {
	"apps": "apps", "gls": "goals", "ast": "assists", "yc": "yellow", "rc": "red",
}

static var _specs: Dictionary = {}
static var _order: Array = []


static func _ensure() -> void:
	if not _specs.is_empty():
		return
	_base_columns()
	for key in FACE_OUTFIELD:
		_add(str(key), str(key).to_upper(), "face", "face", "num", 44.0, "out")
	for key in FACE_KEEPER:
		_add(str(key), str(key).to_upper(), "face", "glove", "num", 44.0, "gk")
	for group in AttrView.GROUPS:
		for key in group[1]:
			var id := str(key)
			var head := str(DETAIL_HEADS.get(id, AttrView.short(id)))
			_add(id, head, "detail", "sub", "num", 44.0, "out", str(group[0]))
	for key in AttrView.KEEPER_GROUP[1]:
		var id := str(key)
		var head := str(DETAIL_HEADS.get(id, AttrView.short(id)))
		_add(id, head, "detail", "sub", "num", 46.0, "gk", str(AttrView.KEEPER_GROUP[0]))
	for id in EXTRAS_IDS:
		_add(str(id), str(id).to_upper(), "extras", "extra", "num", 44.0, "both")
	for id in SEASON_IDS:
		_add(str(id), str(id).to_upper(), "season", "season", "num", 48.0, "both")
	_add("wage", "WAGE", "contract", "contract", "num", 86.0, "both")
	_add("expires", "EXPIRES", "contract", "contract", "num", 88.0, "both")


static func _base_columns() -> void:
	_add("num", "#", "core", "core", "text", 36.0, "both")
	_add("player", "PLAYER", "core", "core", "text", 148.0, "both")
	_add("pos", "POS", "core", "core", "text", 44.0, "both")
	_add("nat", "NAT", "core", "core", "nat", 74.0, "both")
	_add("age", "AGE", "core", "core", "num", 42.0, "both")
	_add("ovr", "OVR", "core", "core", "num", 46.0, "both")
	_add("cond", "COND", "core", "core", "cond", 66.0, "both")
	_add("avg5", "AVG 5", "core", "core", "avg", 54.0, "both")
	_add("reg", "REG", "reg", "core", "text", 108.0, "both")
	_add("note", "NOTE", "reg", "core", "text", 180.0, "both")
	_add("status", "STATUS", "reg", "core", "text", 112.0, "both")


static func _add(id: String, head: String, group: String, source: String, kind: String,
		width: float, role: String, sub_group: String = "") -> void:
	_specs[id] = {
		"id": id, "head": head, "group": group, "source": source, "kind": kind,
		"width": width, "role": role, "sub_group": sub_group,
	}
	_order.append(id)


static func all_ids() -> Array:
	_ensure()
	return _order.duplicate()


static func spec(id: String) -> Dictionary:
	_ensure()
	return _specs.get(id, {})


static func head_of(id: String) -> String:
	return str(spec(id).get("head", ""))


static func preset_names() -> Array:
	return PRESET_NAMES.duplicate()


static func preset_columns(name: String) -> Array:
	_ensure()
	match name:
		"Default":
			return DEFAULT_IDS.duplicate()
		"Face Stats":
			var face: Array = CORE_IDS.duplicate()
			face.append_array(FACE_OUTFIELD)
			face.append_array(FACE_KEEPER)
			return face
		"All Attributes":
			var ids: Array = CORE_IDS.duplicate()
			ids.append_array(REG_IDS)
			ids.append_array(FACE_OUTFIELD)
			ids.append_array(FACE_KEEPER)
			for detail in _order:
				if str(_specs[detail]["group"]) == "detail":
					ids.append(str(detail))
			ids.append_array(EXTRAS_IDS)
			return ids
	return []


static func default_state() -> Dictionary:
	return {"columns": DEFAULT_IDS.duplicate(), "forced": []}


static func preset_of(state: Dictionary) -> String:
	for name in PRESET_NAMES:
		var cols: Array = preset_columns(str(name))
		if _same(cols, state.get("columns", [])) and (state.get("forced", []) as Array).is_empty():
			return str(name).to_upper()
	return "CUSTOM"


static func _same(a: Array, b: Variant) -> bool:
	if not (b is Array):
		return false
	var other: Array = b
	if a.size() != other.size():
		return false
	for i in range(a.size()):
		if str(a[i]) != str(other[i]):
			return false
	return true


static func normalize(raw: Variant) -> Dictionary:
	_ensure()
	if not (raw is Dictionary):
		return default_state()
	var doc: Dictionary = raw
	var cols_raw: Variant = doc.get("columns", null)
	if not (cols_raw is Array) or (cols_raw as Array).is_empty():
		return default_state()
	var cols: Array = []
	for item in cols_raw:
		if typeof(item) != TYPE_STRING:
			continue
		var id := str(item)
		if _specs.has(id) and not cols.has(id):
			cols.append(id)
	for pin in PINNED:
		if not cols.has(pin):
			cols.append(pin)
	var order := {}
	for i in range(_order.size()):
		order[str(_order[i])] = i
	cols.sort_custom(func(a, b): return int(order.get(a, 999)) < int(order.get(b, 999)))
	var forced: Array = []
	var forced_raw: Variant = doc.get("forced", [])
	if forced_raw is Array:
		for item in forced_raw:
			if typeof(item) != TYPE_STRING:
				continue
			var fid := str(item)
			if (fid == "note" or fid == "status") and cols.has(fid) and not forced.has(fid):
				forced.append(fid)
	forced.sort_custom(func(a, b): return int(order.get(a, 999)) < int(order.get(b, 999)))
	return {"columns": cols, "forced": forced}


static func load(path: String = Prefs.PATH) -> Dictionary:
	var raw := Prefs.load_squad_columns(path)
	if raw.strip_edges() == "":
		return default_state()
	var json := JSON.new()
	if json.parse(raw) != OK or not (json.data is Dictionary):
		return default_state()
	return normalize(json.data)


static func save(state: Dictionary, path: String = Prefs.PATH) -> bool:
	var doc := {"columns": state.get("columns", []), "forced": state.get("forced", [])}
	return Prefs.save_squad_columns(JSON.stringify(doc), path)


static func reset(path: String = Prefs.PATH) -> bool:
	return save(default_state(), path)


static func apply_preset(state: Dictionary, name: String) -> Dictionary:
	var cols := preset_columns(name)
	if cols.is_empty():
		return state
	return normalize({"columns": cols, "forced": []})


static func toggle(state: Dictionary, id: String) -> Dictionary:
	_ensure()
	if not _specs.has(id) or PINNED.has(id):
		return state
	var cols: Array = (state.get("columns", []) as Array).duplicate()
	var forced: Array = (state.get("forced", []) as Array).duplicate()
	if cols.has(id):
		cols.erase(id)
		if id == "note" or id == "status":
			forced.erase(id)
	else:
		cols.append(id)
		if id == "note" or id == "status":
			forced.append(id)
	return normalize({"columns": cols, "forced": forced})


static func groups() -> Array:
	_ensure()
	var out: Array = []
	var by_key := {}
	var defs := [
		["core", "CORE INFO"], ["reg", "REGISTRATION & AVAILABILITY"],
		["face", "FACE ATTRIBUTES"], ["detail", "DETAILED ATTRIBUTES"],
		["extras", "EXTRAS"], ["season", "SEASON STATS"], ["contract", "CONTRACT"],
	]
	for pair in defs:
		var entry := {"key": str(pair[0]), "title": str(pair[1]), "columns": []}
		by_key[str(pair[0])] = entry
		out.append(entry)
	for id in _order:
		var group := str(_specs[id]["group"])
		if by_key.has(group):
			(by_key[group]["columns"] as Array).append(id)
	return out


static func detailed_groups() -> Array:
	_ensure()
	var out: Array = []
	for group in AttrView.GROUPS:
		var list: Array = []
		for key in group[1]:
			if _specs.has(str(key)):
				list.append(str(key))
		out.append({"title": str(group[0]), "columns": list})
	var glove: Array = []
	for key in AttrView.KEEPER_GROUP[1]:
		if _specs.has(str(key)):
			glove.append(str(key))
	out.append({"title": str(AttrView.KEEPER_GROUP[0]), "columns": glove})
	return out
