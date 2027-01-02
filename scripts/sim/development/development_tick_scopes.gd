class_name DevelopmentTickScopes
extends RefCounted


const GLOVES := ["gk_diving", "gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes"]


static func bounds(month: String = "") -> Array:
	var found: Array = []
	var filter := ""
	var bindings: Array = []
	if month != "":
		filter = " WHERE d.last_tick_month = ?"
		bindings = [month]
	for row in PLDatabase.rows(
			"SELECT p.id, p.role, p.subs, d.sub_ceiling FROM player p "
			+ "JOIN player_development d ON d.player_id = p.id" + filter + ";", bindings):
		var id := str(row.get("id", ""))
		var role := str(row.get("role", ""))
		var subs := _json(row.get("subs"))
		var ceiling := _json(row.get("sub_ceiling"))
		if subs.is_empty():
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_BOUNDS,
				"%s carries no sub-stats" % id))
			continue
		for key in subs:
			var value := int(subs[key])
			if value < 1 or value > 99:
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_BOUNDS,
					"%s has %s at %d" % [id, key, value]))
			if role != "GK" and GLOVES.has(str(key)) and value > 0:
				var floor := int(ceiling.get(key, value))
				if value != floor:
					found.append(DevelopmentConstraints.breach(
						DevelopmentConstraints.ID_BOUNDS, "%s moved a frozen glove" % id))
			var cap := int(float(ceiling.get(key, 99.0)))
			if value > cap:
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_BOUNDS,
					"%s has %s over its ceiling" % [id, key]))
	return found


static func cards(month: String = "") -> Array:
	var found: Array = []
	var filter := ""
	var bindings: Array = []
	if month != "":
		filter = " WHERE d.last_tick_month = ?"
		bindings = [month]
	for row in PLDatabase.rows(
			"SELECT p.id, p.role, p.subs, p.ovr, p.pac, p.sho, p.pas, p.dri, p.def, p.phy, "
			+ "p.gk_div, p.gk_han, p.gk_kic, p.gk_ref, p.gk_spd, p.extras FROM player p "
			+ "JOIN player_development d ON d.player_id = p.id" + filter + ";", bindings):
		var id := str(row.get("id", ""))
		var subs := _json(row.get("subs"))
		if subs.is_empty():
			continue
		var ints := {}
		for key in subs:
			ints[str(key)] = int(subs[key])
		var extras := _json(row.get("extras"))
		var card := FCRatings.card(ints, str(row.get("role", "")),
			int(extras.get("international_reputation", 1)))
		if int(card["ovr"]) != int(row.get("ovr", 0)):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_CARD,
				"%s overall disagrees with the card" % id))
		var face: Dictionary = card["face"]
		var gk: Dictionary = card["gk"]
		if int(face.get("pace", 0)) != int(row.get("pac", 0)) \
				or int(face.get("shooting", 0)) != int(row.get("sho", 0)) \
				or int(face.get("passing", 0)) != int(row.get("pas", 0)) \
				or int(face.get("dribbling", 0)) != int(row.get("dri", 0)) \
				or int(face.get("defending", 0)) != int(row.get("def", 0)) \
				or int(face.get("physic", 0)) != int(row.get("phy", 0)):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_CARD,
				"%s face bars disagree with the card" % id))
		if int(gk.get("div", 0)) != int(row.get("gk_div", 0)) \
				or int(gk.get("han", 0)) != int(row.get("gk_han", 0)) \
				or int(gk.get("kic", 0)) != int(row.get("gk_kic", 0)) \
				or int(gk.get("ref", 0)) != int(row.get("gk_ref", 0)) \
				or int(gk.get("spd", 0)) != int(row.get("gk_spd", 0)):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_CARD,
				"%s keeper bars disagree with the card" % id))
	return found


static func determinism(ctx: Dictionary) -> Array:
	var found: Array = []
	var month := str(ctx.get("month", ""))
	if month == "":
		return found
	var save := LeagueSave.current
	if save == null:
		return found
	if str(save.meta.get(DevelopmentTick.LAST_MONTH_KEY, "")) != month:
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_DETERMINISM,
			"the month key was not recorded"))
		return found
	var before := fingerprint(month)
	var report := DevelopmentTick.month(save, month + "-01")
	if not bool(report.get("skipped", false)):
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_DETERMINISM,
			"a repeat month key was not a no-op"))
		return found
	if before != fingerprint(month):
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_DETERMINISM,
			"a repeat month key moved the cards"))
	return found


static func fingerprint(month: String = "") -> String:
	var parts := PackedStringArray()
	var filter := ""
	var bindings: Array = []
	if month != "":
		filter = " JOIN player_development d ON d.player_id = p.id WHERE d.last_tick_month = ?"
		bindings = [month]
	for row in PLDatabase.rows(
			"SELECT p.id, p.ovr, p.subs FROM player p" + filter + " ORDER BY p.id;", bindings):
		parts.append("%s|%s|%s" % [str(row.get("id", "")), str(row.get("ovr", "")),
			str(row.get("subs", ""))])
	var totals := PLDatabase.row(
		"SELECT COUNT(*) AS n, COALESCE(SUM(ovr), 0) AS o, "
		+ "COALESCE(SUM(LENGTH(subs)), 0) AS l FROM player;")
	return "%d|%s|%s|%s|%d" % [parts.size(), str(totals.get("n", 0)),
		str(totals.get("o", 0)), str(totals.get("l", 0)),
		String("\n").join(parts).hash()]


static func _json(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	return parsed if parsed is Dictionary else {}
