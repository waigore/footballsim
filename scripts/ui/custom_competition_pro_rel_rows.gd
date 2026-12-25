class_name CustomCompetitionProRelRows
extends RefCounted

const FORMAT_NAMES := {"": "None (direct places only)"}


static func rows(draft: CustomCompetitionDraft) -> Array:
	var rules := draft.rules()
	var clubs := int(rules.get("clubs", 2))
	var ctx := draft.ctx
	var out: Array = [CustomWizardRows.head("ABOVE THIS LEAGUE")]
	if CustomCompetitionLinks.has_parent(draft.club, ctx):
		var down := int(CustomCompetitionLinks.parent_rules(draft.club, ctx).get("relegation_places", 0))
		out.append(_couple("%s sends %d down" % [_above(draft), down], "%d go up" % int(rules.get(
			"promotion_places", 0)), int(rules.get("promotion_places", 0)), down))
	else:
		out.append(CustomWizardRows.note("Nothing sits above, so promotion places must stay 0."))
	out.append(CustomWizardRows.stepper(draft, "rules/promotion_places", "Promoted", 0, clubs))
	out.append(CustomWizardRows.stepper(draft, "rules/promotion_playoff_places", "Promotion play-off", 0,
		clubs))
	out.append(CustomWizardRows.head("BELOW THIS LEAGUE"))
	var below := _below(draft)
	if below.is_empty():
		out.append(CustomWizardRows.note("Nothing sits below, so relegation places must stay 0."))
	for pair in below:
		out.append(_couple("%s sends %d up" % [str(pair[0]), int(pair[1])], "%d go down"
			% int(rules.get("relegation_places", 0)), int(rules.get("relegation_places", 0)),
			int(pair[1])))
	out.append(CustomWizardRows.stepper(draft, "rules/relegation_places", "Relegated", 0, clubs))
	out.append(CustomWizardRows.stepper(draft, "rules/relegation_playoff_places", "Relegation play-off /"
		+ " barrage", 0, clubs))
	out.append(CustomWizardRows.stepper(draft, "rules/playout_places", "Play-out", 0, clubs))
	out.append(CustomWizardRows.stepper(draft, "rules/permanence_places", "Permanence play-off", 0, clubs))
	out.append(CustomWizardRows.head("PLAY-OFFS"))
	var formats := CustomCompetitionCatalogue.values_of(ctx["catalogue"], "playoff_format")
	var now := draft.text_of("rules/playoff_format")
	out.append(CustomWizardRows.cycle(draft, "rules/playoff_format", "Play-off format", formats,
		str(FORMAT_NAMES.get(now, now.capitalize()))))
	if int(rules.get("promotion_playoff_places", 0)) > 0:
		out.append(CustomWizardRows.stepper(draft, "rules/promotion_skip_gap",
			"Skip gap (points)", 0, 30))
	for row in out:
		if str(row["kind"]) == "stepper" and str(row["value"]).is_empty():
			row["value"] = "0"
	return out


static func _couple(theirs: String, ours: String, own: int, other: int) -> Dictionary:
	if own == other:
		return CustomWizardRows.note("Linked: %s · this league: %s ✓" % [theirs, ours], &"ok")
	return CustomWizardRows.note("Mismatch: %s, this league: %s. Each season swaps the smaller count (%d)."
		% [theirs, ours, mini(own, other)], &"danger")


static func _above(draft: CustomCompetitionDraft) -> String:
	var link: Dictionary = draft.club.get("link", {})
	if str(link.get("mode", "")) == "attach_below":
		return CustomCompetitionEdits.label_of(draft, str(link.get("parent", "")))
	var cat: Dictionary = draft.ctx["catalogue"]
	var replaces := str(link.get("replaces", ""))
	var chain: Array = (cat["chains"] as Dictionary).get(
		CustomCompetitionCatalogue.country_of_tier(cat, replaces), [])
	var index := chain.find(replaces)
	return CustomCompetitionEdits.label_of(draft, str(chain[index - 1])) if index > 0 else ""


static func _below(draft: CustomCompetitionDraft) -> Array:
	var out: Array = []
	for doc in CustomCompetitionLinks.children(draft.club, draft.ctx):
		out.append(["%s (custom)" % str(((doc as Dictionary).get("identity", {}) as Dictionary)
			.get("name", "")), int(((doc as Dictionary).get("rules", {}) as Dictionary).get(
			"promotion_places", 0))])
	var link: Dictionary = draft.club.get("link", {})
	if str(link.get("mode", "")) != "replace_tier":
		return out
	var cat: Dictionary = draft.ctx["catalogue"]
	var replaces := str(link.get("replaces", ""))
	var chain: Array = (cat["chains"] as Dictionary).get(
		CustomCompetitionCatalogue.country_of_tier(cat, replaces), [])
	var index := chain.find(replaces)
	if index >= 0 and index < chain.size() - 1:
		var ref := str(chain[index + 1])
		out.append([CustomCompetitionEdits.label_of(draft, ref), int(CustomCompetitionSchema
			.rules_of(ref, draft.ctx).get("promotion_places", 0))])
	return out
