class_name CustomCompetitionDraft
extends CustomClubDraft

const LEAGUE_STEPS := ["Basics", "Link", "Format", "Carryover", "Pro/Rel", "Clubs", "Review"]
const CUP_STEPS := ["Basics", "Link", "Format", "Clubs", "Review"]
const PROREL := ["rules.promotion", "rules.relegation", "rules.playout", "rules.permanence",
	"rules.floor", "rules.playoff_format"]
const CARRY := ["rules.split_points", "rules.promedio", "rules.annual", "rules.ucl",
	"rules.uel", "rules.uecl", "rules.europe_playoff"]
const PREFIXES := {"Basics": ["format", "version", "id", "kind", "identity"],
	"Link": ["link", "identity.country"], "Clubs": ["participants"]}

var ctx: Dictionary = {}
var ui := {"template": "", "preset": "", "stature": CustomCompetitionDefaults.STATURE,
	"seed": 0, "league": "", "club": "", "saved": "", "meetings": 2, "more": false}
var slot := -1
var saved_names: Dictionary = {}


func _init(doc: Dictionary = {}, fresh: bool = true, library: Dictionary = {}) -> void:
	super(doc, fresh)
	ctx = CustomCompetitionSchema.context({})
	ctx["library"] = library.duplicate()
	ui["seed"] = absi(str(club.get("id", "")).hash()) % 100000
	ui["meetings"] = CustomCompetitionFormats.meetings(rules())
	reload()


func reload() -> void:
	ctx["custom_clubs"] = CustomCompetitionCatalogue.saved_clubs()
	saved_names.clear()
	for entry in CustomClubStore.list().get("clubs", []):
		var row: Dictionary = (entry as Dictionary).get("club", {})
		saved_names[str(row.get("id", ""))] = str((row.get("identity", {}) as Dictionary).get(
			"name", ""))
	_checked = {}


func rules() -> Dictionary:
	if not club.get("rules") is Dictionary:
		club["rules"] = {}
	return club["rules"]


func kind() -> String:
	return str(club.get("kind", "league"))


func league() -> bool:
	return kind() == "league"


func steps() -> Array:
	if not league():
		return CUP_STEPS
	if bool(rules().get("closed", false)):
		return LEAGUE_STEPS.filter(func(s): return s != "Pro/Rel")
	return LEAGUE_STEPS


func step_name() -> String:
	var names := steps()
	return str(names[clampi(step, 0, names.size() - 1)])


func title() -> String:
	var name := str(read("identity/name")).to_upper()
	return ("NEW COMPETITION: %s" if is_new else "EDIT COMPETITION: %s") % name


func short_title() -> String:
	return str(read("identity/name")).to_upper()


func check() -> Dictionary:
	var key := club.hash()
	if key != _checked_key or _checked.is_empty():
		(ctx["library"] as Dictionary)[str(club.get("id", ""))] = club
		_checked = CustomCompetitionSchema.validate(club, "", ctx)
		_checked_key = key
	return _checked


func errors_for(index: int) -> Array:
	var all: Array = check()["errors"]
	var names := steps()
	if index < 0 or index >= names.size() - 1:
		return all
	var want := str(names[index])
	return all.filter(func(line): return owns(want, str(line)))


func owns(want: String, line: String) -> bool:
	for prefix in PREFIXES.get(want, []):
		if line.begins_with(str(prefix)):
			return true
	var home := _rules_step(line)
	return home != "" and home == want


func _rules_step(line: String) -> String:
	if not line.begins_with("rules") and not line.begins_with("entrant_sources"):
		return ""
	var names := steps()
	for prefix in PROREL:
		if line.begins_with(str(prefix)) and names.has("Pro/Rel"):
			return "Pro/Rel"
	for prefix in CARRY:
		if line.begins_with(str(prefix)) and names.has("Carryover"):
			return "Carryover"
	return "Format"


func read(path: String) -> Variant:
	if path.begins_with("ui/"):
		return ui.get(path.substr(3))
	return super(path)


func write(path: String, value: Variant) -> void:
	if path.begins_with("ui/"):
		ui[path.substr(3)] = value
	else:
		if path.contains("/finance_overrides/"):
			var parts := path.split("/")
			if parts.size() == 4 and parts[0] == "participants" and parts[1].is_valid_int():
				var slots: Array = club.get("participants", [])
				var at := int(parts[1])
				if at >= 0 and at < slots.size() and slots[at] is Dictionary:
					var slot: Dictionary = slots[at]
					if not slot.get("finance_overrides") is Dictionary:
						slot["finance_overrides"] = CustomClubPlacement.blank_finance()
		super(path, value)
	CustomCompetitionEdits.settle(self, path)


func _store_text(text: String) -> void:
	if focus.ends_with("/code"):
		write(focus, text.to_upper())
		return
	super(text)
