class_name TurkeyCupPools
extends RefCounted


const COUNTRY := "Turkey"


static func rebuild(season: LeagueSeason, played_index: int, winners: Dictionary,
		runners: Dictionary) -> Dictionary:
	return CountryCupPools.rebuild(season, COUNTRY, played_index, winners, runners)
