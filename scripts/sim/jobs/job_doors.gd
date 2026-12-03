class_name JobDoors
extends RefCounted


static func sack(save: LeagueSave, club_id: String, date: String) -> Dictionary:
	return JobAppoint.sack(save, club_id, date, "god", false)


static func appoint(save: LeagueSave, club_id: String, manager_id: String,
		date: String) -> Dictionary:
	return JobAppoint.appoint(save, club_id, manager_id, date, {"god": true})


static func block(club_id: String, manager_id: String, date: String,
		on: bool) -> Dictionary:
	return JobAppoint.block(club_id, manager_id, date, on)


static func promote(save: LeagueSave, club_id: String, date: String) -> Dictionary:
	return JobAppoint.promote_caretaker(save, club_id, date)
