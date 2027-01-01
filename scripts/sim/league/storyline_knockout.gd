class_name StorylineKnockout
extends RefCounted


static func knockout_facts(id: String, tag: String, entry: Dictionary,
		ctx: Dictionary) -> Array:
	var found: Array = []
	var fx: Dictionary = entry.get("fixture", {})
	var expected := _raw_tie(fx, ctx)
	var leg := int(expected.get("leg", 0))
	var legs := int(expected.get("legs", 1))
	var facts: Dictionary = entry.get("facts", {})
	if not facts.has("leg") or not facts.has("legs") \
			or int(facts.get("leg", -1)) != leg \
			or int(facts.get("legs", -1)) != legs:
		found.append(_b(StorylineConstraints.ID_PRE,
			"knockout fixture %s facts leg/legs disagree with the round rule" % id))
	var hook := str(entry.get("hook", ""))
	if hook != _raw_tie_hook(tag, leg, legs):
		found.append(_b(StorylineConstraints.ID_PRE,
			"knockout fixture %s hook %s is not leg-aware" % [id, hook]))
	var lower := hook.to_lower()
	if legs >= 2 and leg <= 1:
		if lower.contains("no second chances") \
				or lower.contains("one match decides the trophy"):
			found.append(_b(StorylineConstraints.ID_PRE,
				"two-legged first leg %s claims single-match finality" % id))
		if not lower.contains("first leg"):
			found.append(_b(StorylineConstraints.ID_PRE,
				"two-legged first leg %s does not name the first leg" % id))
	elif legs >= 2:
		if not lower.contains("second leg"):
			found.append(_b(StorylineConstraints.ID_PRE,
				"two-legged second leg %s does not name the deciding leg" % id))
	elif lower.contains("first leg") or lower.contains("second leg"):
		found.append(_b(StorylineConstraints.ID_PRE,
			"single-leg tie %s claims a multi-leg round" % id))
	return found


static func _raw_tie(fx: Dictionary, ctx: Dictionary) -> Dictionary:
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var raw_leg := int(fx.get("leg", 0))
	var rules_by: Variant = ctx.get("rules_by", {})
	var rule: Dictionary = {}
	if rules_by is Dictionary and (rules_by as Dictionary).has(cid):
		var rules: Variant = (rules_by as Dictionary).get(cid, {})
		if rules is Dictionary and (rules as Dictionary).has("rounds"):
			for raw in (rules as Dictionary).get("rounds", []):
				if raw is Dictionary \
						and str((raw as Dictionary).get("id", "")) == stage:
					rule = raw as Dictionary
					break
		else:
			rule = CompetitionRules.round_rule(cid, stage)
	else:
		rule = CompetitionRules.round_rule(cid, stage)
	var rule_legs := int(rule.get("legs", 1))
	if rule_legs <= 0:
		rule_legs = 1
	return {"leg": raw_leg, "legs": maxi(rule_legs, maxi(raw_leg, 1))}


static func _raw_tie_hook(tag: String, leg: int, legs: int) -> String:
	if legs >= 2 and leg >= 2:
		match tag:
			"FINAL":
				return "Cup final second leg · decides the trophy"
			"SEMI-FINAL":
				return "Semi-final second leg · decides the finalist"
			"KNOCKOUT":
				return "Second leg · deciding leg of the tie"
	if legs >= 2:
		match tag:
			"FINAL":
				return "Cup final first leg · return leg to come"
			"SEMI-FINAL":
				return "Semi-final first leg · return leg to come"
			"KNOCKOUT":
				return "First leg · return leg still to come"
	match tag:
		"FINAL":
			return "Cup final · one match decides the trophy"
		"SEMI-FINAL":
			return "Semi-final · a place in the final is at stake"
		"KNOCKOUT":
			return "Knockout tie · no second chances"
	return ""


static func _b(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}
