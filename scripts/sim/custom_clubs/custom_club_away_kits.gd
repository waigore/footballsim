class_name CustomClubAwayKits
extends RefCounted

const MAX := 3
const WHITE := "#f4f4f2"
const DARK := "#141a1f"
const YELLOW := "#f2d24b"
const SKY := "#6cabdd"
const CANDIDATES := [
	{"shirt": "#f4f4f2", "shorts": "#141a1f", "pattern": "solid"},
	{"shirt": "#141a1f", "shorts": "#f4f4f2", "pattern": "solid"},
	{"shirt": "#f2d24b", "shorts": "#141a1f", "pattern": "solid"},
	{"shirt": "#6cabdd", "shorts": "#f4f4f2", "pattern": "solid"},
	{"shirt": "#c8102e", "shorts": "#f4f4f2", "pattern": "solid"},
	{"shirt": "#1f7a4c", "shorts": "#f4f4f2", "pattern": "solid"},
	{"shirt": "#5a2d82", "shorts": "#f4f4f2", "pattern": "solid"},
	{"shirt": "#f47a20", "shorts": "#141a1f", "pattern": "solid"},
]


static func list(colours: Variant) -> Array:
	var out: Array = []
	if not colours is Dictionary:
		return out
	var source: Variant = (colours as Dictionary).get("away_kits", [])
	if not source is Array:
		return out
	for item in (source as Array):
		if out.size() >= MAX:
			break
		if not item is Dictionary:
			continue
		var block: Dictionary = item
		var pattern := str(block.get("pattern", "solid"))
		if not CustomClubSchema.PATTERNS.has(pattern):
			pattern = "solid"
		out.append({"shirt": _hex(block.get("shirt", "")),
			"shorts": _hex(block.get("shorts", "")), "pattern": pattern})
	return out


static func add(colours: Dictionary) -> int:
	var kits := list(colours)
	if kits.size() >= MAX:
		return -1
	kits.append(_default_kit(colours, kits))
	colours["away_kits"] = kits
	return kits.size() - 1


static func remove(colours: Dictionary, index: int) -> bool:
	var kits := list(colours)
	if index < 0 or index >= kits.size():
		return false
	kits.remove_at(index)
	colours["away_kits"] = kits
	return true


static func move_up(colours: Dictionary, index: int) -> bool:
	var kits := list(colours)
	if index <= 0 or index >= kits.size():
		return false
	var moved: Dictionary = kits[index]
	kits[index] = kits[index - 1]
	kits[index - 1] = moved
	colours["away_kits"] = kits
	return true


static func update(colours: Dictionary, index: int, key: String, value: String) -> bool:
	var kits := list(colours)
	if index < 0 or index >= kits.size():
		return false
	var kit: Dictionary = kits[index]
	if key == "shirt" or key == "shorts":
		if not Color.html_is_valid(value):
			return false
		kit[key] = _hex(value)
	elif key == "pattern":
		if not CustomClubSchema.PATTERNS.has(value):
			return false
		kit["pattern"] = value
	else:
		return false
	kits[index] = kit
	colours["away_kits"] = kits
	return true


static func clashes_with_home(colours: Variant, kit: Dictionary) -> bool:
	if not colours is Dictionary:
		return false
	var home := _hex((colours as Dictionary).get("primary", ""))
	var shirt := _hex(kit.get("shirt", ""))
	if not Color.html_is_valid(home) or not Color.html_is_valid(shirt):
		return false
	return Kits.clash(Color.from_string(home, Color("#c8102e")),
		Color.from_string(shirt, Color("#c8102e")))


static func review_label(colours: Variant) -> String:
	var count := list(colours).size()
	return "None (automatic change kit)" if count == 0 else "%d configured" % count


static func json_text(colours: Variant) -> String:
	var out: Array = []
	for raw in list(colours):
		var kit: Dictionary = raw
		if not Color.html_is_valid(str(kit["shirt"])) \
				or not Color.html_is_valid(str(kit["shorts"])):
			continue
		out.append({"shirt": _hex(kit["shirt"]), "shorts": _hex(kit["shorts"]),
			"pattern": str(kit["pattern"])})
	return JSON.stringify(out)


static func _default_kit(colours: Dictionary, kits: Array) -> Dictionary:
	var home_shirt := Color.from_string(_hex(colours.get("primary", "#c8102e")),
		Color("#c8102e"))
	var home_shorts := _hex(colours.get("shorts", "#ffffff"))
	var inverted := {"shirt": home_shorts, "shorts": _hex(colours.get("primary", "#c8102e")),
		"pattern": "solid"}
	var options: Array = [inverted]
	options.append_array(CANDIDATES)
	var used := {}
	for raw in kits:
		used[_hex((raw as Dictionary).get("shirt", ""))] = true
	for raw in options:
		var kit: Dictionary = (raw as Dictionary).duplicate()
		if not Kits.clash(Color.from_string(str(kit["shirt"]), home_shirt), home_shirt) \
				and not used.has(str(kit["shirt"])):
			return kit
	for raw in options:
		var kit: Dictionary = (raw as Dictionary).duplicate()
		if not Kits.clash(Color.from_string(str(kit["shirt"]), home_shirt), home_shirt):
			return kit
	return {"shirt": WHITE, "shorts": DARK, "pattern": "solid"}


static func _hex(raw: Variant) -> String:
	return str(raw).strip_edges().to_lower()
