class_name FastMarketWindows
extends RefCounted


static func associations(fast_comps: Array, clubs: Dictionary) -> Dictionary:
	var comp_assoc := {}
	for raw in fast_comps:
		var cid := str(raw)
		var country := shipped_country(cid)
		var assoc := assoc_code(country)
		if assoc == "":
			for row in clubs.values():
				if str((row as Dictionary).get("competition_id", "")) == cid:
					assoc = str((row as Dictionary).get("country", ""))
					break
		if assoc == "":
			assoc = country.to_upper()
		comp_assoc[cid] = assoc
	var out := {}
	for cid in comp_assoc.keys():
		var assoc := str(comp_assoc[cid])
		if not out.has(assoc):
			out[assoc] = {"competitions": [], "clubs": []}
		(out[assoc]["competitions"] as Array).append(cid)
	for club_id in clubs.keys():
		var cid := str((clubs[club_id] as Dictionary).get("competition_id", ""))
		var assoc := str(comp_assoc.get(cid, ""))
		if assoc == "":
			continue
		(out[assoc]["clubs"] as Array).append(str(club_id))
	for assoc in out.keys():
		(out[assoc]["competitions"] as Array).sort()
		(out[assoc]["clubs"] as Array).sort()
	return out


static func shipped_country(competition_id: String) -> String:
	for country in LeaguePyramidLinks.BUILT_IN.keys():
		if (LeaguePyramidLinks.BUILT_IN[country] as Array).has(competition_id):
			return str(country)
	return ""


static func assoc_code(country: String) -> String:
	if country == "":
		return ""
	for code in MarketWindows.codes():
		if MarketWindows.name(str(code)) == country:
			return str(code)
	return ""


static func windows(label: String, assoc: String) -> Array:
	if MarketWindows.known(assoc):
		return MarketWindows.windows(label, assoc)
	if label.length() < 4:
		return []
	var start := int(label.substr(0, 4))
	var out: Array = []
	for raw in MarketWindows.data().get("defaults", []):
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		var open_on := dated(start, str(row.get("open", "")))
		var close_on := dated(start, str(row.get("close", "")))
		if open_on.length() == 10 and int(open_on.substr(5, 2)) < 6:
			open_on = FixtureCalendar.add_years(open_on, 1)
			close_on = FixtureCalendar.add_years(close_on, 1)
		row["open"] = open_on
		row["close"] = close_on
		if str(row["close"]) < str(row["open"]):
			row["close"] = FixtureCalendar.add_years(str(row["close"]), 1)
		row["season_label"] = label
		row["source"] = "generated"
		row["association"] = assoc
		row["window_id"] = "%s-%s" % [label, str(row.get("id", ""))]
		out.append(row)
	return out


static func dated(start_year: int, month_day: String) -> String:
	if month_day.length() != 5:
		return ""
	return "%d-%s" % [start_year, month_day]
