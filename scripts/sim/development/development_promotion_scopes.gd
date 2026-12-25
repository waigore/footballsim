class_name DevelopmentPromotionScopes
extends RefCounted


static func promotions(ctx: Dictionary) -> Array:
	var found: Array = []
	var player_id := str(ctx.get("player_id", ""))
	if player_id == "":
		return found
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
