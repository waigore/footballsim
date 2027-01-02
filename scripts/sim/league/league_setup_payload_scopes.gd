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


static func payload(ctx: Dictionary) -> Array:
	var found: Array = []
	if bool(ctx.get("legacy", false)):
		return LeagueSetupDetailScopes.legacy_cups(ctx)
	if bool(ctx.get("world", false)):
		return _world_payload(ctx)
	var floors: Dictionary = ctx.get("floors", {})
	var competitions: Array = ctx.get("competitions", [])
	var cups: Array = ctx.get("cups", [])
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


static func _world_payload(ctx: Dictionary) -> Array:
	var found: Array = []
	var floors: Dictionary = ctx.get("floors", {})
	var competitions: Array = ctx.get("competitions", [])
	var full: Array = ctx.get("full", [])
	var replaced := _as_ids(ctx.get("replaced", []))
	var customs := _as_ids(ctx.get("custom_leagues", []))
	var shipped := LeagueWorld.shipped_leagues()
	var duplicated := _duplicates(competitions)
	for cid in duplicated:
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s appears twice in a world payload" % str(cid)))
	var expected_full: Array = []
	for raw in LeagueFloors.floor_set(floors):
		var cid := str(raw)
		if replaced.has(cid):
			continue
		if shipped.has(cid) or customs.has(cid):
			if not expected_full.has(cid):
				expected_full.append(cid)
	for cid in customs:
		if not expected_full.has(cid):
			expected_full.append(cid)
	if expected_full.is_empty():
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "a world payload needs at least one Full league"))
	if _as_ids(full) != expected_full:
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "the Full leagues %s do not equal the floor close-up %s" % [_as_ids(full), expected_full]))
	for cid in full:
		if not competitions.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "Full league %s is missing from the world payload" % str(cid)))
	var expected_world := _world_ids(shipped, replaced, customs)
	for cid in expected_world:
		if not competitions.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s is an active shipped league but is missing from the world payload" % str(cid)))
	for cid in competitions:
		if not expected_world.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s is in the world payload but is not an active league" % str(cid)))
	if competitions.size() >= full.size() and full.size() > 0 \
			and _as_ids(competitions.slice(0, full.size())) != _as_ids(full):
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "Full leagues do not come first in the world payload order"))
	var raw_details: Variant = ctx.get("details", null)
	if raw_details is Dictionary:
		var details: Dictionary = raw_details
		for cid in competitions:
			var key := str(cid)
			if not details.has(key):
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s has no detail in the world payload" % key))
				continue
			var detail := str(details[key])
			if detail != "full" and detail != "fast":
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s has invalid detail %s" % [key, detail]))
				continue
			var wanted := "full" if full.has(cid) else "fast"
			if detail != wanted:
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s carries detail %s but belongs in %s" % [key, detail, wanted]))
	for country in ctx.get("cups", []):
		if str(floors.get(str(country), LeagueFloors.OFF)) == LeagueFloors.OFF:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS, "%s runs cups with no floor" % str(country)))
	if competitions.is_empty():
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS, "the payload carries no competition"))
	found.append_array(LeagueSetupDetailScopes.world_cups(ctx))
	return found


static func _world_ids(shipped: Array, replaced: Array, customs: Array) -> Array:
	var out: Array = []
	for cid in shipped:
		if not replaced.has(cid):
			out.append(cid)
	for cid in customs:
		if not out.has(cid):
			out.append(cid)
	return out


static func _as_ids(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item in raw:
			out.append(str(item))
	return out


static func _duplicates(raw: Array) -> Array:
	var out: Array = []
	var seen := {}
	for item in raw:
		var key := str(item)
		if seen.has(key):
			if not out.has(key):
				out.append(key)
		seen[key] = true
	return out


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


static func catchup(ctx: Dictionary) -> Array:
	var found: Array = []
	for raw in ctx.get("catchup_cases", []):
		if not (raw is Dictionary):
			continue
		var held: Dictionary = raw
		var opening := str(held.get("opening_date", ""))
		found.append_array(_catchup_fixtures(held, opening))
		found.append_array(_catchup_results(held, opening))
	return found


static func _catchup_fixtures(held: Dictionary, opening: String) -> Array:
	var found: Array = []
	for raw_fx in held.get("fixtures", []):
		if not (raw_fx is Dictionary):
			continue
		var fx: Dictionary = raw_fx
		var kickoff := str(fx.get("kickoff", ""))
		var played := str(fx.get("status", "")) == "played"
		var summary := bool(fx.get("summary_only", false))
		var id := str(fx.get("id", ""))
		if not played and opening != "" and kickoff != "" and kickoff < opening:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
				"an unplayed fixture %s starts on %s before opening date %s" % [
					id, kickoff, opening]))
		if bool(fx.get("midseason", false)) and opening != "" and kickoff < opening \
				and not (played and summary):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
				"a mid-season fixture %s before opening date is not played summary-only" % id))
		if played and summary:
			if opening == "" or kickoff >= opening:
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
					"a summary-only fixture %s is not before opening date" % id))
			if int(fx.get("events", 0)) > 0:
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
					"a summary-only fixture %s carries match events" % id))
			if int(fx.get("clips", 0)) > 0:
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
					"a summary-only fixture %s carries goal highlights" % id))
	return found


static func _catchup_results(held: Dictionary, opening: String) -> Array:
	var found: Array = []
	for raw_table in held.get("tables", []):
		if not (raw_table is Dictionary):
			continue
		var table: Dictionary = raw_table
		for key in ["played", "won", "drawn", "lost", "gf", "ga", "points"]:
			if not table.has("expected_" + key):
				continue
			if int(table.get(key, 0)) != int(table.get("expected_" + key, 0)):
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
					"league table row %s/%s has %s %d not %d" % [
						str(table.get("club_id", "")), str(table.get("competition_id", "")),
						key, int(table.get(key, 0)), int(table.get("expected_" + key, 0))]))
	for raw_tie in held.get("ties", []):
		if not (raw_tie is Dictionary):
			continue
		var tie: Dictionary = raw_tie
		var round_date := str(tie.get("round_date", ""))
		if opening == "" or round_date == "" or round_date >= opening:
			continue
		var comp := str(tie.get("competition_id", ""))
		var rid := str(tie.get("round_id", ""))
		if str(tie.get("winner_club_id", "")) == "":
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
				"cup tie %s %s is unsettled before opening date" % [comp, rid]))
		if bool(tie.get("drawn", true)) and int(tie.get("ties", 1)) <= 0:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
				"drawn round %s %s before opening date has no ties" % [comp, rid]))
	for raw_stat in held.get("stats", []):
		if not (raw_stat is Dictionary):
			continue
		var stat: Dictionary = raw_stat
		var goals := int(stat.get("goals", 0))
		var summary_goals := int(stat.get("summary_goals", 0))
		var pid := str(stat.get("player_id", ""))
		if stat.has("expected_goals") and goals != int(stat.get("expected_goals", 0)):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
				"player stat %s goals %d not %d" % [pid, goals,
					int(stat.get("expected_goals", 0))]))
		if stat.has("expected_summary") and summary_goals != int(stat.get("expected_summary", 0)):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
				"player stat %s summary goals %d not %d" % [pid, summary_goals,
					int(stat.get("expected_summary", 0))]))
		if summary_goals > goals:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
				"player stat %s summary goals exceed goals" % pid))
	if held.has("forms_max") and int(held["forms_max"]) > PlayerForm.LIMIT:
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
			"a player holds %d form rows over the %d limit" % [
				int(held["forms_max"]), PlayerForm.LIMIT]))
	if held.has("deterministic") and not bool(held["deterministic"]):
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CATCHUP,
			"catch-up results changed under another frame slice budget"))
	return found


static func continental(ctx: Dictionary) -> Array:
	if bool(ctx.get("legacy", false)):
		return LeagueSetupDetailScopes.legacy_continental(ctx)
	var found: Array = []
	if bool(ctx.get("world", false)):
		found.append_array(LeagueSetupDetailScopes.world_continental(ctx))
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
