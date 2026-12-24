class_name LeagueCupPoolDenmark
extends RefCounted


const CUP := "DBP"
const TOP := "DSL"
const SECOND := "DSL2"
const TOP_SOURCE := "3F SUPERLIGA"
const SECOND_SOURCE := "BETINIA LIGA"
const HOLDER_SOURCE := "DBU POKALEN HOLDER"
const STUB_SOURCE := "STUB SLOT"
const TOP_ROUND := 6


static func rows(played_index: int, winners: Dictionary, _runners: Dictionary) -> Array:
	var ranked := LeagueCupPoolRows.tier(TOP, played_index)
	var top_six: Array = []
	for i in range(mini(TOP_ROUND, ranked.size())):
		top_six.append(str(ranked[i]))
	var field: Array = []
	for i in range(TOP_ROUND, ranked.size()):
		field.append(str(ranked[i]))
	var second_ids := {}
	for club_id in LeagueCupPoolRows.tier(SECOND, played_index):
		if ReserveBTeams.is_filial(str(club_id)):
			continue
		second_ids[str(club_id)] = true
		field.append(str(club_id))
	var stub_ids := {}
	for club_id in LeagueCupPoolRows.stubs(CUP):
		stub_ids[str(club_id)] = true
		field.append(str(club_id))
	var holder := str(winners.get(CUP, ""))
	var swapped := false
	if holder != "" and not top_six.has(holder) and field.has(holder):
		var displaced := str(top_six.pop_back())
		top_six.append(holder)
		field.erase(holder)
		field.append(displaced)
		swapped = true
	var out: Array = []
	for club_id in top_six:
		var source := HOLDER_SOURCE if swapped and club_id == holder else TOP_SOURCE
		out.append(LeagueCupPoolRows.row(CUP, club_id, "R2", source))
	for club_id in field:
		var source := TOP_SOURCE
		if stub_ids.has(club_id):
			source = STUB_SOURCE
		elif second_ids.has(club_id):
			source = SECOND_SOURCE
		out.append(LeagueCupPoolRows.row(CUP, club_id, "R1", source))
	return out
