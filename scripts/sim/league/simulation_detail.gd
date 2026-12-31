class_name SimulationDetail
extends RefCounted


const FULL := SimulationDetailReads.FULL
const FAST := SimulationDetailReads.FAST
const CODE_CUSTOM_CLUB := SimulationDetailReads.CODE_CUSTOM_CLUB
const CODE_CUSTOM_COMPETITION := SimulationDetailReads.CODE_CUSTOM_COMPETITION
const CODE_UNKNOWN_COUNTRY := SimulationDetailQueue.CODE_UNKNOWN_COUNTRY
const CODE_UNKNOWN_COMPETITION := SimulationDetailQueue.CODE_UNKNOWN_COMPETITION
const CODE_INVALID_FLOOR := SimulationDetailQueue.CODE_INVALID_FLOOR
const CODE_INVALID_DETAIL := SimulationDetailQueue.CODE_INVALID_DETAIL
const CODE_LAST_FULL := SimulationDetailQueue.CODE_LAST_FULL
const CODE_WRITE_FAILED := SimulationDetailQueue.CODE_WRITE_FAILED
const LAST_FULL_REASON := SimulationDetailQueue.LAST_FULL_REASON


static func effective_detail(save: LeagueSave, competition_id: String) -> String:
	return SimulationDetailReads.effective_detail(save, competition_id)


static func summary(save: LeagueSave) -> Dictionary:
	return SimulationDetailReads.summary(save)


static func lock_of(save: LeagueSave, competition_id: String) -> Dictionary:
	return SimulationDetailReads.lock_of(save, competition_id)


static func next_boundary(save: LeagueSave, competition_id: String) -> Dictionary:
	return SimulationDetailReads.next_boundary(save, competition_id)


static func queue_nation_floor(save: LeagueSave, country: String, floor_id: String) -> Dictionary:
	return SimulationDetailQueue.queue_nation_floor(save, country, floor_id)


static func queue_competition(save: LeagueSave, competition_id: String,
		target_detail: String) -> Dictionary:
	return SimulationDetailQueue.queue_competition(save, competition_id, target_detail)


static func cancel_nation(save: LeagueSave, country: String) -> Dictionary:
	return SimulationDetailQueue.cancel_nation(save, country)


static func cancel_competition(save: LeagueSave, competition_id: String) -> Dictionary:
	return SimulationDetailQueue.cancel_competition(save, competition_id)


static func cancel_all(save: LeagueSave) -> Dictionary:
	return SimulationDetailQueue.cancel_all(save)


static func apply_rollover(season: LeagueSeason, hemisphere: String, competitions: Array,
		next_index: int, start_date: String) -> Dictionary:
	return SimulationDetailRollover.apply_transitions(season, hemisphere, competitions, next_index,
		start_date)
