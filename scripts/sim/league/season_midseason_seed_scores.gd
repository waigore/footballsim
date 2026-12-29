class_name SeasonMidseasonSeedScores
extends RefCounted


static func collect(ctx: Dictionary) -> Dictionary:
	ctx["seed_scores"] = {}
	if str(ctx.get("saved_mode", "")) != "real":
		return {"ok": true}
	if not (ctx.get("placements", []) as Array).is_empty():
		return {"ok": true}
	var start := str(ctx.get("season_start", ""))
	if not SeasonStart.valid(start):
		return {"ok": true}
	var edge := SeasonStart.epoch(start)
	var align: Dictionary = ctx.get("align", {})
	var wanted: Array = ctx.get("wanted", [])
	var cids: Array = []
	for key in align.keys():
		var cid := str(key)
		if CustomCompetitionSchema.custom_id(cid) != "" or not wanted.has(cid):
			continue
		var info: Dictionary = align[key]
		if str(info.get("mode", "")) == "midseason" and int(info.get("years", 0)) == 0:
			cids.append(cid)
	if cids.is_empty():
		return {"ok": true}
	var marks := ConstraintCommon.marks(cids.size())
	var binds: Array = [edge] + cids
	var out := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, id, kickoff, home_club_id, away_club_id, home_goals, "
			+ "away_goals FROM fixture WHERE played = 1 AND kickoff < ? "
			+ "AND competition_id IN (" + marks + ");", binds):
		var key := "%s|%s|%s|%s" % [str(row.get("competition_id", "")),
			str(row.get("home_club_id", "")), str(row.get("away_club_id", "")),
			str(row.get("kickoff", ""))]
		out[key] = [int(row.get("home_goals", 0)), int(row.get("away_goals", 0))]
	ctx["seed_scores"] = out
	return {"ok": true}
