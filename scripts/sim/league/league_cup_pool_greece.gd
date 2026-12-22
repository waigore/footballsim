class_name LeagueCupPoolGreece
extends RefCounted


const R1_FIELD := 36
const GREECE := {"cup": "GFC", "second": "GSL2", "second_label": "SUPER LEAGUE 2",
	"top": "GSL", "top_label": "SUPER LEAGUE", "field": R1_FIELD}
const CZECHIA := {"cup": "CZC", "second": "CZ2", "second_label": "CHANCE NARODNI LIGA",
	"top": "CZ1", "top_label": "CHANCE LIGA", "field": 32}
const AUSTRIA := {"cup": "OFC", "second": "AL2", "second_label": "2. LIGA",
	"top": "ABL", "top_label": "BUNDESLIGA", "field": 52, "top_round": "R1"}


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var out := stagger(GREECE, played_index)
	out.append_array(super_cup_rows(played_index, winners, runners))
	return out


static func stagger(spec: Dictionary, played_index: int) -> Array:
	var cup := str(spec["cup"])
	var field: Array = []
	for club_id in LeagueCupPoolRows.tier(str(spec["second"]), played_index):
		if ReserveBTeams.is_filial(str(club_id)):
			continue
		field.append({"club": str(club_id), "source": str(spec["second_label"])})
	for club_id in LeagueCupPoolRows.stubs(cup):
		if ReserveBTeams.is_filial(str(club_id)):
			continue
		field.append({"club": str(club_id), "source": "STUB SLOT"})
	var out: Array = []
	for cell in field.slice(0, int(spec["field"])):
		var row: Dictionary = cell
		out.append(LeagueCupPoolRows.row(cup, str(row["club"]), "R1", str(row["source"])))
	for club_id in LeagueCupPoolRows.tier(str(spec["top"]), played_index):
		out.append(LeagueCupPoolRows.row(cup, str(club_id), str(spec.get("top_round", "R32")),
			str(spec["top_label"])))
	return out


static func super_cup_rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var table := LeagueCupPoolRows.places(played_index, "GSL")
	if table.is_empty():
		return []
	var champion := str(table[0])
	var winner := str(winners.get("GFC", ""))
	var other := winner
	var source := "GREEK CUP WINNER"
	if other == "" or other == champion:
		var runner := str(runners.get("GFC", ""))
		if runner == "" or runner == champion:
			return []
		other = runner
		source = "DOUBLE · GFC RUNNER-UP" if winner != "" else "GFC OFF · GFC RUNNER-UP"
	return [
		LeagueCupPoolRows.row("GSC", champion, "F", "GSL 1ST"),
		LeagueCupPoolRows.row("GSC", other, "F", source),
	]
