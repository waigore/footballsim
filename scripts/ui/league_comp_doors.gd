class_name LeagueCompDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"comp:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



const PREFIX := "comp:"


static func door_of(competition_id: String, save: LeagueSave = null) -> String:
	var current := save if save != null else LeagueSave.current
	if not _clickable(competition_id, current):
		return ""
	return PREFIX + competition_id


static func doors(screen: Object) -> Dictionary:
	var save := _save_of(screen)
	var out := {}
	if save == null:
		return out
	for cid in save.actives:
		_add(out, str(cid), save)
	for cid in LeagueCupActive.ids(save):
		_add(out, str(cid), save)
	for cid in LeagueContinental.active_ids(save):
		_add(out, str(cid), save)
	for cid in FriendliesQuery.tournaments_with_fixtures():
		var key := str(cid)
		out[key] = PREFIX + key
	return out


static func press(screen: Object, id: String) -> bool:
	if not id.begins_with(PREFIX):
		return false
	return open(screen, id.substr(PREFIX.length()))


static func open(screen: Object, competition_id: String) -> bool:
	var save := _save_of(screen)
	if not _clickable(competition_id, save):
		return false
	if Friendlies.is_friendly(competition_id):
		screen.state.cup_focus = competition_id
		LeagueDoors.go(screen, LeagueScreen.MODE_FRIENDLY)
		screen.refresh()
		return true
	var kind := CompetitionRules.kind(competition_id)
	if kind == "league":
		LeagueDoors.go(screen, LeagueScreen.MODE_TABLE)
		LeaguePanelDoors.attach_table(screen)
		screen.sheets.book.table.league_tab = competition_id
		screen.sheets.book.table.group_tab = ""
		screen.refresh()
		return true
	if CompetitionRules.is_cup(competition_id):
		return LeagueCupDoors.open_cup(screen, competition_id)
	return _open_continental(screen, competition_id)


static func _open_continental(screen: Object, competition_id: String) -> bool:
	var confederation := LeagueContinental.confederation_of(competition_id)
	if confederation == LeagueContinental.CONMEBOL:
		LeagueContinentalDoors.open_stage_region(screen, competition_id, "conmebol:")
		return true
	if confederation == LeagueContinental.AFC:
		screen.state.europe["tab"] = ""
		LeagueContinentalDoors.open_stage_region(screen, competition_id, "afc:")
		return true
	LeagueEuropeActions.open_stage(screen, competition_id)
	return true


static func _clickable(competition_id: String, save: LeagueSave) -> bool:
	if competition_id == "" or save == null:
		return false
	if Friendlies.is_friendly(competition_id):
		return FriendliesQuery.is_tournament(competition_id) \
			and _has_competition(competition_id) and _has_fixture(competition_id)
	if CompetitionRules.kind(competition_id) == "league":
		return save.actives.has(competition_id)
	if CompetitionRules.is_cup(competition_id):
		return LeagueCupActive.ids(save).has(competition_id)
	if CompetitionRules.is_continental(competition_id):
		return LeagueContinental.active_ids(save).has(competition_id)
	return false


static func _add(out: Dictionary, competition_id: String, save: LeagueSave) -> void:
	if _clickable(competition_id, save):
		out[competition_id] = PREFIX + competition_id


static func _save_of(screen: Object) -> LeagueSave:
	if screen == null:
		return LeagueSave.current
	var raw: Variant = screen.get("season")
	if raw is Object:
		var found: Variant = (raw as Object).get("save")
		if found is LeagueSave:
			return found as LeagueSave
	return LeagueSave.current


static func _has_competition(competition_id: String) -> bool:
	return not PLRepository.shared().competition(competition_id).is_empty()


static func _has_fixture(competition_id: String) -> bool:
	return FriendliesQuery.has_fixture(competition_id)
