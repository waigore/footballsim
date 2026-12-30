class_name LeagueDetailView
extends RefCounted


static func build(screen: Object) -> Dictionary:
	var touch := bool(screen.touch)
	var out := {"touch": touch, "name": "", "date": "", "day": "", "regions": [],
		"pending_count": 0, "pending_summary": "", "error": "", "status": "",
		"floor_open": ""}
	var raw: Variant = screen.get("season")
	if not raw is LeagueSeason:
		return out
	var season: LeagueSeason = raw
	var save: LeagueSave = season.save
	if save == null:
		return out
	var summary := SimulationDetail.summary(save)
	var state: Dictionary = screen.state.detail
	var toggled: Dictionary = state.get("toggled", {}) \
		if state.get("toggled") is Dictionary else {}
	var nations_by := {}
	var regions: Array = []
	for raw_region in summary.get("regions", []):
		var region: Dictionary = raw_region
		var nations: Array = []
		var full_n := 0
		var pending_n := 0
		var next_label := ""
		for raw_nation in region.get("nations", []):
			var nation: Dictionary = raw_nation
			nations_by[str(nation["country"])] = nation
			if str(nation.get("current_floor", "")) != "":
				full_n += 1
			if bool(nation.get("has_pending", false)):
				pending_n += 1
			if next_label == "":
				next_label = str(nation.get("next_season_label", ""))
			nations.append(_nation_row(nation))
		var region_id := str(region.get("id", ""))
		var expanded_default := full_n > 0 or pending_n > 0
		var expanded := bool(toggled[region_id]) if toggled.has(region_id) \
			else expanded_default
		regions.append({"id": region_id, "label": str(region.get("label", "")),
			"nations": nations, "full": full_n, "playable": nations.size(),
			"pending": pending_n, "expanded": expanded,
			"next_season_label": next_label})
	out["regions"] = regions
	out["pending_count"] = int(summary.get("pending_count", 0))
	out["pending_summary"] = _pending_summary(summary, nations_by)
	out["name"] = save.name()
	out["date"] = save.current_date()
	out["day"] = FixtureCalendar.day_label(str(out["date"]))
	out["floor_open"] = str(state.get("floor_open", ""))
	out["error"] = str(state.get("error", ""))
	return out


static func _nation_row(nation: Dictionary) -> Dictionary:
	var country := str(nation.get("country", ""))
	var current_floor := str(nation.get("current_floor", ""))
	var target_floor := str(nation.get("target_floor", ""))
	var has_pending := bool(nation.get("has_pending", false))
	var lock_reason := str(nation.get("lock_reason", ""))
	var locked := lock_reason != ""
	var season_label := str(nation.get("next_season_label", ""))
	var effective := target_floor if has_pending else current_floor
	var choices := LeagueFloors.floor_choices(country)
	var labels: Array = []
	var ids: Array = []
	var chosen := 0
	for i in range(choices.size()):
		var row: Dictionary = choices[i]
		labels.append(str(row.get("label", "")))
		ids.append(str(row.get("id", "")))
		if str(row.get("id", "")) == effective:
			chosen = i
	var badge := "FAST"
	var kind := "fast"
	if locked:
		badge = "LOCKED · FULL"
		kind = "locked"
	elif has_pending:
		var to_fast := current_floor != "" and target_floor == ""
		badge = ("→ FAST %s" if to_fast else "→ FULL %s") % season_label
		kind = "to_fast" if to_fast else "to_full"
	elif current_floor != "":
		badge = "FULL"
		kind = "full"
	return {"country": country, "name": country.to_upper(), "labels": labels, "ids": ids,
		"chosen": chosen, "badge": badge, "kind": kind, "locked": locked,
		"lock_reason": lock_reason, "has_pending": has_pending,
		"next_season_label": season_label,
		"pending_note": "Takes effect at %s rollover" % season_label if has_pending else ""}


static func _pending_summary(summary: Dictionary, nations_by: Dictionary) -> String:
	var order: Array = []
	var groups := {}
	for raw in summary.get("pending_items", []):
		var entry: Dictionary = raw
		var country := str(entry.get("country", ""))
		if country == "":
			continue
		if not groups.has(country):
			groups[country] = []
			order.append(country)
		(groups[country] as Array).append(entry)
	if order.is_empty():
		return ""
	var parts: Array = []
	for raw_country in order:
		var country := str(raw_country)
		var nation: Dictionary = nations_by.get(country, {})
		var target := str(nation.get("target_floor", ""))
		var label := LeagueFloors.floor_label(country, target)
		var detail := "FAST" if target == "" else "FULL"
		var season_label := str(nation.get("next_season_label", ""))
		if season_label == "":
			var first: Dictionary = (groups[country] as Array)[0]
			season_label = str(first.get("next_season_label", ""))
		parts.append("%s → %s (%s) at %s" % [country, label, detail, season_label])
	return "Queued: " + "; ".join(PackedStringArray(parts)) + "."


static func region_summary(region: Dictionary) -> String:
	var base := "%d/%d FULL" % [int(region.get("full", 0)), int(region.get("playable", 0))]
	var pending := int(region.get("pending", 0))
	if pending > 0:
		return "%s · %d PENDING" % [base, pending]
	if int(region.get("full", 0)) == 0:
		return "%s · ALL FAST (next rollover: %s)" % [
			base, str(region.get("next_season_label", ""))]
	return base
