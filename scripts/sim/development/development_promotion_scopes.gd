class_name DevelopmentPromotionScopes
extends RefCounted


static func promotions(ctx: Dictionary) -> Array:
	var found: Array = []
	var player_id := str(ctx.get("player_id", ""))
	if player_id != "":
		found.append_array(_promoted_player(player_id))
	found.append_array(_ai_records(ctx))
	return found


static func _promoted_player(player_id: String) -> Array:
	var found: Array = []
	var player := PLDatabase.row(
		"SELECT id, club_id, roster, squad, number FROM player WHERE id = ?;", [player_id])
	if player.is_empty():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROMOTION,
			"%s vanished in the promotion" % player_id))
		return found
	if str(player.get("roster", "")) != "senior":
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROMOTION,
			"%s did not become senior" % player_id))
	if str(player.get("club_id", "")) == "":
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROMOTION,
			"%s has no club after promotion" % player_id))
	var contract := PLDatabase.row(
		"SELECT player_id FROM player_contract WHERE player_id = ? AND status = 'active';",
		[player_id])
	if contract.is_empty():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROMOTION,
			"%s holds no senior contract" % player_id))
	var registration := PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE player_id = ? "
		+ "AND state <> 'closed';", [player_id])
	if registration.is_empty():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROMOTION,
			"%s holds no senior registration" % player_id))
	return found


static func _ai_records(ctx: Dictionary) -> Array:
	var found: Array = []
	var raw: Variant = ctx.get("records", [])
	if not raw is Array or (raw as Array).is_empty():
		return found
	var monthly := str(ctx.get("trigger", "")) != "rollover"
	var cap := int(ctx.get("cap", AcademyPromotion.AI_MONTH_CAP))
	var totals := {}
	var previous := {}
	for row in (raw as Array):
		if not row is Dictionary:
			continue
		var record: Dictionary = row
		var club_id := str(record.get("club_id", ""))
		var label := "%s at %s" % [str(record.get("player_id", "")), club_id]
		if int(record.get("age", 0)) < AcademyPromotion.AI_AGE:
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_AI_PROMOTION,
				"%s was promoted at age %d" % [label, int(record.get("age", 0))]))
		else:
			found.append_array(_eligibility(record, label))
		if not previous.has(club_id):
			previous[club_id] = {"depths": {}}
		found.append_array(_running(previous[club_id], record, label))
		totals[club_id] = int(totals.get(club_id, 0)) + 1
		if monthly and cap >= 0 and int(totals[club_id]) > cap:
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_AI_PROMOTION,
				"%s pushed %s past %d monthly call-ups" % [label, club_id, cap]))
	return found


static func _eligibility(record: Dictionary, label: String) -> Array:
	var found: Array = []
	if str(record.get("reason", "")) == "completeness":
		var short: Dictionary = MarketCompleteness.shortfall(str(record.get("club_id", "")))
		if int(short.get("players", 0)) <= 0 and int(short.get("keepers", 0)) <= 0:
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_AI_PROMOTION,
				"%s claimed a matchday shortage the club did not have" % label))
		return found
	var group := str(record.get("group", ""))
	var snapshot := {
		"median": int(record.get("median", 0)),
		"senior_count": int(record.get("senior_count_before", 0)),
		"groups": {group: int(record.get("group_depth_before", 0))},
	}
	var verdict := AcademyPromotion.ai_qualifies(int(record.get("age", 0)),
		int(record.get("ovr", 0)), group, snapshot)
	if not bool(verdict.get("ok", false)):
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_AI_PROMOTION,
			"%s did not qualify on merit or need" % label))
	return found


static func _running(state: Dictionary, record: Dictionary, label: String) -> Array:
	var found: Array = []
	var group := str(record.get("group", ""))
	var senior_before := int(record.get("senior_count_before", 0))
	var depth_before := int(record.get("group_depth_before", 0))
	var depths: Dictionary = state.get("depths", {})
	var stale := state.has("senior_count") \
		and senior_before != int(state.get("senior_count", 0))
	if depths.has(group) and depth_before != int(depths.get(group, 0)):
		stale = true
	if stale:
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_AI_PROMOTION,
			"%s read stale running counts" % label))
	state["senior_count"] = senior_before + 1
	depths[group] = depth_before + 1
	state["depths"] = depths
	return found
