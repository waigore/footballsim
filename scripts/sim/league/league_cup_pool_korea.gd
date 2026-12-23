class_name LeagueCupPoolKorea
extends RefCounted


const CUP := "KORC"
const TOP := "KL1"
const SECOND := "KL2"
const LATE := 4


static func rows(played_index: int) -> Array:
	var out: Array = []
	for club_id in LeagueCupPoolRows._stubs(CUP):
		out.append(LeagueCupPoolRows._row(CUP, str(club_id), "R1", "STUB SLOT"))
	for club_id in LeagueCupPoolRows._tier(SECOND, played_index):
		out.append(LeagueCupPoolRows._row(CUP, str(club_id), "R2", "K LEAGUE 2"))
	var top := LeagueCupPoolRows._tier(TOP, played_index)
	var late := late_entrants(played_index, top)
	for club_id in top:
		if not late.has(club_id):
			out.append(LeagueCupPoolRows._row(CUP, str(club_id), "R3", "K LEAGUE 1"))
	for i in range(late.size()):
		out.append(LeagueCupPoolRows._row(CUP, str(late[i]), "R16", "K LEAGUE 1 TOP %d" % LATE))
	return out


static func late_entrants(played_index: int, top: Array) -> Array:
	var out: Array = []
	for club_id in LeagueCupPoolRows.places(played_index, TOP) + top:
		if out.size() >= LATE:
			break
		if top.has(club_id) and not out.has(club_id):
			out.append(club_id)
	return out
