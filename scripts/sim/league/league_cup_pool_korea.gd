class_name LeagueCupPoolKorea
extends RefCounted


const CUP := "KORC"
const TOP := "KL1"
const SECOND := "KL2"
const ROUND := "R32"


static func rows(played_index: int) -> Array:
	var out: Array = []
	for club_id in LeagueCupPoolRows.stubs(CUP):
		out.append(LeagueCupPoolRows.row(CUP, str(club_id), ROUND, "STUB SLOT"))
	for club_id in LeagueCupPoolRows.tier(SECOND, played_index):
		out.append(LeagueCupPoolRows.row(CUP, str(club_id), ROUND, "K LEAGUE 2"))
	for club_id in LeagueCupPoolRows.tier(TOP, played_index):
		out.append(LeagueCupPoolRows.row(CUP, str(club_id), ROUND, "K LEAGUE 1"))
	return out
