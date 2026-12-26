class_name GeometryDanishCup
extends RefCounted


const FIELD := 58


static func no_super_cup() -> bool:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition WHERE country = 'Denmark' "
		+ "AND json_extract(rules, '$.kind') = 'supercup';")
	return int(row.get("n", 0)) == 0


static func breaches() -> Array:
	var found: Array = []
	var field := 0
	for round_id in ["R1", "R2"]:
		field += LeagueCup.entrants("DBP", round_id).size()
	if field != FIELD:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"DBP holds %d entrants but its 58-club field says 58" % field))
	if not no_super_cup():
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"Denmark plays a super cup"))
	var dsl := {}
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ?;", ["DSL"]):
		dsl[str(row["id"])] = true
	for tie in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM cup_tie WHERE competition_id = 'DBP' "
			+ "AND round_id = 'R2';"):
		var home := str(tie["home_club_id"])
		var away := str(tie["away_club_id"])
		if dsl.has(home) and dsl.has(away):
			found.append(SeasonGeometryConstraints.breach(
				SeasonGeometryConstraints.ID_DANISH_CUP,
				"DBP round 2 draws %s against %s" % [home, away]))
	var ties_by_round := {"QF": [], "SF": []}
	for raw in PLDatabase.rows(
			"SELECT * FROM cup_tie WHERE competition_id = 'DBP' AND round_id IN ('QF', 'SF') "
			+ "AND winner_club_id <> '' ORDER BY round_id, tie_index;"):
		var row: Dictionary = raw
		(ties_by_round[str(row["round_id"])] as Array).append(row)
	var leg_counts := {}
	for raw in PLDatabase.rows(
			"SELECT id, stage FROM league_fixture WHERE competition_id = 'DBP' "
			+ "AND stage IN ('QF', 'SF');"):
		var fixture: Dictionary = raw
		var parts := str(fixture["id"]).split("-")
		if parts.size() < 5 or parts[2] != str(fixture["stage"]):
			continue
		var leg_key := "%s:%s" % [str(fixture["stage"]), parts[3]]
		leg_counts[leg_key] = int(leg_counts.get(leg_key, 0)) + 1
	for round_id in ["QF", "SF"]:
		for raw in ties_by_round[round_id]:
			var tie: Dictionary = raw
			var leg_key := "%s:%02d" % [round_id, int(tie["tie_index"])]
			if int(leg_counts.get(leg_key, 0)) != 2:
				found.append(SeasonGeometryConstraints.breach(
					SeasonGeometryConstraints.ID_DANISH_CUP,
					"DBP %s tie %d is not two legs" % [round_id, int(tie["tie_index"])]))
			var home_goals := int(tie.get("home_goals", 0))
			var away_goals := int(tie.get("away_goals", 0))
			var pens := int(tie.get("pens_home", -1)) >= 0
			if home_goals != away_goals:
				if pens:
					found.append(SeasonGeometryConstraints.breach(
						SeasonGeometryConstraints.ID_DANISH_CUP,
						"DBP %s tie %d went to penalties off a decided aggregate"
						% [round_id, int(tie["tie_index"])]))
				var want := str(tie["home_club_id"]) if home_goals > away_goals \
					else str(tie["away_club_id"])
				if str(tie["winner_club_id"]) != want:
					found.append(SeasonGeometryConstraints.breach(
						SeasonGeometryConstraints.ID_DANISH_CUP,
						"DBP %s tie %d did not resolve on aggregate"
						% [round_id, int(tie["tie_index"])]))
			elif not pens:
				found.append(SeasonGeometryConstraints.breach(
					SeasonGeometryConstraints.ID_DANISH_CUP,
					"DBP %s tie %d is level on aggregate with no shootout"
					% [round_id, int(tie["tie_index"])]))
	return found
