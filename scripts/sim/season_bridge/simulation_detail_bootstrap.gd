class_name SimulationDetailBootstrap
extends RefCounted


static func bootstrap_leagues(save: LeagueSave, competition_ids: Array,
		start: String, index: int) -> Dictionary:
	return SimulationDetailClubBootstrap.bootstrap_leagues(save, competition_ids, start, index)


static func bootstrap_clubs(save: LeagueSave, clubs: Array, competition_ids: Array,
		start: String, index: int) -> Dictionary:
	return SimulationDetailClubBootstrap.bootstrap_clubs(save, clubs, competition_ids, start,
		index)


static func bootstrap_promoted(save: LeagueSave, before: Dictionary, start: String,
		index: int) -> Array:
	return SimulationDetailClubBootstrap.bootstrap_promoted(save, before, start, index)
