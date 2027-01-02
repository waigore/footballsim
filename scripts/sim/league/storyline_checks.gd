class_name StorylineChecks
extends RefCounted




static func collect(scope: String, ctx: Dictionary) -> Array:
	var date := str(ctx.get("date", ""))
	if date == "":
		return []
	var fixtures := _fixtures(date)
	if fixtures.is_empty():
		return []
	if MatchStorylines.pre_season(date):
		var window: Array = []
		var quiet_day := MatchStorylines.day(date)
		if not (quiet_day.get("entries", {}) as Dictionary).is_empty() \
				or not (quiet_day.get("headlines", []) as Array).is_empty() \
				or bool(quiet_day.get("has_suggestions", false)):
			window.append(_b(StorylineConstraints.ID_FRIENDLY,
				"pre-season window %s emitted a storyline" % date))
		for raw in fixtures:
			var fx: Dictionary = raw
			var story := MatchStorylines.story(fx, [])
			if str(story.get("text", "")) != "" or str(story.get("tag", "")) != "":
				window.append(_b(StorylineConstraints.ID_FRIENDLY,
					"pre-season fixture %s emitted a story" % str(fx.get("id", ""))))
		return window
	var state := _state(date, fixtures)
	var played_ids: Array = []
	for fx in fixtures:
		if str((fx as Dictionary).get("status", "")) == "played":
			played_ids.append(str((fx as Dictionary).get("id", "")))
	state["events"] = _events(played_ids)
	match scope:
		"pre":
			return _pre(date, fixtures, state)
		"post":
			return _post(date, fixtures, state)
		"headline":
			return _headline(date, ctx, fixtures, state)
		"story":
			return _story(date, fixtures, state)
	return []


static func _fixtures(date: String) -> Array:
	return PLDatabase.rows(
		"SELECT f.*, h.name AS home_name, a.name AS away_name FROM league_fixture f "
		+ "JOIN club h ON h.id = f.home_club_id JOIN club a ON a.id = f.away_club_id "
		+ "WHERE f.kickoff = ? AND f.stage <> ? ORDER BY f.competition_id, f.id;",
		[date, CompetitionRules.TIE_STAGE])


static func _state(date: String, fixtures: Array) -> Dictionary:
	var ctx := MatchStorylinesContext.load_context(date, fixtures)
	var club_ids: Array = []
	for raw in fixtures:
		var fx: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			if club != "" and not club_ids.has(club):
				club_ids.append(club)
	ctx["pressure"] = JobExitLaw.pressures(club_ids)
	return {"ctx": ctx, "events": {}}


static func _events(fixture_ids: Array) -> Dictionary:
	var out := {}
	if fixture_ids.is_empty():
		return out
	var rows := PLDatabase.select_in(
		"SELECT e.*, p.name AS player_name FROM match_event e "
		+ "LEFT JOIN player p ON p.id = e.player_id WHERE", "e.fixture_id", fixture_ids,
		" ORDER BY e.fixture_id, e.minute, e.id;")
	for raw in rows:
		var row: Dictionary = raw
		var id := str(row.get("fixture_id", ""))
		if not out.has(id):
			out[id] = []
		(out[id] as Array).append(row)
	return out


static func _pre(date: String, fixtures: Array, state: Dictionary) -> Array:
	var found: Array = []
	var day := MatchStorylines.day(date)
	var entries: Dictionary = day.get("entries", {})
	var known := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		var id := str(fx.get("id", ""))
		known[id] = true
		var entry: Dictionary = entries.get(id, {})
		if not MatchStorylinesScore.competitive(fx):
			if not entry.is_empty():
				found.append(_b(StorylineConstraints.ID_FRIENDLY,
					"friendly fixture %s emitted a storyline" % id))
			continue
		if str(fx.get("status", "")) == "played":
			if not entry.is_empty() and str(entry.get("phase", "")) != "post":
				found.append(_b(StorylineConstraints.ID_PRE,
					"played fixture %s carried a pre-match tag" % id))
			continue
		var actual := str(entry.get("tag", "")) if str(entry.get("phase", "")) == "pre" else ""
		var expected := StorylinePredicates.raw_pre(fx, date, state.get("ctx", {}))
		if actual != expected:
			found.append(_b(StorylineConstraints.ID_PRE,
				"fixture %s tagged %s, expected %s" % [id, actual, expected]))
			found.append_array(_specific(actual, expected, fx, entries,
				entry.get("facts", {})))
		if actual == "FINAL" or actual == "SEMI-FINAL" or actual == "KNOCKOUT":
			found.append_array(_knockout_facts(id, actual, entry, state.get("ctx", {})))
		elif actual != "":
			found.append_array(_claim_breaches(actual, fx, entry.get("facts", {})))
		if actual != "" and not MatchStorylines.PRE_ORDER.has(actual):
			found.append(_b(StorylineConstraints.ID_PRE, "unknown pre tag %s" % actual))
	if entries.size() > known.size():
		found.append(_b(StorylineConstraints.ID_PRE, "entries outnumber the day's fixtures"))
	if bool(day.get("has_suggestions", false)):
		var any := false
		for raw in fixtures:
			var fx: Dictionary = raw
			if str(fx.get("status", "")) != "played" \
					and MatchStorylinesScore.competitive(fx) \
					and StorylinePredicates.raw_pre(fx, date, state.get("ctx", {})) != "":
				any = true
		if not any:
			found.append(_b(StorylineConstraints.ID_PRE,
				"has_suggestions without a qualifying pre-match storyline"))
	return found


static func _post(date: String, fixtures: Array, state: Dictionary) -> Array:
	var found: Array = []
	var day := MatchStorylines.day(date)
	var entries: Dictionary = day.get("entries", {})
	var events: Dictionary = state.get("events", {})
	for raw in fixtures:
		var fx: Dictionary = raw
		var id := str(fx.get("id", ""))
		var entry: Dictionary = entries.get(id, {})
		var competitive := MatchStorylinesScore.competitive(fx)
		var played := str(fx.get("status", "")) == "played"
		if not competitive or not played or str(fx.get("result_kind", "")) != "":
			if not entry.is_empty() and str(entry.get("phase", "")) == "post":
				found.append(_b(StorylineConstraints.ID_FRIENDLY if not competitive \
					else StorylineConstraints.ID_POST,
					"non-competitive or void fixture %s carried a post tag" % id))
			continue
		var actual := str(entry.get("tag", "")) if str(entry.get("phase", "")) == "post" else ""
		var expected := StorylinePredicates.raw_post(fx, events.get(id, []), state.get("ctx", {}))
		if actual != expected:
			found.append(_b(StorylineConstraints.ID_POST,
				"result %s tagged %s, expected %s" % [id, actual, expected]))
			found.append_array(_specific(actual, expected, fx, entries,
				entry.get("facts", {})))
		elif actual != "":
			found.append_array(_claim_breaches(actual, fx, entry.get("facts", {})))
		if actual != "" and not MatchStorylines.POST_ORDER.has(actual):
			found.append(_b(StorylineConstraints.ID_POST, "unknown post tag %s" % actual))
	return found


static func _headline(date: String, ctx: Dictionary, fixtures: Array, state: Dictionary) -> Array:
	var found: Array = []
	var day := MatchStorylines.day(date)
	var headlines: Array = day.get("headlines", [])
	var open := false
	for raw in fixtures:
		var fx: Dictionary = raw
		if str(fx.get("status", "")) != "played" and MatchStorylinesScore.competitive(fx):
			open = true
	var qualifying: Array = []
	var events: Dictionary = state.get("events", {})
	var context: Dictionary = state.get("ctx", {})
	for raw in fixtures:
		var fx: Dictionary = raw
		if not MatchStorylinesScore.competitive(fx):
			continue
		var id := str(fx.get("id", ""))
		if open and str(fx.get("status", "")) != "played":
			if StorylinePredicates.raw_pre(fx, date, context) != "":
				qualifying.append(id)
		elif not open and str(fx.get("status", "")) == "played" \
				and str(fx.get("result_kind", "")) == "":
			if StorylinePredicates.raw_post(fx, events.get(id, []), context) != "":
				qualifying.append(id)
	found.append_array(_bounds(headlines, qualifying, "day", day.get("entries", {})))
	if not (ctx.get("reports", []) as Array).is_empty():
		var reports: Array = ctx.get("reports", [])
		var story := MatchStorylines.roundup(reports)
		var round_h: Array = story.get("headlines", [])
		var round_fixtures: Array = []
		var round_events := {}
		for report in reports:
			var fx: Dictionary = (report as Dictionary).get("fixture", {})
			var ev: Array = (report as Dictionary).get("events", [])
			round_events[str(fx.get("id", ""))] = ev
			round_fixtures.append(fx)
		var latest := ""
		for fx in round_fixtures:
			var d := str(fx.get("kickoff", "")).substr(0, 10)
			if d > latest:
				latest = d
		var round_state: Dictionary = _state(latest, round_fixtures) if not round_fixtures.is_empty() else {}
		var round_ctx: Dictionary = round_state.get("ctx", {})
		var qualifying_r: Array = []
		for fx in round_fixtures:
			if str(fx.get("status", "")) != "played" \
					or not MatchStorylinesScore.competitive(fx) \
					or str(fx.get("result_kind", "")) != "":
				continue
			var rid := str(fx.get("id", ""))
			if StorylinePredicates.raw_post(fx, round_events.get(rid, []), round_ctx) != "":
				qualifying_r.append(str(fx.get("id", "")))
		found.append_array(_bounds(round_h, qualifying_r, "roundup", story.get("entries", {})))
	MatchStorylines.clear_cache()
	var first := JSON.stringify(MatchStorylines.day(date))
	MatchStorylines.clear_cache()
	var second := JSON.stringify(MatchStorylines.day(date))
	if first != second:
		found.append(_b(StorylineConstraints.ID_DETERMINISM,
			"repeated day reads differed"))
	return found


static func _story(date: String, fixtures: Array, state: Dictionary) -> Array:
	var found: Array = []
	var events: Dictionary = state.get("events", {})
	var context: Dictionary = state.get("ctx", {})
	for raw in fixtures:
		var fx: Dictionary = raw
		var id := str(fx.get("id", ""))
		var story := MatchStorylines.story(fx, events.get(id, []))
		var tag := str(story.get("tag", ""))
		var text := str(story.get("text", ""))
		var competitive := MatchStorylinesScore.competitive(fx)
		var played := str(fx.get("status", "")) == "played"
		if not competitive:
			if text != "" or tag != "":
				found.append(_b(StorylineConstraints.ID_FRIENDLY,
					"friendly fixture %s emitted a Match Story" % id))
			continue
		if not played or str(fx.get("result_kind", "")) != "":
			if text != "" or tag != "":
				found.append(_b(StorylineConstraints.ID_STORY,
					"non-played or void fixture %s emitted a Match Story" % id))
			continue
		if text == "":
			found.append(_b(StorylineConstraints.ID_STORY,
				"competitive result %s has no Match Story" % id))
		var expected := StorylinePredicates.raw_post(fx, events.get(id, []), context)
		if tag != expected:
			found.append(_b(StorylineConstraints.ID_STORY,
				"story %s tagged %s, expected %s" % [id, tag, expected]))
		found.append_array(_claim_breaches(tag, fx,
			(story.get("entry", {}) as Dictionary).get("facts", {})))
		if tag != "" and not MatchStorylines.POST_ORDER.has(tag):
			found.append(_b(StorylineConstraints.ID_STORY, "unknown story tag %s" % tag))
	return found


static func _bounds(headlines: Array, qualifying: Array, label: String,
		entries: Dictionary = {}) -> Array:
	var found: Array = []
	var seen := {}
	var previous: Dictionary = {}
	for raw in headlines:
		var entry: Dictionary = raw
		var fx: Dictionary = entry.get("fixture", {})
		var id := str(fx.get("id", ""))
		if not qualifying.has(id):
			found.append(_b(StorylineConstraints.ID_HEADLINE,
				"%s headline %s is not a qualifying fixture" % [label, id]))
		if seen.has(id):
			found.append(_b(StorylineConstraints.ID_HEADLINE,
				"%s headline %s repeats" % [label, id]))
		if not previous.is_empty() \
				and not MatchStorylines.compare_entries(previous, entry):
			found.append(_b(StorylineConstraints.ID_HEADLINE,
				"%s headline %s is out of headline_score order" % [label, id]))
		seen[id] = true
		previous = entry
	if qualifying.is_empty():
		if not headlines.is_empty():
			found.append(_b(StorylineConstraints.ID_HEADLINE,
				"%s returned headlines with no qualifying fixture" % label))
	elif headlines.is_empty() or headlines.size() > MatchStorylines.HEADLINE_CAP:
		found.append(_b(StorylineConstraints.ID_HEADLINE,
			"%s returned %d headlines for %d qualifying" % [
				label, headlines.size(), qualifying.size()]))
	if entries.is_empty():
		return found
	var pool: Array = []
	for raw_id in qualifying:
		var scored: Dictionary = entries.get(str(raw_id), {})
		if scored.is_empty():
			found.append(_b(StorylineConstraints.ID_HEADLINE,
				"%s qualifying fixture %s has no scored entry" % [label, str(raw_id)]))
			continue
		pool.append(scored)
	pool.sort_custom(MatchStorylines.compare_entries)
	var expected: Array = []
	for i in range(mini(MatchStorylines.HEADLINE_CAP, pool.size())):
		expected.append(str(((pool[i] as Dictionary).get("fixture", {}) as Dictionary)
			.get("id", "")))
	var picked: Array = []
	for raw in headlines:
		picked.append(str(((raw as Dictionary).get("fixture", {}) as Dictionary).get("id", "")))
	if picked != expected:
		found.append(_b(StorylineConstraints.ID_HEADLINE,
			"%s headlines are not the top-scoring qualifying fixtures" % label))
	return found


static func _specific(actual: String, expected: String, fx: Dictionary,
		entries: Dictionary, facts: Dictionary = {}) -> Array:
	var found: Array = []
	var tag := actual if actual != "" else expected
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	match tag:
		"DERBY":
			if not MatchStorylines.is_derby(home, away):
				found.append(_b(StorylineConstraints.ID_DERBY,
					"%s is not a derby pair" % str(fx.get("id", ""))))
		"LATE WINNER":
			found.append(_b(StorylineConstraints.ID_LATE,
				"late-winner claim disagrees with raw goal minutes"))
		"10-MAN WIN":
			found.append(_b(StorylineConstraints.ID_TEN_MAN,
				"ten-man claim disagrees with raw red cards"))
		"HAT-TRICK":
			found.append(_b(StorylineConstraints.ID_HAT_TRICK,
				"hat-trick claim disagrees with raw goal events"))
		"COMEBACK":
			found.append(_b(StorylineConstraints.ID_COMEBACK,
				"comeback claim disagrees with raw goal flow"))
		"UPSET", "GIANT-KILLING":
			found.append_array(_claim_breaches(tag, fx, facts))
	if tag == "DERBY" and not entries.is_empty():
		found.append(_b(StorylineConstraints.ID_DERBY, "derby headline outside the catalogue"))
	return found


static func _knockout_facts(id: String, tag: String, entry: Dictionary,
		ctx: Dictionary) -> Array:
	return StorylineKnockout.knockout_facts(id, tag, entry, ctx)


static func _claim_breaches(tag: String, fx: Dictionary, facts: Dictionary = {}) -> Array:
	return StorylineClaims.breaches(tag, fx, facts)


static func _real_gap(fx: Dictionary, tag: String) -> bool:
	return bool(StorylineClaims.claim(fx, tag).get("ok", false))


static func _b(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}
