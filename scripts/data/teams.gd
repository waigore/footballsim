class_name TeamData
extends RefCounted


const REFEREE := "M. OLIVER"

const DEFAULT_FORMATION := Formations.DEFAULT_FORMATION
const DEFENDER_JOBS := Formations.DEFENDER_JOBS
const FORMATIONS := Formations.FORMATIONS


static func team_ids(competition_id: String = "") -> Array:
	return PLRepository.shared().club_ids(competition_id)

static func get_team(id: String) -> Dictionary:
	return PLRepository.shared().team(id)

static func other(id: String) -> String:
	return "ENG-MCI1" if id == "ENG-MUN1" else "ENG-MUN1"


static func is_catalogue(formation: String) -> bool:
	return Formations.is_catalogue(formation)

static func jobs(formation: String) -> Array:
	return Formations.jobs(formation)

static func slot_at(formation: String, index: int) -> Vector2:
	return Formations.slot_at(formation, index)

static func shirt_for(formation: String, role: String, taken: Dictionary) -> int:
	return Formations.shirt_for(formation, role, taken)

static func slots(formation: String) -> Dictionary:
	return Formations.slots(formation)

static func formation_slot(team: Dictionary, role: String) -> Vector2:
	return Formations.formation_slot(team, role)

static func formation_slot_for(formation: String, role: String) -> Vector2:
	return Formations.formation_slot_for(formation, role)
