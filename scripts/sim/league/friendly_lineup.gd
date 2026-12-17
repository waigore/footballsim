class_name FriendlyLineup
extends RefCounted


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	return LineupPick.pick(team, competition_id, stage)
