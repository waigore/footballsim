class_name CzechBTeams
extends RefCounted


const FIRST := "CZ1"
const SECOND := "CZ2"
const CUP := "CZC"
const META := "cze_dropped"
const DROP_REASON := "SENIOR ENTERED THE TIER"
const CUP_TIER := 3
const SPEC := {"second": SECOND, "cup": CUP, "meta": META, "label": DROP_REASON,
	"country": "CZE", "cup_tier": CUP_TIER}


static func reason(save: LeagueSave, club_id: String) -> String:
	return ReserveBTeams.reason(save, club_id, META, DROP_REASON)


static func resolve(season: LeagueSeason) -> Dictionary:
	return ReserveFloor.resolve(season, SPEC)
