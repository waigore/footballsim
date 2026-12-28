class_name LeaguePyramidLinks
extends RefCounted


const BUILT_IN := {
	"England": ["PL", "CH", "L1", "L2", "NL"],
	"Spain": ["LL", "LL2", "LL3", "LL4"],
	"Germany": ["BL", "BL2"],
	"Italy": ["SA", "SB", "SC3", "SD"],
	"Netherlands": ["ER", "ED"],
	"France": ["FL", "FL2"],
	"Portugal": ["LP1", "LP2"],
	"Belgium": ["JP", "CPL"],
	"Scotland": ["SPL", "SCH", "SL1", "SL2"],
	"Turkey": ["TSL", "TL1"],
	"Greece": ["GSL", "GSL2"],
	"Czechia": ["CZ1", "CZ2"],
	"Norway": ["ELS", "OBO"],
	"Austria": ["ABL", "AL2"],
	"Poland": ["EKS", "PL1"],
	"Sweden": ["ASV", "SUP"],
	"Denmark": ["DSL", "DSL2"],
	"Switzerland": ["SSL", "SCL"],
	"Israel": ["IPL", "IL2"],
	"Brazil": ["BSA", "BSB"],
	"Argentina": ["APD", "APN"],
	"Colombia": ["CPA", "CPB"],
	"Uruguay": ["URU1", "URU2"],
	"Ecuador": ["ECU1", "ECU2"],
	"Chile": ["CHI1", "CHI2"],
	"Australia": ["ALM"],
	"Japan": ["J1L", "J2L"],
	"South Korea": ["KL1", "KL2"],
}

const KEY := "link"
const STANDALONE := "standalone"
const ATTACH_BELOW := "attach_below"
const REPLACE_TIER := "replace_tier"
const MODES := [STANDALONE, ATTACH_BELOW, REPLACE_TIER]

static var _overlay: Array = []
static var _stamp := ""
static var _resolved: Dictionary = {}


static func chains() -> Dictionary:
	return _current()["chains"]


static var _shipped: Array = []


static func shipped() -> Array:
	if _shipped.is_empty():
		for country in BUILT_IN.keys():
			_shipped.append_array(BUILT_IN[country] as Array)
	return _shipped.duplicate()


static func is_shipped(competition_id: String) -> bool:
	shipped()
	return _shipped.has(competition_id)


static func index() -> Dictionary:
	return _current()["index"]


static func unresolved() -> Array:
	return _current()["unresolved"]


static func applied() -> Array:
	return _current()["applied"]


static func set_overlay(links: Array) -> void:
	_overlay = links.duplicate(true)
	reload()


static func overlay() -> Array:
	return _overlay.duplicate(true)


static func reload() -> void:
	_stamp = ""
	_resolved = {}


static func links() -> Array:
	var out := stored_links()
	out.append_array(_overlay)
	return out


static func stored_links() -> Array:
	var out: Array = []
	if PLDatabase.current_path() == "":
		return out
	for row in PLDatabase.rows(
			"SELECT id, rules FROM competition WHERE rules LIKE ? ORDER BY id;", ["%\"link\"%"]):
		var parsed: Variant = JSON.parse_string(str(row.get("rules", "")))
		if parsed is Dictionary:
			var link := link_of(str(row["id"]), parsed)
			if not link.is_empty():
				out.append(link)
	return out


static func link_of(competition_id: String, rules: Dictionary) -> Dictionary:
	var raw: Variant = rules.get(KEY, null)
	if not (raw is Dictionary) or str(rules.get("kind", "league")) != "league":
		return {}
	var cell: Dictionary = raw
	return {
		"competition_id": competition_id, "mode": str(cell.get("mode", "")),
		"parent": str(cell.get("parent", "")), "replaces": str(cell.get("replaces", "")),
		"chain": str(cell.get("chain", "")),
	}


static func _current() -> Dictionary:
	var stamp := "%d|%s" % [PLDatabase.db_epoch, PLDatabase.current_path()]
	if _resolved.is_empty() or stamp != _stamp:
		_resolved = resolve(BUILT_IN, links())
		_stamp = stamp
	return _resolved


static func resolve(base: Dictionary, raw_links: Array) -> Dictionary:
	var state := {"chains": {}, "unresolved": [], "applied": [], "base": base}
	for key in base.keys():
		state["chains"][str(key)] = (base[key] as Array).duplicate()
	var sorted := raw_links.duplicate(true)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("competition_id", "")) < str(b.get("competition_id", "")))
	var waiting: Array = []
	var shipped := index_of(base)
	var custom: Array = []
	for link in sorted:
		if shipped.has(str((link as Dictionary).get("competition_id", ""))):
			_reject(state, link, "it is a shipped tier")
		else:
			custom.append(link)
	for link in custom:
		var mode := str((link as Dictionary).get("mode", ""))
		if mode == REPLACE_TIER:
			_replace(state, link)
	for link in custom:
		var mode := str((link as Dictionary).get("mode", ""))
		if mode == STANDALONE:
			_standalone(state, link)
		elif mode == ATTACH_BELOW:
			waiting.append(link)
		elif mode != REPLACE_TIER:
			_reject(state, link, "unknown link mode")
	_attach_all(state, waiting)
	state["index"] = index_of(state["chains"])
	state.erase("base")
	return state


static func _replace(state: Dictionary, link: Dictionary) -> void:
	var cid := str(link["competition_id"])
	var target := str(link.get("replaces", ""))
	if _claimed(state["chains"], cid):
		_reject(state, link, "already sits in a pyramid")
		return
	var where := locate(state["chains"], target)
	if where.is_empty() or not ((state["base"] as Dictionary).get(where["chain"], []) as Array) \
			.has(target):
		_reject(state, link, "replaces no shipped tier")
		return
	(state["chains"][where["chain"]] as Array)[int(where["tier"])] = cid
	state["applied"].append(link)


static func _standalone(state: Dictionary, link: Dictionary) -> void:
	var cid := str(link["competition_id"])
	var key := str(link.get("chain", ""))
	if key == "":
		key = cid
	if _claimed(state["chains"], cid) or (state["chains"] as Dictionary).has(key):
		_reject(state, link, "its chain is already taken")
		return
	state["chains"][key] = [cid]
	state["applied"].append(link)


static func _attach_all(state: Dictionary, waiting: Array) -> void:
	var progress := true
	while progress and not waiting.is_empty():
		progress = false
		for link in waiting.duplicate():
			var where := locate(state["chains"], str(link.get("parent", "")))
			if where.is_empty():
				continue
			waiting.erase(link)
			progress = true
			var chain: Array = state["chains"][where["chain"]]
			if _claimed(state["chains"], str(link["competition_id"])):
				_reject(state, link, "already sits in a pyramid")
			elif int(where["tier"]) != chain.size() - 1:
				_reject(state, link, "its parent is not a bottom tier")
			else:
				chain.append(str(link["competition_id"]))
				state["applied"].append(link)
	for link in waiting:
		_reject(state, link, "its parent is missing or the links form a cycle")


static func _reject(state: Dictionary, link: Dictionary, reason: String) -> void:
	var row := link.duplicate()
	row["reason"] = reason
	state["unresolved"].append(row)


static func _claimed(chains_by: Dictionary, competition_id: String) -> bool:
	return not locate(chains_by, competition_id).is_empty()


static func locate(chains_by: Dictionary, competition_id: String) -> Dictionary:
	if competition_id == "":
		return {}
	for key in chains_by.keys():
		var at := (chains_by[key] as Array).find(competition_id)
		if at >= 0:
			return {"chain": str(key), "tier": at}
	return {}


static func index_of(chains_by: Dictionary) -> Dictionary:
	var out := {}
	for key in chains_by.keys():
		var chain: Array = chains_by[key]
		for i in range(chain.size()):
			out[str(chain[i])] = {"chain": str(key), "tier": i}
	return out
