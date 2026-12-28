class_name LeagueSetupPayloadScopes
extends RefCounted


static func regions(records: Array) -> Array:
	var found: Array = []
	var seen := {}
	for record in records:
		for country in ((record as Dictionary).get("countries", []) as Array):
			var name := str(country)
			if seen.has(name):
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_REGION, "%s is listed in %s and %s" % [name,
					str(seen[name]), str((record as Dictionary).get("id", ""))]))
				continue
			seen[name] = str((record as Dictionary).get("id", ""))
	for country in LeagueTiers.countries():
		if not seen.has(str(country)):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_REGION, "%s sits in no region" % str(country)))
	return found


static func payload(floors: Dictionary, competitions: Array, cups: Array) -> Array:
	var found: Array = []
	if floors.is_empty() and competitions.is_empty() and cups.is_empty():
		return found
	var derived := LeagueFloors.floor_set(floors)
	for cid in derived:
		if not (competitions as Array).has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s is in the close-up but not the payload" % str(cid)))
	for cid in competitions:
		if not derived.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s is in the payload but not the close-up" % str(cid)))
	for country in cups:
		if str(floors.get(str(country), LeagueFloors.OFF)) == LeagueFloors.OFF:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS, "%s runs cups with no floor" % str(country)))
	if (competitions as Array).is_empty():
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS, "the payload carries no competition"))
	return found


static func season_start(ctx: Dictionary) -> Array:
	var found: Array = []
	var calendar_keys := ctx.has("calendar_year_tiers") or ctx.has("split_year_tiers")
	var legacy_keys := ctx.has("europe_tiers") or ctx.has("south_tiers")
	if not calendar_keys and not legacy_keys:
		return found
	var calendar := int(ctx.get("calendar_year_tiers", ctx.get("south_tiers", 0)))
	var split := int(ctx.get("split_year_tiers", ctx.get("europe_tiers", 0)))
	var expected := "south_america" if calendar > split else "europe"
	if ctx.has("start") and not bool(ctx.get("override", false)):
		if str(ctx["start"]) != expected:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_START,
				"default start %s should be %s (calendar-year %d, split-year %d)"
				% [str(ctx["start"]), expected, calendar, split]))
	return found


static func season_alignment(ctx: Dictionary) -> Array:
	var found: Array = []
	for raw in ctx.get("alignment_cases", []):
		if not (raw is Dictionary):
			continue
		var held: Dictionary = raw
		var start := str(held.get("start", ""))
		var raw_rules: Variant = held.get("rules", {})
		var rules: Dictionary = raw_rules if raw_rules is Dictionary else {}
		var expect: Variant = held.get("expect", {})
		var wanted: Dictionary = expect if expect is Dictionary else {}
		var info := SeasonStart.classify_rules(rules, start)
		var mode := str(info.get("mode", ""))
		var years := int(info.get("years", 0))
		var aligned_start := str(info.get("start", ""))
		var aligned_end := str(info.get("end", ""))
		if mode != str(wanted.get("mode", "")) or years != int(wanted.get("years", 0)) \
				or aligned_start != str(wanted.get("start", "")) \
				or aligned_end != str(wanted.get("end", "")):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_START_ALIGN,
				"%s classified %s/%d/%s..%s, expected %s/%d/%s..%s" % [
					start, mode, years, aligned_start, aligned_end,
					str(wanted.get("mode", "")), int(wanted.get("years", 0)),
					str(wanted.get("start", "")), str(wanted.get("end", ""))]))
			continue
		if mode == "opening" and aligned_start != "" and aligned_start < str(info.get("epoch", "")):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_START_ALIGN,
				"an opening competition starts on %s before epoch %s" % [
					aligned_start, str(info.get("epoch", ""))]))
		if years != 0:
			var shifted := SeasonStart.shift_rules(rules, years)
			if not _shift_matches(rules, shifted, years):
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_START_ALIGN,
					"a date-bearing field did not shift by %d years" % years))
	return found


static func _shift_matches(before: Variant, after: Variant, years: int) -> bool:
	if before is Dictionary:
		if not (after is Dictionary):
			return false
		var left: Dictionary = before
		var right: Dictionary = after
		if left.size() != right.size():
			return false
		for key in left.keys():
			if not right.has(key) or not _shift_matches(left[key], right[key], years):
				return false
		return true
	if before is Array:
		if not (after is Array):
			return false
		var source: Array = before
		var target: Array = after
		if source.size() != target.size():
			return false
		for i in range(source.size()):
			if not _shift_matches(source[i], target[i], years):
				return false
		return true
	if SeasonStart.is_date(before):
		return str(after) == FixtureCalendar.add_years(str(before), years)
	return before == after


static func midseason_notes(ctx: Dictionary) -> Array:
	var found: Array = []
	for raw in ctx.get("note_cases", []):
		if not (raw is Dictionary):
			continue
		var held: Dictionary = raw
		var start := str(held.get("start", ""))
		var raw_comps: Variant = held.get("competitions", [])
		var comps: Array = raw_comps if raw_comps is Array else []
		var got := SeasonStart.midseason_note(start, comps)
		var expected := str(held.get("expect", ""))
		if got != expected:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_NOTE,
				"%s note read \"%s\", expected \"%s\"" % [start, got, expected]))
	return found


static func continental(ctx: Dictionary) -> Array:
	var found: Array = []
	var floors: Dictionary = ctx.get("floors", {})
	if floors.is_empty():
		return found
	for region in LeagueRegions.regions():
		var region_id := str((region as Dictionary).get("id", ""))
		var continental: Dictionary = (region as Dictionary).get("continental", {})
		if continental.is_empty():
			continue
		var live := _region_live(floors, region_id)
		if ctx.has("toggles"):
			var toggles: Dictionary = ctx.get("toggles", {})
			if bool(toggles.get(region_id, false)) and not live:
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CONTINENTAL,
					"%s's continental toggle is live with no floor set" % region_id))
	return found


static func _region_live(floors: Dictionary, region_id: String) -> bool:
	for country in LeagueRegions.countries_in(region_id):
		if str(floors.get(str(country), LeagueFloors.OFF)) != LeagueFloors.OFF:
			return true
	return false
