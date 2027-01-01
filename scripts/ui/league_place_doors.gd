class_name LeaguePlaceDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"place:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:done:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:fin:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:league:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:ov:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"place:pick:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:picker": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:picker:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:reset:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"place:search": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:skip": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"place:swap:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"place:tab:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"place:undo:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
}



const PREFIX := "place:"
const NEED_PICK := "Choose a custom club first, then the club it replaces."

static var ROUTES := {
	"place:skip": Callable(LeaguePlaceDoors, "skip"),
	"place:search": Callable(LeaguePlaceDoors, "focus"),
	"place:pick:": Callable(LeaguePlaceDoors, "pick"),
	"place:swap:": Callable(LeaguePlaceDoors, "swap"),
	"place:undo:": Callable(LeaguePlaceDoors, "undo"),
	"place:tab:": Callable(LeaguePlaceDoors, "show_tab"),
	"place:picker": Callable(LeaguePlaceDoors, "picker"),
	"place:picker:": Callable(LeaguePlaceDoors, "picker"),
	"place:league:": Callable(LeaguePlaceDoors, "show_league"),
	"place:fin:": Callable(LeaguePlaceDoors, "toggle_finance"),
	"place:ov:": Callable(LeaguePlaceDoors, "focus_override"),
	"place:reset:": Callable(LeaguePlaceDoors, "reset_finance"),
	"place:done:": Callable(LeaguePlaceDoors, "done_finance"),
}


static func press(screen: Object, id: String) -> bool:
	if not id.begins_with(PREFIX):
		return false
	if not id.begins_with("place:ov:"):
		var sheet := LeaguePlaceSheet.sheet_of(screen)
		if sheet != null:
			sheet.focus_override = ""
		SoftKeyboard.hide()
	return DoorRoutes.press(ROUTES, screen, id)


static func refresh_count(screen: Object) -> void:
	screen.state.wizard["custom_club_count"] = (CustomClubStore.list()["clubs"] as Array).size()


static func valid(screen: Object) -> bool:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return false
	var customs: Array = []
	for raw in sheet.customs:
		customs.append(str(((raw as Dictionary).get("club", {}) as Dictionary).get("id", "")))
	return CustomClubPlacement.problems(screen.state.wizard.get("placements", []),
		sheet.clubs, LeagueWizardActions.competitions_of(screen), customs).is_empty()


static func entry_of(screen: Object, slot_id: String) -> Dictionary:
	for raw in screen.state.wizard.get("placements", []):
		var entry: Dictionary = raw
		if str(entry.get("slot_id", "")) == slot_id:
			return entry
	return {}


static func toggle_finance(screen: Object, slot_id: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null or entry_of(screen, slot_id).is_empty():
		return
	LeaguePicker.close(sheet)
	sheet.expanded = "" if sheet.expanded == slot_id else slot_id
	sheet.focus_override = ""
	screen.refresh()


static func focus_override(screen: Object, rest: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	LeaguePicker.close(sheet)
	var parts := rest.split(":")
	if parts.size() != 2:
		return
	var entry := entry_of(screen, str(parts[0]))
	if entry.is_empty():
		return
	if not entry.get("finance_overrides") is Dictionary:
		entry["finance_overrides"] = CustomClubPlacement.blank_finance()
	sheet.expanded = str(parts[0])
	sheet.focus_override = str(parts[1])
	screen.refresh()
	_open_keyboard(screen, entry, str(parts[1]))


static func _open_keyboard(screen: Object, entry: Dictionary, key: String) -> void:
	if not bool(screen.get("touch")):
		return
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	var slot := str(entry.get("slot_id", ""))
	var rect := Rect2()
	for raw in sheet.layout(screen.design_vp(), screen.current_view()):
		var item: Dictionary = raw
		if str(item.get("id", "")) == "place:ov:%s:%s" % [slot, key]:
			rect = item.get("rect", Rect2())
			break
	if rect.size.y <= 0.0:
		return
	var over: Variant = entry.get("finance_overrides")
	var raw_text: Variant = (over as Dictionary).get(key) if over is Dictionary else null
	var text := "" if raw_text == null else str(int(raw_text))
	SoftKeyboard.show_field(text, SoftKeyboard.frame_of(rect, float(screen.ui_scale)), 13)


static func reset_finance(screen: Object, slot_id: String) -> void:
	var entry := entry_of(screen, slot_id)
	if entry.is_empty():
		return
	entry["finance_overrides"] = CustomClubPlacement.blank_finance()
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet != null:
		LeaguePicker.close(sheet)
		sheet.focus_override = ""
	SoftKeyboard.hide()
	screen.refresh()


static func done_finance(screen: Object, slot_id: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	LeaguePicker.close(sheet)
	if sheet.expanded == slot_id:
		sheet.expanded = ""
	sheet.focus_override = ""
	SoftKeyboard.hide()
	screen.refresh()


static func divert(screen: Object) -> bool:
	if screen.mode != LeagueModes.MODE_WIZARD:
		return false
	var comps: Array = LeagueWizardActions.competitions_of(screen)
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if comps.is_empty() or sheet == null:
		return false
	LeaguePicker.close(sheet)
	var all_customs: Array = CustomClubStore.list()["clubs"]
	screen.state.wizard["custom_club_count"] = all_customs.size()
	if all_customs.is_empty():
		screen.state.wizard["placements"] = []
		return false
	var hidden := LeagueWizardCustom.participant_custom_clubs(screen.state.wizard)
	var customs: Array = []
	for raw in all_customs:
		var club: Dictionary = (raw as Dictionary)["club"]
		if not hidden.has(str(club.get("id", ""))):
			customs.append(raw)
	sheet.customs = customs
	sheet.hidden_count = hidden.size()
	var clubs: Array = CustomClubPlacement.eligible(comps)
	var by_id := {}
	for raw in clubs:
		by_id[str((raw as Dictionary).get("id", ""))] = raw
	for raw in LeagueWizardCustomUi.place_slots(LeagueWizardCustom.docs(), LeagueWizardCustom.selected_ids(screen.state.wizard)):
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if by_id.has(id):
			(by_id[id] as Dictionary)["competition_id"] = str(row.get("competition_id", ""))
			(by_id[id] as Dictionary)["custom_competition"] = str(row.get("custom_competition", ""))
		else:
			clubs.append(row)
			by_id[id] = row
	sheet.clubs = clubs
	sheet.picked = ""
	prune(screen, sheet, comps)
	screen.mode = LeagueModes.MODE_PLACE
	screen.refresh()
	return true


static func prune(screen: Object, sheet: LeaguePlaceSheet, comps: Array) -> void:
	var valid := {}
	for raw in sheet.customs:
		valid[str(((raw as Dictionary)["club"] as Dictionary)["id"])] = true
	var known: Array = []
	var before: Array = screen.state.wizard.get("placements", [])
	for raw in before:
		if valid.has(str((raw as Dictionary).get("custom_club_id", ""))):
			known.append(raw)
	var kept: Array = CustomClubPlacement.prune(known, sheet.clubs, comps)["kept"]
	screen.state.wizard["placements"] = kept
	if sheet.expanded != "" and entry_of(screen, sheet.expanded).is_empty():
		sheet.expanded = ""
		sheet.focus_override = ""
	var dropped := before.size() - kept.size()
	screen.state.wizard["place_notice"] = "" if dropped == 0 \
		else ("Dropped %d swap(s): that league is now in Fast Sim or that custom club "
			+ "is no longer available.") % dropped


static func placements_of(screen: Object) -> Array:
	var out: Array = []
	for raw in screen.state.wizard.get("placements", []):
		var entry: Dictionary = raw
		var over: Variant = entry.get("finance_overrides")
		out.append({"slot_id": str(entry["slot_id"]),
			"custom_club_id": str(entry["custom_club_id"]),
			"finance_overrides": (over as Dictionary).duplicate(true) if over is Dictionary \
				else CustomClubPlacement.blank_finance()})
	return out


static func leave(screen: Object) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet != null:
		LeaguePicker.close(sheet)
		sheet.focus_override = ""
		sheet.expanded = ""
	SoftKeyboard.hide()
	screen.mode = LeagueModes.MODE_WIZARD
	refresh_count(screen)
	screen.refresh()


static func skip(screen: Object, _rest: String) -> void:
	LeaguePicker.close(LeaguePlaceSheet.sheet_of(screen))
	screen.state.wizard["placements"] = []
	LeagueDoors.press(screen, LeagueBusy.CREATE)


static func focus(_screen: Object, _rest: String) -> void:
	pass


static func pick(screen: Object, custom_id: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	LeaguePicker.close(sheet)
	sheet.picked = "" if sheet.picked == custom_id else custom_id
	sheet.focus_override = ""
	if sheet.picked != "":
		sheet.tab = "league"
	screen.state.wizard["place_notice"] = ""
	screen.refresh()


static func swap(screen: Object, slot_id: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	LeaguePicker.close(sheet)
	if sheet.picked == "":
		screen.state.wizard["place_notice"] = NEED_PICK
		sheet.tab = "customs"
		screen.refresh()
		return
	var kept: Array = []
	for raw in screen.state.wizard.get("placements", []):
		var entry: Dictionary = raw
		if str(entry["slot_id"]) != slot_id and str(entry["custom_club_id"]) != sheet.picked:
			kept.append(entry)
	kept.append({"slot_id": slot_id, "custom_club_id": sheet.picked,
		"finance_overrides": CustomClubPlacement.blank_finance()})
	screen.state.wizard["placements"] = kept
	screen.state.wizard["place_notice"] = ""
	sheet.picked = ""
	sheet.expanded = ""
	sheet.focus_override = ""
	screen.refresh()


static func undo(screen: Object, slot_id: String) -> void:
	var kept: Array = []
	for raw in screen.state.wizard.get("placements", []):
		if str((raw as Dictionary)["slot_id"]) != slot_id:
			kept.append(raw)
	screen.state.wizard["placements"] = kept
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet != null:
		LeaguePicker.close(sheet)
		if sheet.expanded == slot_id:
			sheet.expanded = ""
			sheet.focus_override = ""
	screen.refresh()


static func show_tab(screen: Object, tab: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null or not ["customs", "league"].has(tab):
		return
	LeaguePicker.close(sheet)
	sheet.tab = tab
	screen.refresh()


static func show_league(screen: Object, competition_id: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	LeaguePicker.select(screen, sheet, competition_id)


static func picker(screen: Object, rest: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	if rest == "close":
		LeaguePicker.close(sheet)
		screen.refresh()
		return
	LeaguePicker.toggle(screen, sheet, LeaguePlaceView.league_list(sheet.clubs).size())


static func type(screen: Object, code: int, ch: String) -> bool:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return false
	if sheet.focus_override != "":
		if code in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_TAB]:
			sheet.focus_override = ""
			SoftKeyboard.hide()
			screen.refresh()
			return true
		var entry := entry_of(screen, sheet.expanded)
		if entry.is_empty():
			sheet.focus_override = ""
			SoftKeyboard.hide()
			return true
		var over: Dictionary = entry.get("finance_overrides", {}) \
			if entry.get("finance_overrides") is Dictionary else {}
		entry["finance_overrides"] = over
		var key := sheet.focus_override
		var raw: Variant = over.get(key)
		var text := "" if raw == null else str(int(raw))
		if code == KEY_BACKSPACE:
			text = text.substr(0, maxi(text.length() - 1, 0))
		else:
			var typed_char := ch if ch != "" else LeagueTextField.char_of(code)
			if typed_char.length() != 1 or not "0123456789".contains(typed_char):
				return true
			if text.length() >= 13:
				return true
			text += typed_char
		over[key] = int(text) if text.is_valid_int() and text != "" else null
		screen.refresh()
		return true
	if ch == "" and code == KEY_BACKSPACE and sheet.query == "":
		return false
	var typed: Array = LeagueTextField.type_char(sheet.query, ch) if ch != "" \
		else LeagueTextField.type_name(sheet.query, code)
	if not bool(typed[0]):
		return false
	sheet.query = str(typed[1]).to_lower()
	LeaguePicker.close(sheet)
	screen.refresh()
	return true
