class_name StatCohortMembershipScopes
extends RefCounted

const ID_COHORTS := "C-STAT-04"
const FAMILIES := ["GK", "CB", "FB", "PIVOT", "WING", "CAM", "ST"]


static func cohorts(ctx: Dictionary) -> Array:
	var found: Array = []
	if bool(ctx.get("bad_membership", false)):
		found.append(ConstraintDomain.breach(ID_COHORTS,
			"a planted cohort admitted an ineligible entity"))
	var index := StatCohortIndex.shared()
	if not index.available():
		return found
	found.append_array(_families())
	found.append_array(_league_scope(index))
	found.append_array(_free_agents(index))
	return found


static func _families() -> Array:
	var found: Array = []
	for row in PLDatabase.rows("SELECT id, pos FROM player ORDER BY id;"):
		var pos := str((row as Dictionary).get("pos", ""))
		var family := str(MarketValuation.FAMILY.get(pos, pos))
		if not FAMILIES.has(family):
			found.append(ConstraintDomain.breach(ID_COHORTS,
				"player %s has unknown position family %s" % [
					str((row as Dictionary).get("id", "")), family]))
			if found.size() >= 8:
				break
	return found


static func _league_scope(index: StatCohortIndex) -> Array:
	var found: Array = []
	var scope_id := _first(index, "league")
	if scope_id == "":
		return found
	var dist := index.distribution("club.capacity", "league", scope_id)
	var expected := {}
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ?;", [scope_id]):
		expected[str((row as Dictionary).get("id", ""))] = true
	var values: Dictionary = dist.get("values", {})
	if values.size() != expected.size():
		found.append(ConstraintDomain.breach(ID_COHORTS,
			"the %s league cohort holds %d clubs, not %d" % [
				scope_id, values.size(), expected.size()]))
	for raw_id in values.keys():
		if not expected.has(str(raw_id)):
			found.append(ConstraintDomain.breach(ID_COHORTS,
				"club %s does not belong to the %s league" % [str(raw_id), scope_id]))
			break
	var world := index.distribution("club.capacity", "world", "")
	var world_values: Dictionary = world.get("values", {})
	for raw_id in values.keys():
		if not world_values.has(str(raw_id)):
			found.append(ConstraintDomain.breach(ID_COHORTS,
				"club %s is missing from the world cohort" % str(raw_id)))
			break
	var gk_dist := index.distribution("player.gk_div", "league", scope_id)
	if not gk_dist.is_empty():
		var gk_rows := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = ? AND p.gk_div IS NOT NULL;", [scope_id])
		var want := int(gk_rows.get("n", -1))
		if int(gk_dist.get("count", -2)) != want:
			found.append(ConstraintDomain.breach(ID_COHORTS,
				"the keeper glove cohort holds %d values, not %d" % [
					int(gk_dist.get("count", -2)), want]))
	var checked := 0
	for raw_id in values.keys():
		var club := str(raw_id)
		var country_id := index.scope_id_of("club.capacity", club, "country")
		var country_dist := index.distribution("club.capacity", "country", country_id)
		if country_id != "" and not (country_dist.get("values", {}) as Dictionary).has(club):
			found.append(ConstraintDomain.breach(ID_COHORTS,
				"club %s is missing from its country cohort" % club))
		var continent_id := index.scope_id_of("club.capacity", club, "continent")
		if continent_id == "":
			if not index.reading("club.capacity", club, "continent").is_empty():
				found.append(ConstraintDomain.breach(ID_COHORTS,
					"club %s gained an unmapped continent reading" % club))
		else:
			var cont_dist := index.distribution("club.capacity", "continent", continent_id)
			if not (cont_dist.get("values", {}) as Dictionary).has(club):
				found.append(ConstraintDomain.breach(ID_COHORTS,
					"club %s is missing from its continent cohort" % club))
		checked += 1
		if checked >= 3:
			break
	return found


static func _free_agents(index: StatCohortIndex) -> Array:
	var found: Array = []
	var scope_id := _first(index, "league")
	var free: Array = PLDatabase.rows("SELECT id FROM player WHERE club_id = '' ORDER BY id;")
	if free.is_empty():
		return found
	var league_dist := index.distribution("player.overall", "league", scope_id)
	var world_dist := index.distribution("player.overall", "world", "")
	var league_values: Dictionary = league_dist.get("values", {})
	var world_values: Dictionary = world_dist.get("values", {})
	for row in free:
		var pid := str((row as Dictionary).get("id", ""))
		if league_values.has(pid):
			found.append(ConstraintDomain.breach(ID_COHORTS,
				"free agent %s joined the league cohort" % pid))
			break
		if not world_values.has(pid):
			found.append(ConstraintDomain.breach(ID_COHORTS,
				"free agent %s is missing from the world cohort" % pid))
			break
	return found


static func _first(index: StatCohortIndex, scope: String) -> String:
	var ids: Array = index.scope_ids(scope)
	return str(ids[0]) if not ids.is_empty() else ""
