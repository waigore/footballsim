class_name LeagueCupPoolGreece
extends RefCounted


const R1_FIELD := 36


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var out: Array = []
	var field: Array = []
	for club_id in LeagueCupPoolRows._tier("GSL2", played_index):
		if ReserveBTeams.is_filial(str(club_id)):
			continue
		field.append({"club": str(club_id), "source": "SUPER LEAGUE 2"})
	for club_id in LeagueCupPoolRows._stubs("GFC"):
		if ReserveBTeams.is_filial(str(club_id)):
			continue
		field.append({"club": str(club_id), "source": "STUB SLOT"})
	if field.size() > R1_FIELD:
		field = field.slice(0, R1_FIELD)
	for cell in field:
		var row: Dictionary = cell
		out.append(LeagueCupPoolRows._row("GFC", str(row["club"]), "R1", str(row["source"])))
	for club_id in LeagueCupPoolRows._tier("GSL", played_index):
		out.append(LeagueCupPoolRows._row("GFC", str(club_id), "R32", "SUPER LEAGUE"))
	out.append_array(_super(played_index, winners, runners))
	return out


static func _super(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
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
		LeagueCupPoolRows._row("GSC", champion, "F", "GSL 1ST"),
		LeagueCupPoolRows._row("GSC", other, "F", source),
	]
