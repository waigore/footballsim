class_name LeagueJobDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"jappoint:": {"category": "god", "scope": "world", "sim_entry": ["JobDoors.appoint"], "god_coupled": false},
	"jblock:": {"category": "god", "scope": "world", "sim_entry": ["JobDoors.block"], "god_coupled": false},
	"job:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"jobman:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"jobnews:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"jpick:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"jpromote:": {"category": "god", "scope": "world", "sim_entry": ["JobDoors.promote"], "god_coupled": false},
	"jsack:": {"category": "god", "scope": "world", "sim_entry": ["JobDoors.sack"], "god_coupled": false},
	"junblock:": {"category": "god", "scope": "world", "sim_entry": ["JobDoors.block"], "god_coupled": false},
}



static var ROUTES := {
	"jobnews:": func(screen: Object, rest: String) -> bool:
		_open_job(screen, "N" + rest)
		return true,
	"jobman:": func(screen: Object, rest: String) -> bool:
		screen.manager_requested.emit(rest)
		return true,
	"job:": func(screen: Object, rest: String) -> bool:
		_open_job(screen, rest)
		return true,
	"jsack:": func(screen: Object, rest: String) -> bool:
		_act(screen, JobDoors.sack(_save(screen), rest, _date(screen)))
		return true,
	"jpromote:": func(screen: Object, rest: String) -> bool:
		_act(screen, JobDoors.promote(_save(screen), rest, _date(screen)))
		return true,
	"jpick:": func(screen: Object, rest: String) -> bool:
		screen.job_pick_club = rest
		screen.state.job_query = ""
		LeagueDoors.go(screen, screen.MODE_JOB_PICK)
		screen.refresh()
		return true,
	"jappoint:": func(screen: Object, rest: String) -> bool:
		var parts := _pair(rest)
		_act(screen, JobDoors.appoint(_save(screen), str(parts[0]), str(parts[1]),
			_date(screen)))
		return true,
	"junblock:": func(screen: Object, rest: String) -> bool:
		var parts := _pair(rest)
		_act(screen, JobDoors.block(str(parts[0]), str(parts[1]), _date(screen), false))
		return true,
	"jblock:": func(screen: Object, rest: String) -> bool:
		var parts := _pair(rest)
		_act(screen, JobDoors.block(str(parts[0]), str(parts[1]), _date(screen), true))
		return true,
}


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func _open_job(screen: Object, job_id: String) -> void:
	screen.job_id = job_id
	LeagueDoors.go(screen, screen.MODE_JOB)
	screen.refresh()


static func _act(screen: Object, _out: Dictionary) -> void:
	screen.refresh()


static func _pair(rest: String) -> Array:
	var cut := rest.find(":")
	if cut <= 0:
		return ["", ""]
	return [rest.substr(0, cut), rest.substr(cut + 1)]


static func _save(screen: Object) -> LeagueSave:
	if screen.season == null:
		return null
	return screen.season.save


static func _date(screen: Object) -> String:
	var save := _save(screen)
	return save.current_date() if save != null else ""
