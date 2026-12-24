class_name GreeceBTeams
extends RefCounted


const FIRST := "GSL"
const SECOND := "GSL2"
const CUP := "GFC"
const META := ReserveBTeams.GRE_META
const DROP_REASON := ReserveBTeams.GRE_LABEL
const CUP_TIER := 3
const SPEC := {"second": SECOND, "cup": CUP, "meta": META, "label": DROP_REASON,
	"country": "GRE", "cup_tier": CUP_TIER}


static func dropped(save: LeagueSave, club_id: String) -> bool:
	return ReserveBTeams.dropped(save, club_id, META)


static func reason(save: LeagueSave, club_id: String) -> String:
	return ReserveBTeams.reason(save, club_id, META, DROP_REASON)


static func is_filial(club_id: String) -> bool:
	return ReserveBTeams.is_filial(club_id)


static func resolve(season: LeagueSeason) -> Dictionary:
	return ReserveFloor.resolve(season, SPEC)
