class_name ClubLinkFlows
extends RefCounted


const KIND_LABELS := {"multi_club": "MULTI-CLUB", "affiliation": "STRATEGIC AFFILIATION",
	"scouting_pact": "SCOUTING PACT"}


static func clubs(ids: Array) -> Dictionary:
	var unique: Array = []
	for id in ids:
		if str(id) != "" and not unique.has(str(id)):
			unique.append(str(id))
	if unique.is_empty():
		return {}
	var marks := ",".join(PackedStringArray(unique.map(func(_id) -> String: return "?")))
	var out := {}
	for row in PLDatabase.rows(
			"SELECT id, name, abbr, country FROM club WHERE id IN (%s);" % marks, unique):
		out[str(row.get("id", ""))] = row
	return out


static func networks() -> Array:
	var groups := {}
	var order: Array = []
	var ids: Array = []
	for row in ClubLinks.active():
		var parent := str(row.get("parent_club_id", ""))
		var key := str(row.get("group_name", ""))
		key = key if key != "" else parent
		if not groups.has(key):
			groups[key] = {"id": key, "group": str(row.get("group_name", "")), "hub_id": parent,
				"members": [parent], "kinds": [], "links": 0, "parents": {}}
			order.append(key)
		var group: Dictionary = groups[key]
		var feeder := str(row.get("feeder_club_id", ""))
		for club in [parent, feeder]:
			if not (group["members"] as Array).has(club):
				(group["members"] as Array).append(club)
		var kind := str(row.get("kind", ""))
		if not (group["kinds"] as Array).has(kind):
			(group["kinds"] as Array).append(kind)
		group["links"] = int(group["links"]) + 1
		var counts: Dictionary = group["parents"]
		counts[parent] = int(counts.get(parent, 0)) + 1
		if int(counts[parent]) > int(counts.get(str(group["hub_id"]), 0)):
			group["hub_id"] = parent
		ids.append_array([parent, feeder])
	var names := clubs(ids)
	var out: Array = []
	for key in order:
		out.append(_network_row(groups[key], names))
	out.sort_custom(func(a, b) -> bool:
		return int((a as Dictionary)["clubs"]) > int((b as Dictionary)["clubs"]))
	return out


static func club_moves(club_id: String, since_season: int) -> Array:
	if club_id == "" or not PLDatabase.table_exists("deal"):
		return []
	return club_moves_for(club_id, ClubLinks.for_club(club_id), since_season)


static func club_moves_for(club_id: String, links: Array, since_season: int) -> Array:
	if club_id == "" or not PLDatabase.table_exists("deal") or links.is_empty():
		return []
	var partners: Array = []
	for row in links:
		var other := str(row.get("feeder_club_id", ""))
		if other == club_id:
			other = str(row.get("parent_club_id", ""))
		partners.append(other)
	if partners.is_empty():
		return []
	var marks := ",".join(PackedStringArray(partners.map(func(_id) -> String: return "?")))
	var args: Array = [club_id, club_id, since_season]
	args.append_array(partners)
	args.append_array(partners)
	return PLDatabase.rows(
		"SELECT d.id, d.kind, d.fee, d.sell_on, d.season_index, d.player_id, "
		+ "d.from_club_id, d.to_club_id, p.name AS player_name, "
		+ "fc.name AS from_name, tc.name AS to_name FROM deal d "
		+ "LEFT JOIN player p ON p.id = d.player_id "
		+ "LEFT JOIN club fc ON fc.id = d.from_club_id "
		+ "LEFT JOIN club tc ON tc.id = d.to_club_id "
		+ "WHERE d.state = 'signed' AND (d.from_club_id = ? OR d.to_club_id = ?) "
		+ "AND d.season_index >= ? AND (d.from_club_id IN (%s) OR d.to_club_id IN (%s)) "
		% [marks, marks] + "ORDER BY d.signed_on DESC, d.id LIMIT 12;", args)


static func corridors(season_index: int, limit: int) -> Array:
	if not PLDatabase.table_exists("deal"):
		return []
	return PLDatabase.rows(
		"SELECT fc.country AS from_country, tc.country AS to_country, COUNT(*) AS deals, "
		+ "SUM(d.fee) AS fee FROM deal d JOIN club fc ON fc.id = d.from_club_id "
		+ "JOIN club tc ON tc.id = d.to_club_id WHERE d.state = 'signed' "
		+ "AND d.season_index = ? AND fc.country <> tc.country "
		+ "GROUP BY fc.country, tc.country ORDER BY deals DESC, fee DESC, "
		+ "fc.country, tc.country LIMIT ?;", [season_index, maxi(limit, 1)])


static func kind_label(kind: String) -> String:
	return str(KIND_LABELS.get(kind, kind.to_upper()))


static func filter_key(kind: String) -> String:
	match kind:
		ClubLinks.AFFILIATION, "affiliations":
			return "affiliations"
		ClubLinks.PACT, "pact":
			return "pact"
	return ClubLinks.MULTI if kind == ClubLinks.MULTI else kind


static func role_label(link: Dictionary, club_id: String) -> String:
	match str(link.get("kind", "")):
		ClubLinks.MULTI:
			return "SISTER"
		ClubLinks.PACT:
			return "PARTNER"
	return "PARENT" if str(link.get("parent_club_id", "")) == club_id else "FEEDER"


static func terms_text(link: Dictionary) -> String:
	var parts := PackedStringArray()
	var fee := int(link.get("annual_fee", 0))
	if fee > 0:
		parts.append("%s/YR" % MarketCurrency.format(fee))
	var sell_on := float(link.get("sell_on_rate", 0.0))
	if sell_on > 0.0:
		parts.append("SELL-ON %d%%" % int(round(sell_on * 100.0)))
	parts.append("FIRST OPTION %s" % ("ON" if int(link.get("first_option", 0)) != 0 else "OFF"))
	var loans := int(link.get("max_pair_loans", 0))
	parts.append("LOANS %s" % (str(loans) if loans > 0 else "DEFAULT"))
	return " · ".join(parts)


static func counts() -> Dictionary:
	var out := {"all": 0, "affiliations": 0, "multi_club": 0, "pact": 0}
	for row in ClubLinks.active():
		var key := filter_key(str((row as Dictionary).get("kind", "")))
		out["all"] = int(out["all"]) + 1
		if out.has(key):
			out[key] = int(out[key]) + 1
	return out


static func links(filter: String = "all") -> Array:
	var active := ClubLinks.active()
	var ids: Array = []
	for row in active:
		var link: Dictionary = row
		ids.append(str(link.get("parent_club_id", "")))
		ids.append(str(link.get("feeder_club_id", "")))
	var names := clubs(ids)
	var out: Array = []
	for row in active:
		var link: Dictionary = row
		var kind := str(link.get("kind", ""))
		if filter != "all" and filter_key(kind) != filter:
			continue
		var parent_id := str(link.get("parent_club_id", ""))
		var feeder_id := str(link.get("feeder_club_id", ""))
		var parent: Dictionary = names.get(parent_id, {})
		var feeder: Dictionary = names.get(feeder_id, {})
		out.append({
			"id": str(link.get("id", "")), "parent_id": parent_id,
			"parent_name": str(parent.get("name", parent_id)),
			"parent_abbr": str(parent.get("abbr", parent_id)),
			"parent_country": str(parent.get("country", "")), "feeder_id": feeder_id,
			"feeder_name": str(feeder.get("name", feeder_id)),
			"feeder_abbr": str(feeder.get("abbr", feeder_id)),
			"feeder_country": str(feeder.get("country", "")), "kind": kind,
			"kind_label": kind_label(kind), "annual_fee": int(link.get("annual_fee", 0)),
			"sell_on_rate": float(link.get("sell_on_rate", 0.0)),
			"first_option": int(link.get("first_option", 0)),
			"loan_wage_parent": int(link.get("loan_wage_parent", 0)),
			"max_pair_loans": int(link.get("max_pair_loans", 0)),
			"terms": terms_text(link), "origin": str(link.get("origin", "")),
			"created_on": str(link.get("created_on", "")),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := str(a.get("parent_name", ""))
		var right := str(b.get("parent_name", ""))
		if left != right:
			return left < right
		var lf := str(a.get("feeder_name", ""))
		var rf := str(b.get("feeder_name", ""))
		if lf != rf:
			return lf < rf
		return str(a.get("id", "")) < str(b.get("id", "")))
	return out


static func recent_moves(since_season: int, limit: int = 12) -> Array:
	if not PLDatabase.table_exists("deal") or not ClubLinks.available():
		return []
	return PLDatabase.rows(
		"SELECT d.id, d.kind, d.fee, d.sell_on, d.season_index, d.player_id, "
		+ "d.from_club_id, d.to_club_id, p.name AS player_name, "
		+ "fc.name AS from_name, tc.name AS to_name FROM deal d "
		+ "LEFT JOIN player p ON p.id = d.player_id "
		+ "LEFT JOIN club fc ON fc.id = d.from_club_id "
		+ "LEFT JOIN club tc ON tc.id = d.to_club_id "
		+ "WHERE d.state = 'signed' AND d.season_index >= ? AND EXISTS ("
		+ "SELECT 1 FROM club_link l WHERE l.status = 'active' AND ("
		+ "(l.parent_club_id = d.from_club_id AND l.feeder_club_id = d.to_club_id) OR "
		+ "(l.parent_club_id = d.to_club_id AND l.feeder_club_id = d.from_club_id))) "
		+ "ORDER BY d.signed_on DESC, d.id LIMIT ?;", [since_season, maxi(limit, 1)])


static func _network_row(group: Dictionary, names: Dictionary) -> Dictionary:
	var hub := str(group["hub_id"])
	var hub_row: Dictionary = names.get(hub, {})
	var label := str(group["group"])
	if label == "":
		label = str(hub_row.get("name", hub))
	var abbrs := PackedStringArray()
	for club in group["members"]:
		if str(club) != hub:
			abbrs.append(str((names.get(club, {}) as Dictionary).get("abbr", club)))
	var kinds := PackedStringArray()
	for kind in group["kinds"]:
		kinds.append(kind_label(str(kind)))
	return {"id": str(group["id"]), "hub_id": hub, "label": label.to_upper(),
		"hub_abbr": str(hub_row.get("abbr", hub)), "partners": " · ".join(abbrs),
		"kinds": " · ".join(kinds), "clubs": (group["members"] as Array).size(),
		"links": int(group["links"])}
