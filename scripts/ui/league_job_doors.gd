class_name LeagueJobDoors
extends RefCounted


static func press(screen: Object, id: String) -> bool:
	if id.begins_with("jobnews:"):
		screen.job_id = "N" + id.substr(8)
		LeagueDoors.go(screen, screen.MODE_JOB)
		screen.refresh()
		return true
	if id.begins_with("jobman:"):
		screen.manager_requested.emit(id.substr(7))
		return true
	if id.begins_with("job:"):
		screen.job_id = id.substr(4)
		LeagueDoors.go(screen, screen.MODE_JOB)
		screen.refresh()
		return true
	if id.begins_with("jsack:"):
		_act(screen, JobDoors.sack(_save(screen), id.substr(6), _date(screen)))
		return true
	if id.begins_with("jpromote:"):
		_act(screen, JobDoors.promote(_save(screen), id.substr(9), _date(screen)))
		return true
	if id.begins_with("jpick:"):
		screen.job_pick_club = id.substr(6)
		screen.state.job_query = ""
		LeagueDoors.go(screen, screen.MODE_JOB_PICK)
		screen.refresh()
		return true
	if id.begins_with("jappoint:"):
		var parts := _pair(id.substr(9))
		_act(screen, JobDoors.appoint(_save(screen), str(parts[0]), str(parts[1]),
			_date(screen)))
		return true
	if id.begins_with("junblock:"):
		var parts := _pair(id.substr(9))
		_act(screen, JobDoors.block(str(parts[0]), str(parts[1]), _date(screen), false))
		return true
	if id.begins_with("jblock:"):
		var parts := _pair(id.substr(7))
		_act(screen, JobDoors.block(str(parts[0]), str(parts[1]), _date(screen), true))
		return true
	return false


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
