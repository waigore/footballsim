class_name CustomCompetitionPreview
extends RefCounted

const MODE_NAMES := {"standalone": "Standalone", "attach_below": "Attach below",
	"replace_tier": "Replace tier"}


static func count(source: Dictionary, ctx: Dictionary) -> int:
	match str(source.get("kind", "")):
		"all_of_league":
			var total := 0
			for ref in source.get("competitions", []):
				total += CustomCompetitionSchema.club_count(str(ref), ctx)
			return total
		"top_n_of_league":
			return int(source.get("n", 0))
		"tier_range":
			var chain: Array = (ctx["catalogue"]["chains"] as Dictionary).get(
				str(source.get("country", "")), [])
			var total := 0
			for index in range(maxi(int(source.get("from", 1)) - 1, 0),
					mini(int(source.get("to", 0)), chain.size())):
				total += CustomCompetitionSchema.club_count(str(chain[index]), ctx)
			return total
		"explicit_clubs":
			return (source.get("clubs", []) as Array).size()
		"cup_winner":
			return 1
		"stub_pool":
			return int(source.get("count", 0))
	return 0


static func supply(draft: CustomCompetitionDraft) -> Dictionary:
	var out := {}
	for raw in draft.club.get("entrant_sources", []):
		var source: Dictionary = raw
		var round := str(source.get("round", ""))
		out[round] = int(out.get(round, 0)) + count(source, draft.ctx)
	return out


static func field(draft: CustomCompetitionDraft) -> int:
	var total := 0
	var rounds := supply(draft)
	for round in rounds:
		total += int(rounds[round])
	return total


static func bracket(rules: Dictionary) -> Array:
	var entrants: Dictionary = rules.get("entrants", {}) if rules.get("entrants") is Dictionary \
		else {}
	var out: Array = []
	var alive := 0
	for raw in rules.get("rounds", []):
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		var fresh := int(entrants.get(id, 0))
		var arrive := alive + fresh
		var joined: String = " (+%d enter)" % fresh if fresh > 0 and alive > 0 else ""
		if id == CustomCompetitionCupRules.GROUP_ROUND and rules.get("group_stage") is Dictionary:
			var block: Dictionary = rules["group_stage"]
			out.append("%s · %d clubs → %d groups of %d, top %d go through" % [id, arrive,
				int(block.get("groups", 0)), int(block.get("size", 0)),
				int(block.get("advance", 0))])
			alive = int(block.get("groups", 0)) * int(block.get("advance", 0))
			continue
		var ties := arrive / 2
		out.append("%s · %d clubs · %d %s%s" % [id, arrive, ties, "tie" if ties == 1 else "ties", joined])
		alive = arrive / 2
	return out


static func pyramid(draft: CustomCompetitionDraft) -> Array:
	if not draft.league():
		return ["Cups and supercups stand alone; entrants come from the leagues you name."]
	var link: Dictionary = draft.club.get("link", {})
	var mode := str(link.get("mode", "standalone"))
	if mode == "standalone":
		return ["Standalone · no promotion or relegation links"]
	var ctx := draft.ctx
	var anchor := CustomCompetitionLinks.anchor(draft.club, ctx)
	var country := CustomCompetitionCatalogue.country_of_tier(ctx["catalogue"], anchor)
	var chain: Array = (ctx["catalogue"]["chains"] as Dictionary).get(country, [])
	var own := _own(draft)
	var out: Array = []
	for i in range(chain.size()):
		var ref := str(chain[i])
		if mode == "replace_tier" and ref == str(link.get("replaces", "")):
			out.append("%d ◆ %s (replaces %s)" % [i + 1, own, ref])
		else:
			out.append("%d   %s" % [i + 1, CustomCompetitionEdits.label_of(draft, ref)])
	if mode == "attach_below":
		var above := _ancestors(draft, str(link.get("parent", "")))
		for name in above:
			out.append("%d   %s" % [out.size() + 1, name])
		out.append("%d ◆ %s" % [out.size() + 1, own])
	return out


static func _own(draft: CustomCompetitionDraft) -> String:
	var rules := draft.rules()
	return "%s  ↑%d ↓%d" % [draft.text_of("identity/name"), int(rules.get("promotion_places", 0)),
		int(rules.get("relegation_places", 0))]


static func _ancestors(draft: CustomCompetitionDraft, parent: String) -> Array:
	var out: Array = []
	var next := CustomCompetitionSchema.custom_id(parent)
	var library: Dictionary = draft.ctx["library"]
	while next != "" and library.get(next) is Dictionary and out.size() <= library.size():
		var doc: Dictionary = library[next]
		out.push_front("%s (custom)" % str((doc.get("identity", {}) as Dictionary).get("name", "")))
		var up: Variant = doc.get("link", {})
		next = CustomCompetitionSchema.custom_id(str((up as Dictionary).get("parent", ""))) \
			if up is Dictionary else ""
	return out


static func format_line(draft: CustomCompetitionDraft) -> String:
	var rules := draft.rules()
	if not draft.league():
		var rounds := (rules.get("rounds", []) as Array).size()
		return "%d-club field · %d round%s" % [field(draft), rounds, "" if rounds == 1 else "s"]
	var shape := str(CustomCompetitionFormats.SHAPE_NAMES[CustomCompetitionFormats.shape(rules)])
	var parts: Array = ["%d clubs" % CustomCompetitionLeagueRules.total(rules),
		"%d matchdays" % int(rules.get("matchdays", 0)), shape]
	if rules.has("split_after"):
		parts.append("split after %d" % int(rules["split_after"]))
	if rules.get("finals") is Dictionary:
		parts.append("top %d to finals" % int((rules["finals"] as Dictionary).get("qualifiers", 0)))
	return " · ".join(parts)


static func clubs_line(draft: CustomCompetitionDraft) -> String:
	var have := (draft.club.get("participants", []) as Array).size()
	if draft.league():
		return "%d of %d slots filled" % [have, CustomCompetitionLeagueRules.total(draft.rules())]
	return "%d named clubs · Season 1 field %d" % [have, field(draft)]


static func summary(draft: CustomCompetitionDraft) -> String:
	var link: Dictionary = draft.club.get("link", {})
	var mode := str(link.get("mode", "standalone"))
	var where := "stands alone"
	if mode == "attach_below":
		where = "sits below %s" % CustomCompetitionEdits.label_of(draft, str(link.get("parent", "")))
	elif mode == "replace_tier":
		where = "replaces %s" % CustomCompetitionEdits.label_of(draft, str(link.get("replaces", "")))
	return "%s is a %s in %s that %s: %s. %s." % [draft.text_of("identity/name"), draft.kind(),
		draft.text_of("identity/country"), where, format_line(draft), clubs_line(draft)]


static func pane(draft: CustomCompetitionDraft) -> String:
	var lines: Array = ["%s (%s) · %s" % [draft.text_of("identity/name"),
		draft.text_of("identity/code"), draft.kind().to_upper()],
		"%s · %s" % [draft.text_of("identity/country"), MODE_NAMES.get(str((draft.club.get(
			"link", {}) as Dictionary).get("mode", "")), "")], "", "STRUCTURE"]
	lines.append_array(pyramid(draft))
	lines.append_array(["", "FORMAT", format_line(draft)])
	if not draft.league():
		lines.append_array(bracket(draft.rules()))
	lines.append_array(["", "CLUBS", clubs_line(draft)])
	return "\n".join(lines)


static func strip(draft: CustomCompetitionDraft) -> String:
	return "%s · %s\n%s" % [draft.text_of("identity/code"), format_line(draft),
		clubs_line(draft)]
