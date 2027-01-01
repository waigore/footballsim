class_name LeagueDetailDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"detail:cancel:": {"category": "god", "scope": "world", "sim_entry": ["SimulationDetail.cancel_nation"], "god_coupled": false},
	"detail:cancelall": {"category": "god", "scope": "world", "sim_entry": ["SimulationDetail.cancel_all"], "god_coupled": false},
	"detail:floor:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"detail:fold:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"detail:open": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"wlist:close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"wpick:": {"category": "god", "scope": "world", "sim_entry": ["SimulationDetail.queue_nation_floor"], "god_coupled": false},
}



static var ROUTES := {
	"detail:open": Callable(LeagueDetailDoors, "open"),
	"detail:fold:": Callable(LeagueDetailDoors, "fold"),
	"detail:floor:": Callable(LeagueDetailDoors, "open_floor"),
	"detail:cancel:": Callable(LeagueDetailDoors, "cancel"),
	"detail:cancelall": Callable(LeagueDetailDoors, "cancel_all"),
}


static func press(screen: Object, id: String) -> bool:
	if str(screen.get("mode")) == LeagueModes.MODE_DETAIL:
		if id.begins_with("wpick:"):
			var parts := id.substr(6).split(":", true, 1)
			if parts.size() == 2:
				pick(screen, str(parts[0]), str(parts[1]))
			return true
		if id == "wlist:close":
			close_floor(screen)
			return true
	return DoorRoutes.press(ROUTES, screen, id)


static func save_of(screen: Object) -> LeagueSave:
	var raw: Variant = screen.get("season")
	if not raw is LeagueSeason:
		return null
	return (raw as LeagueSeason).save


static func pending_count(screen: Object) -> int:
	var save := save_of(screen)
	if save == null:
		return 0
	return int(SimulationDetail.summary(save).get("pending_count", 0))


static func open(screen: Object, _rest: String = "") -> bool:
	if screen.season == null:
		return false
	screen.state.detail["error"] = ""
	screen.state.detail["floor_open"] = ""
	if screen.mode != LeagueModes.MODE_DETAIL:
		screen.pages.push_page()
	screen.mode = LeagueModes.MODE_DETAIL
	screen.refresh()
	return true


static func fold(screen: Object, region_id: String) -> bool:
	var state: Dictionary = screen.state.detail
	var toggled: Dictionary = state.get("toggled", {}) \
		if state.get("toggled") is Dictionary else {}
	var view := LeagueDetailView.build(screen)
	var current := true
	for raw in view.get("regions", []):
		var region: Dictionary = raw
		if str(region.get("id", "")) == region_id:
			current = bool(region.get("expanded", true))
			break
	toggled[region_id] = not current
	state["toggled"] = toggled
	if str(state.get("floor_open", "")) != "":
		state["floor_open"] = ""
	screen.refresh()
	return true


static func open_floor(screen: Object, country: String) -> bool:
	if country == "":
		return false
	screen.state.detail["floor_open"] = country
	screen.state.detail["error"] = ""
	screen.refresh()
	return true


static func close_floor(screen: Object) -> bool:
	if str(screen.state.detail.get("floor_open", "")) == "":
		return false
	screen.state.detail["floor_open"] = ""
	screen.refresh()
	return true


static func floor_open(screen: Object) -> String:
	return str(screen.state.detail.get("floor_open", ""))


static func floor_key(screen: Object, code: int) -> bool:
	var list: FloorList = screen.pinned.list if screen.pinned != null else null
	if list == null:
		return false
	match code:
		KEY_UP, KEY_W:
			list.move_mark(-1)
		KEY_DOWN, KEY_S:
			list.move_mark(1)
		KEY_HOME:
			list.mark_first()
		KEY_END:
			list.mark_last()
		KEY_PAGEUP:
			list.scroll_by(-FloorList.SCROLL_STEP)
		KEY_PAGEDOWN:
			list.scroll_by(FloorList.SCROLL_STEP)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			pick(screen, floor_open(screen), list.option_at(list.mark))
		_:
			return false
	return true


static func pick(screen: Object, country: String, floor_id: String) -> bool:
	var save := save_of(screen)
	if save == null or country == "":
		return false
	var result := SimulationDetail.queue_nation_floor(save, country, floor_id)
	screen.state.detail["floor_open"] = ""
	apply(screen, result)
	screen.refresh()
	return true


static func cancel(screen: Object, country: String) -> bool:
	var save := save_of(screen)
	if save == null or country == "":
		return false
	apply(screen, SimulationDetail.cancel_nation(save, country))
	screen.state.detail["floor_open"] = ""
	screen.refresh()
	return true


static func cancel_all(screen: Object, _rest: String = "") -> bool:
	var save := save_of(screen)
	if save == null:
		return false
	apply(screen, SimulationDetail.cancel_all(save))
	screen.state.detail["floor_open"] = ""
	screen.refresh()
	return true


static func apply(screen: Object, result: Dictionary) -> void:
	if bool(result.get("ok", false)):
		screen.state.detail["error"] = ""
		return
	var reason := str(result.get("reason", ""))
	screen.state.detail["error"] = reason if reason != "" else "That change could not be applied."
