class_name StyleProfileCopy
extends RefCounted

const TOLERANCE := 0.005
const TEXT_TONE := &"text"
const DIM_TONE := &"dim"
const MIX_NOTE := "Custom mix — edited from presets."
const TAGS := {
	"possession": ["Very Low", "Low", "Balanced", "High", "Dominant"],
	"tempo": ["Very Slow", "Measured", "Balanced", "Fast", "Relentless"],
	"press": ["Stand Off", "Low", "Balanced", "High", "Full Press"],
	"line": ["Very Deep", "Deep", "Mid Block", "High", "Very High"],
	"width": ["Very Narrow", "Narrow", "Balanced", "Wide", "Very Wide"],
	"directness": ["Very Short", "Short", "Balanced", "Direct", "Long Ball"],
	"crossing": ["Rare", "Low", "Balanced", "Frequent", "Heavy"],
	"aggression": ["Cautious", "Controlled", "Balanced", "Hard", "Fierce"],
}
const ENDS := {
	"possession": ["Counter", "Possession"],
	"tempo": ["Slow", "Fast"],
	"press": ["Stand off", "High press"],
	"line": ["Deep", "High"],
	"width": ["Narrow", "Wide"],
	"directness": ["Short", "Direct"],
	"crossing": ["Rare", "Frequent"],
	"aggression": ["Cautious", "Fierce"],
}
const EXPLAIN := {
	"formation": "The shape your team starts in. Use ‹ and › to change it.",
	"second_formation": "Optional backup shape. Before each match the manager uses it only when your available eleven rates enough higher in it to beat his Stubbornness. Left on None, your team always starts in the first formation.",
	"preset": "Picking a preset fills Formation and all eight style sliders. It never changes Step 7 (Manager), and you can still edit any value afterwards.",
	"possession": "How much your side tries to keep the ball. Low looks to hit on the counter; high holds possession.",
	"tempo": "How fast your side moves the ball. Low slows the game down; high speeds it up.",
	"press": "How far up the pitch your side presses. Low stands off; high presses high up the field.",
	"line": "How high your defensive line holds. Low sits deep; high pushes the line up.",
	"width": "How wide your side spreads in attack. Narrow keeps play central; wide stretches the pitch.",
	"directness": "How straight your passing is. Low plays short passes; high goes long and direct.",
	"crossing": "How often your side crosses. Low keeps the ball on the ground; high puts in more crosses.",
	"aggression": "How hard your players commit to tackles and duels. Low is cautious; high is fierce.",
}
const SUMMARY := {
	"steady_hand": "balanced style on a 4-2-3-1",
	"high_press": "high press, high line and quick tempo",
	"possession_control": "patient possession and short passing",
	"low_block": "deep block, slow tempo and direct balls",
	"wing_overloads": "wide play and heavy crossing",
	"set_piece_specialist": "balanced shape with set-piece focus",
}
const LINE_NOTE := "Held line height: now %d m (%d m at 0.00, %d m at 1.00)."
const PRESS_NOTE := "Press reach: now %d m (%d m at 0.00, %d m at 1.00; +%d m when the high press trigger is active). Pressers: 1 below %.2f; 1–%d from %.2f to %.2f (%d when a press trigger fires); %d outside your own third above %.2f."
const PRESS_THRESHOLD := "At %.2f or above, matches start on the high press trigger (adds %d m to press reach) unless the Manager step sets one."
const PRESS_MANAGER := "The Manager step sets the kick-off press trigger: %s."
const AVERAGE_NOTE := "The league average is %.3f, the neutral point for tackle wins and foul risk."
const MARKING_THRESHOLD := "At %.2f or above, matches start on man marking unless the Manager step sets one."
const MARKING_MANAGER := "The Manager step sets the kick-off marking: %s."


static func band(value: float) -> int:
	if value < 0.20:
		return 1
	if value < 0.40:
		return 2
	if value < 0.60:
		return 3
	if value < 0.80:
		return 4
	return 5


static func tag(key: String, value: float) -> String:
	var table: Array = TAGS.get(str(key).trim_prefix("style_"), [])
	if table.is_empty():
		return ""
	return str(table[band(value) - 1])


static func explain(key: String) -> String:
	return str(EXPLAIN.get(str(key).trim_prefix("style_"), ""))


static func slider_ends(key: String) -> Array:
	return (ENDS.get(str(key).trim_prefix("style_"), []) as Array).duplicate()


static func slider_note(key: String, draft: CustomClubDraft) -> String:
	var short := str(key).trim_prefix("style_")
	var base := explain(short)
	if short == "line":
		return "%s %s" % [base, LINE_NOTE % [_line_height(draft),
			roundi(MatchMovementParams.LINE_BASE),
			roundi(MatchMovementParams.LINE_BASE + MatchMovementParams.LINE_PER)]]
	if short == "press":
		return "%s %s" % [base, _press_note(draft)]
	if short == "aggression":
		return "%s %s" % [base, _aggression_note(draft)]
	return base


static func preset_match(draft: CustomClubDraft) -> String:
	if draft == null:
		return ""
	var formation := str(draft.read("tactics/formation"))
	for raw_id in CustomClubPresets.ORDER:
		var id := str(raw_id)
		var spec := CustomClubPresets.preset(id)
		if formation != str(spec.get("formation", Formations.DEFAULT_FORMATION)):
			continue
		if _style_matches(draft, CustomClubPresets.style(id)):
			return id
	return ""


static func preset_status(draft: CustomClubDraft) -> Dictionary:
	var id := preset_match(draft)
	if id == "":
		return {"text": MIX_NOTE, "tone": DIM_TONE, "id": ""}
	return {"text": "Active preset: %s — %s." % [CustomClubPresets.label(id),
		str(SUMMARY.get(id, ""))], "tone": TEXT_TONE, "id": id}


static func _style_matches(draft: CustomClubDraft, style: Dictionary) -> bool:
	for raw_key in CustomClubSchema.STYLE_KEYS:
		var key := str(raw_key)
		var raw: Variant = draft.read("tactics/" + key)
		if not (raw is float or raw is int):
			return false
		var want := float(style.get(key, 0.5))
		if absf(float(raw) - want) > TOLERANCE + 0.000001:
			return false
	return true


static func _style_value(draft: CustomClubDraft, key: String) -> float:
	if draft == null:
		return 0.5
	var raw: Variant = draft.read("tactics/style_" + key)
	if raw is float or raw is int:
		return float(raw)
	return 0.5


static func _manager(draft: CustomClubDraft) -> Dictionary:
	if draft == null:
		return {}
	var raw: Variant = draft.club.get("manager")
	return raw if raw is Dictionary else {}


static func _line_height(draft: CustomClubDraft) -> int:
	return roundi(MatchMovementParams.LINE_BASE
		+ MatchMovementParams.LINE_PER * _style_value(draft, "line"))


static func _kickoff_press(draft: CustomClubDraft) -> String:
	var manager := _manager(draft)
	if manager.has("press_trigger"):
		return Tactics.normalize_press_trigger(manager.get("press_trigger"))
	return "high" if _style_value(draft, "press") >= Tactics.HIGH_PRESS_FLOOR else "standard"


static func _kickoff_marking(draft: CustomClubDraft) -> String:
	var manager := _manager(draft)
	if manager.has("marking"):
		return Tactics.normalize_marking(manager.get("marking"))
	return "man" if _style_value(draft, "aggression") >= Tactics.TIGHT_MARK_FLOOR else "zonal"


static func _press_note(draft: CustomClubDraft) -> String:
	var value := _style_value(draft, "press")
	var trigger := _kickoff_press(draft)
	var bonus := roundi(MatchMovementParams.PRESS_TRIGGER_BONUS)
	var reach := roundi(MatchMovementParams.PRESS_TRAVEL_BASE
		+ MatchMovementParams.PRESS_TRAVEL_PER * value
		+ (MatchMovementParams.PRESS_TRIGGER_BONUS if trigger == "high" else 0.0))
	var low := roundi(MatchMovementParams.PRESS_TRAVEL_BASE)
	var high := roundi(MatchMovementParams.PRESS_TRAVEL_BASE
		+ MatchMovementParams.PRESS_TRAVEL_PER)
	var out := PRESS_NOTE % [reach, low, high, bonus, MatchPressBudget.LOW_PRESS,
		MatchPressBudget.ANTI_SWARM, MatchPressBudget.LOW_PRESS, MatchPressBudget.HIGH_PRESS,
		MatchPressBudget.ANTI_SWARM, MatchPressBudget.ANTI_SWARM, MatchPressBudget.HIGH_PRESS]
	if _manager(draft).has("press_trigger"):
		return "%s %s" % [out, PRESS_MANAGER % Tactics.press_trigger_label(trigger)]
	if value >= Tactics.HIGH_PRESS_FLOOR:
		return "%s %s" % [out, PRESS_THRESHOLD % [Tactics.HIGH_PRESS_FLOOR, bonus]]
	return out


static func _aggression_note(draft: CustomClubDraft) -> String:
	var value := _style_value(draft, "aggression")
	var out := AVERAGE_NOTE % MatchContact.NEUTRAL
	if _manager(draft).has("marking"):
		return "%s %s" % [out, MARKING_MANAGER % Tactics.marking_label(_kickoff_marking(draft))]
	if value >= Tactics.TIGHT_MARK_FLOOR:
		return "%s %s" % [out, MARKING_THRESHOLD % Tactics.TIGHT_MARK_FLOOR]
	return out
