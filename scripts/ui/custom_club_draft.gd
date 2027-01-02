class_name CustomClubDraft
extends RefCounted

const STEPS := ["Identity", "Colours", "Stadium", "Stature", "Squad", "Style", "Manager",
	"Academy", "Review"]
const SECTIONS := [["identity"], ["colours"], ["stadium"], ["stature"],
	["players", "squad_seed"], ["tactics"], ["manager"], ["academy"], []]
const MAX_TEXT := 32
const MAX_FULL_NAME := 64

var club: Dictionary = {}
var is_new := true
var step := 0
var display_name_custom := false
var focus := "":
	set(value):
		if focus == value:
			return
		var previous := focus
		focus = value
		if not previous.begins_with("players/") or not previous.ends_with("/name") \
				or display_name_custom:
			return
		var parts := previous.split("/")
		var index := int(parts[1])
		if str(read(previous)).strip_edges() != "":
			return
		var full := str(read("players/%d/full_name" % index))
		if full.strip_edges() == "":
			return
		var rows: Variant = club.get("players")
		var nationality := ""
		if rows is Array and index >= 0 and index < (rows as Array).size() \
				and rows[index] is Dictionary:
			nationality = str((rows[index] as Dictionary).get("nationality", ""))
		if nationality.strip_edges() == "":
			nationality = str(read("identity/nation"))
		write(previous, PlayerNameGen.derive_display_name(full, nationality))
var nation_open := ""
var nation_query := ""
var player := -1
var show_subs := false
var locks: Dictionary = {}
var squad_filter := "ALL"
var squad_sort := ""
var squad_desc := false
var squad_customized := false
var squad_kept_notice := false
var academy_customized := false
var academy_kept_notice := false
var legacy_overrides_cleared := false
var date_open := false
var date_year_focus := false
var date_year_fresh := false
var date_year_text := ""
var save_error := ""
var colour_open := ""
var colour_hex_path := ""
var colour_hex_text := ""
var colour_hex_fresh := false
var colour_hue := 0.0
var away_open := -1
var _saved := ""
var _checked: Dictionary = {}
var _checked_key := 0


func _init(doc: Dictionary = {}, fresh: bool = true) -> void:
	club = doc.duplicate(true)
	is_new = fresh
	squad_customized = false
	academy_customized = false
	academy_kept_notice = false
	locks = CustomClubPlayerGen.default_locks()
	if not fresh and club.get("players") is Array:
		var seed_value: Variant = read("squad_seed")
		var generated := CustomClubSquad.generate(
			CustomClubStature.strength(str(club.get("stature", ""))),
			str(read("identity/nation")), str(read("tactics/formation")),
			int(seed_value) if seed_value != null else 0)
		squad_customized = CustomClubSchema.canonical_text({"players": club.get("players", [])}) \
			!= CustomClubSchema.canonical_text({"players": generated})
	if not fresh:
		academy_customized = CustomClubStature.academy(club) \
			!= CustomClubStature.academy_defaults(
				str(club.get("stature", CustomClubStature.DEFAULT_STATURE)))
	_saved = "" if fresh else CustomClubSchema.fingerprint(club)


func steps() -> Array:
	return STEPS


func title() -> String:
	var name := str(read("identity/name"))
	return ("NEW CLUB: %s" if is_new else "EDIT CLUB: %s") % name


func dirty() -> bool:
	return _saved != CustomClubSchema.fingerprint(club)


func mark_saved() -> void:
	is_new = false
	_saved = CustomClubSchema.fingerprint(club)


func check() -> Dictionary:
	var key := club.hash()
	if key != _checked_key or _checked.is_empty():
		_checked = CustomClubSchema.validate(club, str(club.get("id", "")))
		_checked_key = key
	return _checked


func errors_for(index: int) -> Array:
	var all: Array = check()["errors"]
	if index < 0 or index >= SECTIONS.size() or (SECTIONS[index] as Array).is_empty():
		return all
	var out: Array = []
	for line in all:
		for prefix in SECTIONS[index]:
			if str(line).begins_with(str(prefix)):
				out.append(line)
				break
	return out


func read(path: String) -> Variant:
	var node: Variant = club
	for part in path.split("/"):
		if node is Dictionary:
			node = (node as Dictionary).get(part)
		elif node is Array and part.is_valid_int() and int(part) < (node as Array).size():
			node = node[int(part)]
		else:
			return null
	if node == null and path.begins_with("players/") and path.ends_with("/full_name"):
		var parts := path.split("/")
		var index := int(parts[1]) if parts.size() == 3 and parts[1].is_valid_int() else -1
		var rows: Variant = club.get("players")
		if rows is Array and index >= 0 and index < (rows as Array).size() \
				and rows[index] is Dictionary and not (rows[index] as Dictionary).has("full_name"):
			return (rows[index] as Dictionary).get("name", "")
	return node


func write(path: String, value: Variant) -> void:
	var parts := path.split("/")
	var academy_key := ""
	if path.begins_with("academy/") and parts.size() == 2 \
			and AcademyGradeEffects.AXES.has(parts[1]):
		academy_key = parts[1]
	var previous := AcademyGradeEffects.grade(CustomClubStature.academy(club), academy_key) \
		if academy_key != "" else 0
	var node: Variant = club
	for i in range(parts.size() - 1):
		node = node[int(parts[i])] if node is Array else node.get(parts[i])
		if node == null:
			return
	var last := parts[parts.size() - 1]
	if node is Array:
		node[int(last)] = value
	else:
		node[last] = value
	if academy_key != "" and value != null and str(value) != "" \
			and clampi(int(value), AcademyGradeEffects.MIN_GRADE,
				AcademyGradeEffects.MAX_GRADE) != previous:
		academy_customized = true
		academy_kept_notice = false
	if path.begins_with("players/"):
		squad_customized = true
		_player_changed(parts)


func _player_changed(parts: PackedStringArray) -> void:
	var index := int(parts[1])
	var row: Dictionary = club["players"][index]
	var key := parts[2]
	var role := str(row.get("role", "GK"))
	if key == "age":
		row["date_of_birth"] = birth_for(int(row["age"]), str(row.get("date_of_birth", "")))
	elif key == "role":
		row["pos"] = FCRatings.position_for(role)
		CustomClubPlayers.derive(row, row.get("subs", {}), role)
	elif key == "ovr":
		CustomClubPlayers.derive(row, FCRatings.synthesize_for(int(row["ovr"]), role), role)
	elif key == "subs":
		CustomClubPlayers.derive(row, row.get("subs", {}), role)


static func birth_for(age: int, old: String) -> String:
	var ref := CustomClubSquad.REFERENCE_DATE.split("-")
	var parts := old.split("-")
	var month: int = int(parts[1]) if parts.size() == 3 else 1
	var day: int = int(parts[2]) if parts.size() == 3 else 1
	var year := int(ref[0]) - age
	if month > int(ref[1]) or (month == int(ref[1]) and day > int(ref[2])):
		year -= 1
	return "%04d-%02d-%02d" % [year, month, day]


func text_of(path: String) -> String:
	return shown(read(path))


static func max_length_for(path: String) -> int:
	return MAX_FULL_NAME if path.ends_with("/full_name") else MAX_TEXT


static func shown(value: Variant) -> String:
	if value == null:
		return ""
	if value is float and CustomClubSchema.whole(value):
		return str(int(value))
	return str(value)


func type_text(text: String) -> bool:
	if focus == "":
		return false
	var now := text_of(focus)
	if now.length() + text.length() > max_length_for(focus):
		return false
	var current: Variant = read(focus)
	if (focus.contains("finance_overrides/") or current is int or current is float) \
			and not text.is_valid_int():
		return false
	_store_text(now + text)
	return true


func backspace() -> bool:
	if focus == "":
		return false
	var now := text_of(focus)
	_store_text(now.substr(0, maxi(now.length() - 1, 0)))
	return true


func _store_text(text: String) -> void:
	if focus.contains("finance_overrides/"):
		write(focus, int(text) if text.is_valid_int() else null)
		return
	var current: Variant = read(focus)
	if current is int or current is float:
		write(focus, int(text) if text.is_valid_int() else 0)
		return
	var value := text
	if focus.ends_with("abbr") or focus.ends_with("nation"):
		value = text.to_upper()
	if focus.begins_with("players/") and focus.ends_with("/name"):
		display_name_custom = text.strip_edges() != ""
	write(focus, value)
	if not focus.begins_with("players/") or not focus.ends_with("/full_name") \
			or display_name_custom:
		return
	var parts := focus.split("/")
	var index := int(parts[1])
	var rows: Variant = club.get("players")
	var nationality := ""
	if rows is Array and index >= 0 and index < (rows as Array).size() \
			and rows[index] is Dictionary:
		nationality = str((rows[index] as Dictionary).get("nationality", ""))
	if nationality.strip_edges() == "":
		nationality = str(read("identity/nation"))
	write("players/%d/name" % index,
		PlayerNameGen.derive_display_name(text, nationality))


func regenerate() -> void:
	club = CustomClubDefaults.regenerate(club,
		CustomClubStature.strength(str(club.get("stature", ""))))
	player = -1
	show_subs = false
	squad_customized = false
	squad_kept_notice = false
	CustomClubPlayerOps.reset(self)


func reroll_seed() -> void:
	var old: Variant = read("squad_seed")
	var valid: bool = old != null and CustomClubSchema.whole(old)
	var next := (int(old) + 1 + randi() % 99999) % 100000 if valid else randi() % 100000
	club["squad_seed"] = next
	regenerate()


func apply_style(id: String) -> void:
	var tactics: Dictionary = club["tactics"]
	tactics.merge(CustomClubPresets.style(id), true)
	tactics["formation"] = str(CustomClubPresets.preset(id).get("formation",
		tactics.get("formation", Formations.DEFAULT_FORMATION)))


func apply_manager(id: String) -> void:
	club["manager"] = CustomClubPresets.manager(id, club["manager"])


func flip_lever(lever: String) -> void:
	var levers: Array = club["manager"].get("levers", [])
	if levers.has(lever):
		levers.erase(lever)
	else:
		levers.append(lever)
	club["manager"]["levers"] = levers


func set_auto_colours(auto: bool) -> void:
	var colours: Dictionary = club["colours"]
	for key in CustomClubSchema.OPTIONAL_COLOUR_KEYS:
		colours.erase(key)
	if auto:
		return
	var base := Color.from_string(str(colours.get("primary", "")), Color("#c8102e"))
	colours["dark"] = "#" + base.darkened(0.45).to_html(false)
	colours["light"] = "#" + base.lightened(0.45).to_html(false)
	colours["text"] = "#" + Kits.ink(base).to_html(false)


func add_player() -> void:
	var players: Array = club["players"]
	if players.size() >= CustomClubPlayers.MAX_PLAYERS:
		return
	var row := CustomClubPlayerGen.generate(club, randi())
	var role := str(row.get("role", "CB"))
	players.append(row)
	player = players.size() - 1
	show_subs = false
	squad_customized = true
	CustomClubPlayerOps.reset(self)
	if squad_filter != "ALL":
		var group := MarketNeeds.group_of(role)
		var chip := "FWD" if group == "ATT" else group
		if chip != squad_filter:
			squad_filter = "ALL"


func remove_player(index: int) -> void:
	var players: Array = club["players"]
	if index < 0 or index >= players.size() or players.size() <= CustomClubPlayers.MIN_PLAYERS:
		return
	players.remove_at(index)
	player = -1
	show_subs = false
	squad_customized = true
	CustomClubPlayerOps.reset(self)
