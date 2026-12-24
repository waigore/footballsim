class_name LeagueAfcActions
extends RefCounted


static func open(screen: Object) -> void:
	LeagueContinentalDoors.open(screen,
		LeagueAfc.active_ids(LeagueContinentalDoors.save_of(screen)), LeagueModes.MODE_AFC)


static func open_stage(screen: Object, competition_id: String) -> void:
	LeagueContinentalDoors.open_stage(screen, competition_id, LeagueModes.MODE_AFC_STAGE)


static func press(screen: Object, id: String) -> bool:
	return LeagueContinentalDoors.press(screen, id, "afc:", LeagueModes.MODE_AFC_STAGE, true)
