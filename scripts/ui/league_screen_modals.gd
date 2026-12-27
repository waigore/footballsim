class_name LeagueScreenModals
extends RefCounted

var screen = null
var watch_confirm: LeagueWatchConfirm = null


func _init(host: Control) -> void:
	screen = host


func delete_confirm_open() -> bool:
	return screen.mode == LeagueScreen.MODE_LOAD and screen.delete.is_open()


func overwrite_open() -> bool:
	var flow = screen.get("overwrite")
	return flow != null and flow.is_open()


func market_confirm_open() -> bool:
	var confirm = screen.get("market_confirm")
	return confirm != null and confirm.is_open()


func menu_open() -> bool:
	return str(screen.state.market_menu) != ""


func setup_confirm_open() -> bool:
	var confirm := LeagueSetupSheet.confirm_of(screen)
	return confirm != null and confirm.is_open()


func setup_picker_open() -> bool:
	if screen.mode != "setup":
		return false
	var setup := LeagueSetupSheet.sheet_of(screen)
	return setup != null and setup.picker_open and setup.strip.pick_list() != null


func place_picker_open() -> bool:
	if screen.mode != LeagueModes.MODE_PLACE:
		return false
	return LeaguePicker.active(LeaguePlaceSheet.sheet_of(screen))


func watch_confirm_open() -> bool:
	return watch_confirm != null and watch_confirm.is_open()


func modal() -> bool:
	return LeagueBusy.busy(screen) or delete_confirm_open() or overwrite_open() \
		or market_confirm_open() or setup_confirm_open() or watch_confirm_open() \
		or screen.interest.is_open()
