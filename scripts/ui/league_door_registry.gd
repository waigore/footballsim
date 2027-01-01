class_name LeagueDoorRegistry
extends RefCounted

const ACTION_AUTHORITY := {
	"calendar": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"club:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"manager:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"menu": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"player:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"podium": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"system": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"table": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



const ADDRESSES := {"club": "club", "player": "player", "manager": "manager"}

const NAVIGATION := ["menu", "table", "calendar", "podium", "system"]


static func owners() -> Array:
	return [
		LeagueStatsActions, LeagueEuropeActions, LeagueConmebolActions, LeagueAfcActions,
		LeagueReportActions, LeagueInterestDoors, LeaguePulseDoors,
		LeagueCupDoors, LeagueCompDoors, LeagueMarketDoors, LeagueNewsDoors, LeagueJobDoors,
		LeagueGoalDoors,
		LeagueSeasonDoors,
		LeagueSaveDoors, LeagueDetailDoors, LeagueWizardActions, LeagueSystemActions,
		LeaguePanelDoors, LeagueRulesDoors, LeaguePlaceDoors,
	]


static func navigation() -> Array:
	return NAVIGATION


static func press(screen: Object, id: String) -> bool:
	for owner in owners():
		if bool((owner as GDScript).press(screen, id)):
			return true
	var split := id.find(":")
	var kind := str(ADDRESSES.get(id.left(split), "")) if split > 0 else ""
	if kind != "":
		return _address(screen, kind, id.substr(split + 1))
	if NAVIGATION.has(id):
		_navigate(screen, id)
		return true
	return false


static func _address(screen: Object, kind: String, rest: String) -> bool:
	if kind == "club":
		screen.club_requested.emit(rest)
		return true
	if kind == "manager":
		screen.entity_requested.emit(WikiModel.MANAGER, rest)
		return true
	screen.entity_requested.emit(WikiModel.PLAYER, rest)
	return true


static func _navigate(screen: Object, door: String) -> void:
	match door:
		"menu":
			screen.pages.close()
		"table":
			LeagueDoors.open_table(screen)
		"calendar":
			LeagueDoors.open_calendar(screen)
		"podium":
			LeagueDoors.read_podium(screen)
		_:
			LeagueSystemActions.open(screen)