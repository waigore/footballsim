class_name PortugalBTeams
extends RefCounted


const DROP_REASON := ReserveBTeams.POR_LABEL
const SECOND := "LP2"
const META := ReserveBTeams.POR_META
const LOWER := "TDP"
const LOWER_TIER := 3
const SENIOR_LEAGUE := "LP1"


static func is_filial(club_id: String) -> bool:
	return ReserveBTeams.is_filial(club_id)


static func senior_of(club_id: String) -> String:
	return ReserveBTeams.senior_of(club_id)


static func tier_of(club_id: String) -> String:
	return ReserveBTeams.tier_of(club_id)


static func dropped(save: LeagueSave, club_id: String) -> bool:
	return ReserveBTeams.dropped(save, club_id, META)


static func reason(save: LeagueSave, club_id: String) -> String:
	return ReserveBTeams.reason(save, club_id, META, DROP_REASON)


static func clashes(actives: Array) -> Array:
	return ReserveBTeams.clashes(actives, SECOND, DROP_REASON)


static func resolve(season: LeagueSeason) -> Array:
	return ReserveBTeams.resolve(season, SECOND, META, DROP_REASON, LOWER, LOWER_TIER,
		SENIOR_LEAGUE)
