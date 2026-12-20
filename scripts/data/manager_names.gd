class_name ManagerNames
extends RefCounted


static func name_for_club(club_id: String) -> String:
	var manager := _seated_manager(club_id)
	if not manager.is_empty():
		return str(manager.get("name", "The manager"))
	return str(ManagerData.profile(club_id).get("name", "The manager"))


static func _seated_manager(club_id: String) -> Dictionary:
	if club_id == "" or not PLDatabase.table_exists("club_seat"):
		return {}
	var seat := PLDatabase.row("SELECT * FROM club_seat WHERE club_id = ?;", [club_id])
	if seat.is_empty():
		return {}
	var manager_id := str(seat.get("manager_id", "")) \
		if str(seat.get("state", "")) == "seated" else str(seat.get("caretaker_id", ""))
	if manager_id == "" or not PLDatabase.table_exists("manager"):
		return {}
	return PLDatabase.row("SELECT * FROM manager WHERE manager_id = ?;", [manager_id])
