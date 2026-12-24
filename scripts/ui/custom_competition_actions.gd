class_name CustomCompetitionActions
extends RefCounted



static func apply(draft: CustomCompetitionDraft, rows: Array, id: String) -> bool:
	if not id.begins_with("act:"):
		return CustomClubActions.apply(draft, rows, id)
	draft.focus = ""
	var arg := id.substr(4)
	var verb := arg.get_slice("=", 0)
	var value := arg.substr(verb.length() + 1)
	var done := _format(draft, verb, value) or _cup(draft, verb, value) \
		or CustomCompetitionSlots.act(draft, verb, value)
	draft.step = clampi(draft.step, 0, draft.steps().size() - 1)
	return done


static func _format(draft: CustomCompetitionDraft, verb: String, value: String) -> bool:
	var rules := draft.rules()
	var meets := int(draft.ui["meetings"])
	match verb:
		"kind":
			CustomCompetitionEdits.set_kind(draft, value)
		"template":
			return CustomCompetitionEdits.apply_template(draft)
		"link":
			CustomCompetitionEdits.set_link(draft, value)
		"shape":
			CustomCompetitionFormats.set_shape(rules, value, meets)
		"split":
			CustomCompetitionFormats.set_split(rules, int(value), meets)
		"finals":
			CustomCompetitionFormats.set_finals(rules, not rules.get("finals") is Dictionary)
		"winter":
			CustomCompetitionFormats.set_winter(rules, not rules.get("winter_break") is Dictionary)
		"tiebreak":
			rules["tiebreak_order"] = (CustomCompetitionFormats.TIEBREAKS.get(value, ["points"]) as Array).duplicate()
		"more":
			draft.ui["more"] = not bool(draft.ui["more"])
		_:
			return false
	return true


static func _cup(draft: CustomCompetitionDraft, verb: String, value: String) -> bool:
	var rules := draft.rules()
	var sources: Array = draft.club.get("entrant_sources", [])
	match verb:
		"flag":
			CustomCompetitionCupEdits.set_flag(rules, int(value.get_slice("/", 0)), value.get_slice("/", 1))
		"add_round":
			CustomCompetitionCupEdits.add_round(rules, sources)
		"drop_round":
			CustomCompetitionCupEdits.drop_round(rules, sources)
		"groups":
			CustomCompetitionCupEdits.set_groups(rules, sources, CustomCompetitionCupEdits.first_knockout(rules) == 0)
		"super":
			CustomCompetitionCupEdits.set_supercup(rules, sources, int(value))
		"source":
			CustomCompetitionCupEdits.add_source(draft, value.get_slice("/", 0), value.get_slice("/", 1))
		"unsource":
			CustomCompetitionCupEdits.drop_source(draft, int(value))
		"autofill":
			CustomCompetitionCupEdits.auto_fill(draft)
		_:
			return false
	return true
