class_name CustomCompetitionEntrants
extends RefCounted


const KINDS := ["all_of_league", "top_n_of_league", "tier_range", "explicit_clubs",
	"cup_winner", "stub_pool"]


static func validate(comp: Dictionary, ctx: Dictionary) -> Array:
	var raw: Variant = comp.get("entrant_sources")
	if not raw is Array:
		return ["entrant_sources: missing"]
	var rules: Dictionary = comp["rules"]
	var entrants: Dictionary = rules.get("entrants", {}) if rules.get("entrants") is Dictionary \
		else {}
	var state := {"covered": {}, "clubs": {}, "stubs": {}, "cups": {}, "totals": {}}
	var errors: Array = []
	for i in range((raw as Array).size()):
		var label := "entrant_sources[%d]" % i
		var source: Variant = raw[i]
		if not source is Dictionary:
			errors.append("%s: must be an object" % label)
			continue
		var round := str((source as Dictionary).get("round", ""))
		if not entrants.has(round):
			errors.append("%s.round: %s is not a round that takes entrants" % [label, round])
			continue
		var checked := _source(source, label, comp, ctx, state)
		errors.append_array(checked["errors"])
		state["totals"][round] = int(state["totals"].get(round, 0)) + int(checked["count"])
	if not errors.is_empty():
		return errors
	for round in entrants:
		var got := int(state["totals"].get(str(round), 0))
		if got != int(entrants[round]):
			errors.append("entrant_sources: round %s takes %d clubs but its sources supply %d"
				% [str(round), int(entrants[round]), got])
	return errors


static func _source(source: Dictionary, label: String, comp: Dictionary, ctx: Dictionary,
		state: Dictionary) -> Dictionary:
	match str(source.get("kind", "")):
		"all_of_league":
			return _leagues(source.get("competitions"), label, comp, ctx, state)
		"top_n_of_league":
			return _top(source, label, comp, ctx, state)
		"tier_range":
			return _tiers(source, label, ctx, state)
		"explicit_clubs":
			return _explicit(source.get("clubs"), label, comp, ctx, state)
		"cup_winner":
			return _cup(source, label, comp, ctx, state)
		"stub_pool":
			return _stubs(source, label, ctx, state)
	return _bad("%s.kind: must be one of %s" % [label, ", ".join(KINDS)])


static func _bad(error: String) -> Dictionary:
	return {"errors": [error], "count": 0}


static func _league_ref(ref: String, comp: Dictionary, ctx: Dictionary) -> bool:
	return ref != CustomCompetitionSchema.ref_for(str(comp.get("id", ""))) \
		and CustomCompetitionSchema.kind_of(ref, ctx) == "league"


static func _cover(ref: String, label: String, ctx: Dictionary, state: Dictionary) -> Array:
	if state["covered"].has(ref):
		return ["%s: %s is already entered by %s" % [label, ref, state["covered"][ref]]]
	state["covered"][ref] = label
	for club in _members(ref, ctx):
		if state["clubs"].has(club):
			return ["%s: %s is already entered by %s" % [label, club, state["clubs"][club]]]
		state["clubs"][club] = label
	return []


static func _members(ref: String, ctx: Dictionary) -> Array:
	var own := CustomCompetitionSchema.custom_id(ref)
	if own == "":
		var row: Variant = (ctx["catalogue"]["competitions"] as Dictionary).get(ref)
		return (row as Dictionary).get("clubs", []) if row is Dictionary else []
	var doc: Variant = (ctx["library"] as Dictionary).get(own)
	if not doc is Dictionary or not (doc as Dictionary).get("participants") is Array:
		return []
	return ((doc as Dictionary)["participants"] as Array).map(
		func(slot): return CustomCompetitionParticipants.ref_of(slot))


static func _leagues(raw: Variant, label: String, comp: Dictionary, ctx: Dictionary,
		state: Dictionary) -> Dictionary:
	if not raw is Array or (raw as Array).is_empty():
		return _bad("%s.competitions: list at least one league" % label)
	var count := 0
	for ref in raw:
		if not _league_ref(str(ref), comp, ctx):
			return _bad("%s.competitions: %s is not a league" % [label, str(ref)])
		var errors := _cover(str(ref), label, ctx, state)
		if not errors.is_empty():
			return {"errors": errors, "count": 0}
		count += CustomCompetitionSchema.club_count(str(ref), ctx)
	return {"errors": [], "count": count}


static func _top(source: Dictionary, label: String, comp: Dictionary, ctx: Dictionary,
		state: Dictionary) -> Dictionary:
	var ref := str(source.get("competition", ""))
	if not _league_ref(ref, comp, ctx):
		return _bad("%s.competition: %s is not a league" % [label, ref])
	var size := CustomCompetitionSchema.club_count(ref, ctx)
	if not CustomClubSchema.whole_in(source.get("n"), 1, size):
		return _bad("%s.n: must be 1 to %d" % [label, size])
	if state["covered"].has(ref):
		return _bad("%s: %s is already entered by %s" % [label, ref, state["covered"][ref]])
	state["covered"][ref] = label
	return {"errors": [], "count": int(source["n"])}


static func _tiers(source: Dictionary, label: String, ctx: Dictionary,
		state: Dictionary) -> Dictionary:
	var chain: Array = (ctx["catalogue"]["chains"] as Dictionary).get(
		str(source.get("country", "")), [])
	if chain.is_empty():
		return _bad("%s.country: %s has no shipped pyramid" % [label, str(source.get("country"))])
	if not CustomClubSchema.whole_in(source.get("from"), 1, chain.size()) \
			or not CustomClubSchema.whole_in(source.get("to"), int(source["from"]), chain.size()):
		return _bad("%s.from: tiers must run from 1 to %d, top first" % [label, chain.size()])
	var count := 0
	for index in range(int(source["from"]) - 1, int(source["to"])):
		var errors := _cover(str(chain[index]), label, ctx, state)
		if not errors.is_empty():
			return {"errors": errors, "count": 0}
		count += CustomCompetitionSchema.club_count(str(chain[index]), ctx)
	return {"errors": [], "count": count}


static func _explicit(raw: Variant, label: String, comp: Dictionary, ctx: Dictionary,
		state: Dictionary) -> Dictionary:
	if not raw is Array or (raw as Array).is_empty():
		return _bad("%s.clubs: list at least one club" % label)
	var own: Array = (comp.get("participants", []) as Array).map(
		func(slot): return CustomCompetitionParticipants.ref_of(slot)) \
		if comp.get("participants") is Array else []
	for ref in raw:
		var club := str(ref)
		if not own.has(club) and not (ctx["catalogue"]["clubs"] as Dictionary).has(club):
			return _bad("%s.clubs: %s is neither a shipped club nor a participant" % [label, club])
		if state["clubs"].has(club):
			return _bad("%s.clubs: %s is already entered by %s" % [label, club, state["clubs"][club]])
		state["clubs"][club] = label
	return {"errors": [], "count": (raw as Array).size()}


static func _cup(source: Dictionary, label: String, comp: Dictionary, ctx: Dictionary,
		state: Dictionary) -> Dictionary:
	var ref := str(source.get("competition", ""))
	if ref == CustomCompetitionSchema.ref_for(str(comp.get("id", ""))) \
			or CustomCompetitionSchema.kind_of(ref, ctx) != "cup":
		return _bad("%s.competition: %s is not another cup" % [label, ref])
	if state["cups"].has(ref):
		return _bad("%s: the %s winner is already entered" % [label, ref])
	state["cups"][ref] = true
	var fallback: Variant = source.get("fallback")
	if not fallback is Dictionary:
		return _bad("%s.fallback: name the Season 1 league and finishing place" % label)
	var league := str((fallback as Dictionary).get("competition", ""))
	if not _league_ref(league, comp, ctx):
		return _bad("%s.fallback.competition: %s is not a league" % [label, league])
	var size := CustomCompetitionSchema.club_count(league, ctx)
	if not CustomClubSchema.whole_in((fallback as Dictionary).get("rank"), 1, size):
		return _bad("%s.fallback.rank: must be 1 to %d" % [label, size])
	return {"errors": [], "count": 1}


static func _stubs(source: Dictionary, label: String, ctx: Dictionary,
		state: Dictionary) -> Dictionary:
	var tag := str(source.get("nation", ""))
	var have := int((ctx["catalogue"]["stubs"] as Dictionary).get(tag, 0))
	if have == 0:
		return _bad("%s.nation: %s has no stub clubs" % [label, tag])
	if state["stubs"].has(tag):
		return _bad("%s.nation: %s stubs are already entered" % [label, tag])
	state["stubs"][tag] = true
	if not CustomClubSchema.whole_in(source.get("count"), 1, have):
		return _bad("%s.count: must be 1 to %d" % [label, have])
	return {"errors": [], "count": int(source["count"])}
