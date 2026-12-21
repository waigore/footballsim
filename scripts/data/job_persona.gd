class_name JobPersona
extends RefCounted


const BARS := ["reactive", "stubborn", "risk", "patience", "sub_style"]


static func profile(club_id: String) -> Dictionary:
	if club_id == "":
		return ManagerData.DEFAULT.duplicate(true)
	var manager_id := JobSeat.current_id(club_id)
	if manager_id == "":
		return ManagerData.profile(club_id)
	var manager := JobPeople.manager(manager_id)
	if manager.is_empty():
		return ManagerData.profile(club_id)
	return _from_manager(manager, TeamData.get_team(club_id))


static func name_for_club(club_id: String) -> String:
	var manager := JobSeat.current(club_id)
	if not manager.is_empty():
		return str(manager.get("name", "The manager"))
	return str(ManagerData.profile(club_id).get("name", "The manager"))


static func for_manager(manager_id: String) -> Dictionary:
	var manager := JobPeople.manager(manager_id)
	if manager.is_empty():
		return {}
	var club_id := club_of(manager_id)
	return _from_manager(manager, TeamData.get_team(club_id))


static func club_of(manager_id: String) -> String:
	return JobSeat.club_of(manager_id)


static func _from_manager(manager: Dictionary, club: Dictionary) -> Dictionary:
	var out := ManagerData.DEFAULT.duplicate(true)
	for key in BARS:
		out[key] = float(manager.get(key, out[key]))
	out["levers"] = JobPeople.levers(manager)
	out["formation"] = str(manager.get("formation", "4-2-3-1"))
	out["mentality"] = str(manager.get("mentality", "balanced"))
	out["trait"] = str(manager.get("trait", ""))
	if manager.has("press_trigger"):
		out["press_trigger"] = str(manager.get("press_trigger", ""))
	if manager.has("marking"):
		out["marking"] = str(manager.get("marking", ""))
	out["name"] = str(manager.get("name", "The manager"))
	out["club"] = str(club.get("short", ""))
	out["preferred_formation"] = str(manager.get("preferred_formation", ""))
	out["second_formation"] = str(manager.get("second_formation", ""))
	out["formation_source"] = str(manager.get("formation_source", ""))
	if str(out["preferred_formation"]) == "":
		out["preferred_formation"] = str(out["formation"])
	out["manager_id"] = str(manager.get("manager_id", ""))
	out["association"] = str(manager.get("association", ""))
	out["status"] = str(manager.get("status", ""))
	out["date_of_birth"] = str(manager.get("date_of_birth", ""))
	out["reputation"] = int(manager.get("reputation", 0))
	return out
