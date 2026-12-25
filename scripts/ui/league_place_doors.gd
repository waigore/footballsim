class_name LeaguePlaceDoors
extends RefCounted


const PREFIX := "place:"
const NEED_PICK := "Select a custom club first, then tap the club it replaces."

static var ROUTES := {
	"place:skip": Callable(LeaguePlaceDoors, "skip"),
	"place:search": Callable(LeaguePlaceDoors, "focus"),
	"place:pick:": Callable(LeaguePlaceDoors, "pick"),
	"place:swap:": Callable(LeaguePlaceDoors, "swap"),
	"place:undo:": Callable(LeaguePlaceDoors, "undo"),
	"place:tab:": Callable(LeaguePlaceDoors, "show_tab"),
	"place:league:": Callable(LeaguePlaceDoors, "show_league"),
}


static func press(screen: Object, id: String) -> bool:
	if not id.begins_with(PREFIX):
		return false
	if ROUTES.has(id):
		(ROUTES[id] as Callable).call(screen, "")
		return true
	for token in ROUTES:
		var key := str(token)
		if key.ends_with(":") and id.begins_with(key):
			(ROUTES[token] as Callable).call(screen, id.substr(key.length()))
			return true
	return false


static func refresh_count(screen: Object) -> void:
	screen.state.wizard["custom_club_count"] = (CustomClubStore.list()["clubs"] as Array).size()


static func divert(screen: Object) -> bool:
	if screen.mode != LeagueModes.MODE_WIZARD:
		return false
	var comps: Array = LeagueWizardActions.competitions_of(screen)
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if comps.is_empty() or sheet == null:
		return false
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
	var dropped := before.size() - kept.size()
	screen.state.wizard["place_notice"] = "" if dropped == 0 \
		else "Dropped %d swap(s): that league or custom club is no longer included." % dropped


static func placements_of(screen: Object) -> Array:
	var out: Array = []
	for raw in screen.state.wizard.get("placements", []):
		var entry: Dictionary = raw
		out.append({"slot_id": str(entry["slot_id"]),
			"custom_club_id": str(entry["custom_club_id"])})
	return out


static func leave(screen: Object) -> void:
	screen.mode = LeagueModes.MODE_WIZARD
	refresh_count(screen)
	screen.refresh()


static func skip(screen: Object, _rest: String) -> void:
	screen.state.wizard["placements"] = []
	LeagueDoors.press(screen, LeagueBusy.CREATE)


static func focus(_screen: Object, _rest: String) -> void:
	pass


static func pick(screen: Object, custom_id: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	sheet.picked = "" if sheet.picked == custom_id else custom_id
	if sheet.picked != "":
		sheet.tab = "league"
	screen.state.wizard["place_notice"] = ""
	screen.refresh()


static func swap(screen: Object, slot_id: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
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
	kept.append({"slot_id": slot_id, "custom_club_id": sheet.picked})
	screen.state.wizard["placements"] = kept
	screen.state.wizard["place_notice"] = ""
	sheet.picked = ""
	screen.refresh()


static func undo(screen: Object, slot_id: String) -> void:
	var kept: Array = []
	for raw in screen.state.wizard.get("placements", []):
		if str((raw as Dictionary)["slot_id"]) != slot_id:
			kept.append(raw)
	screen.state.wizard["placements"] = kept
	screen.refresh()


static func show_tab(screen: Object, tab: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null or not ["customs", "league"].has(tab):
		return
	sheet.tab = tab
	screen.refresh()


static func show_league(screen: Object, competition_id: String) -> void:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return
	sheet.league = competition_id
	screen.refresh()


static func type(screen: Object, code: int, ch: String) -> bool:
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null or (ch == "" and code == KEY_BACKSPACE and sheet.query == ""):
		return false
	var typed: Array = LeagueTextField.type_char(sheet.query, ch) if ch != "" \
		else LeagueTextField.type_name(sheet.query, code)
	if not bool(typed[0]):
		return false
	sheet.query = str(typed[1]).to_lower()
	screen.refresh()
	return true
