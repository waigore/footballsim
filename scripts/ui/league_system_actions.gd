class_name LeagueSystemActions
extends RefCounted

const ACTION_AUTHORITY := {
	"sys:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"sys:cancel": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"sys:commit": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"sys:detail": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"sys:load": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"sys:menu": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"sys:quick": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"sys:quit": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"sys:save": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func open(screen) -> void:
	if screen.season == null:
		screen.pages.close()
		return
	reset(screen)
	if screen.mode != LeagueScreen.MODE_SYSTEM:
		screen.pages.push_page()
	screen.mode = LeagueScreen.MODE_SYSTEM
	screen.refresh()

static func reset(screen) -> void:
	screen.state.sys = {"status": "", "error": "", "naming": false, "name": ""}


static func view(screen) -> Dictionary:
	var state: Dictionary = screen.season.state() if screen.season != null else {}
	return {
		"status": str(screen.state.sys["status"]), "error": str(screen.state.sys["error"]),
		"naming": bool(screen.state.sys["naming"]), "save_name": str(screen.state.sys["name"]),
		"name": str(state.get("name", "")), "date": str(state.get("date", "")),

		"focus": str(screen.focus.kind),
		"pending_detail": LeagueDetailDoors.pending_count(screen),
		"touch": bool(screen.touch),
	}

static func press(screen: Object, id: String) -> bool:
	if not id.begins_with("sys:"):
		return false
	act(screen, id)
	return true


static func act(screen, id: String) -> void:
	match id:
		"sys:detail":
			LeagueDetailDoors.open(screen)
		"sys:quick":
			quick_save(screen)
		"sys:save":
			if bool(screen.state.sys["naming"]):
				save_as(screen)
			else:
				screen.state.sys["naming"] = true
				screen.state.sys["name"] = default_name(screen)
				screen.state.sys["status"] = ""
				screen.state.sys["error"] = ""
				screen.refresh()


				LeagueFieldFocus.press(screen, LeagueFieldFocus.SYSTEM)
		"sys:commit":
			save_as(screen)
		"sys:cancel":
			screen.state.sys["naming"] = false
			screen.refresh()
		"sys:load":
			screen.state.load_from = "system"
			screen.state.load_error = ""
			screen.pages.push_page()
			screen.mode = LeagueScreen.MODE_LOAD
			screen.state.saves = LeagueSaveCatalog.list()
			screen.refresh()
		"sys:menu":
			leave(screen)
		"sys:quit":
			screen.quit_requested.emit()
		_:
			refuse(screen, "Unknown action.")


static func type_name(screen, code: int, ch: String = "") -> bool:
	if not bool(screen.state.sys["naming"]):
		return false
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		save_as(screen)
		return true
	var typed: Array = LeagueTextField.type_char(str(screen.state.sys["name"]), ch) if ch != "" \
		else LeagueTextField.type_name(str(screen.state.sys["name"]), code)
	if bool(typed[0]):
		screen.state.sys["name"] = str(typed[1])
		screen.refresh()
	return bool(typed[0])

static func default_name(screen) -> String:
	var save = screen.season.save if screen.season != null else null
	var base := str(save.name()) if save != null else ""
	return "%s copy" % base if base != "" else "League copy"


static func quick_save(screen) -> void:
	var save = screen.season.save if screen.season != null else null
	if save == null:
		refuse(screen, "No season is open.")
		return
	if not save.touch():
		refuse(screen, "That save could not be written.")
		return
	screen.state.sys["error"] = ""
	screen.state.sys["status"] = "SAVED %s" % Time.get_time_string_from_system(false)
	screen.refresh()


static func save_as(screen) -> void:
	var save = screen.season.save if screen.season != null else null
	if save == null:
		refuse(screen, "No season is open.")
		return
	var typed := str(screen.state.sys["name"]).strip_edges()
	if typed == "":
		refuse(screen, "Give the copy a name.")
		return
	if typed == save.name().strip_edges():
		if not save.touch():
			refuse(screen, "That save could not be written.")
			return
		screen.state.sys["naming"] = false
		screen.state.sys["error"] = ""
		screen.state.sys["status"] = "SAVED AS %s" % typed.to_upper()
		screen.refresh()
		return
	var taken := LeagueSaveCatalog.find_by_name(typed)
	var asker = screen.get("overwrite")
	if not taken.is_empty() and asker is LeagueOverwrite:
		(asker as LeagueOverwrite).ask(LeagueOverwrite.COPY, typed, taken, screen)
		screen.refresh()
		return
	_write_copy(screen, typed, [])


static func save_as_over(screen: Object, drop: Array) -> void:
	_write_copy(screen, str(screen.state.sys["name"]).strip_edges(), drop)


static func _write_copy(screen: Object, typed: String, drop: Array) -> void:
	var save = screen.season.save if screen.season != null else null
	if save == null:
		refuse(screen, "No season is open.")
		return
	var written: String = save.write_copy(typed)
	if written == "":
		refuse(screen, "That name could not be written.")
		return
	for slug in drop:
		if str(slug) != save.slug and str(slug) != written:
			LeagueSaveCatalog.remove(str(slug))
	screen.state.sys["naming"] = false
	screen.state.sys["error"] = ""
	screen.state.sys["status"] = "SAVED AS %s" % typed.to_upper()
	screen.refresh()


static func refuse(screen, reason: String) -> void:
	screen.state.sys["status"] = ""
	screen.state.sys["error"] = reason
	screen.refresh()


static func leave(screen) -> void:
	screen.pages.close()


static func unload(screen) -> void:
	screen.sheets.book.table.attach(null)
	screen.nav.clear()
	screen.state.report = {}
	screen.state.roundup = []
	screen.state.day = ""
	screen.state.day_fixtures = []
	screen.state.days_cache = {}
	screen.state.month = str(Time.get_date_dict_from_system()["year"]) + "-" \
		+ "%02d" % int(Time.get_date_dict_from_system()["month"])
	reset(screen)
	if screen.season != null:
		screen.season.close()
		screen.season = null
