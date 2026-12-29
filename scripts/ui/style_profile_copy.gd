class_name StyleProfileCopy
extends RefCounted

const TOLERANCE := 0.005
const TEXT_TONE := &"text"
const DIM_TONE := &"dim"
const MIX_NOTE := "Custom mix — edited from presets."
const TAGS := {
	"style_possession": ["Very Low", "Low", "Balanced", "High", "Dominant"],
	"style_tempo": ["Very Slow", "Measured", "Balanced", "Fast", "Relentless"],
	"style_press": ["Stand Off", "Low", "Balanced", "High", "Full Press"],
	"style_line": ["Very Deep", "Deep", "Mid Block", "High", "Very High"],
	"style_width": ["Very Narrow", "Narrow", "Balanced", "Wide", "Very Wide"],
	"style_directness": ["Very Short", "Short", "Balanced", "Direct", "Long Ball"],
	"style_crossing": ["Rare", "Low", "Balanced", "Frequent", "Heavy"],
	"style_aggression": ["Cautious", "Controlled", "Balanced", "Hard", "Fierce"],
}
const ENDS := {
	"style_possession": ["Counter", "Possession"],
	"style_tempo": ["Slow", "Fast"],
	"style_press": ["Stand off", "High press"],
	"style_line": ["Deep", "High"],
	"style_width": ["Narrow", "Wide"],
	"style_directness": ["Short", "Direct"],
	"style_crossing": ["Rare", "Frequent"],
	"style_aggression": ["Cautious", "Fierce"],
}
const EXPLAIN := {
	"formation": "The shape your team starts in.",
	"second_formation": "Optional backup shape. Before each match the manager uses it only when your available eleven rates enough higher in it to beat his Stubbornness. Left on None, your team always starts in the first formation.",
	"preset": "Picking a preset fills Formation and all eight style sliders. It never changes Step 7 (Manager), and you can still edit any value afterwards.",
	"style_possession": "How much your side tries to keep the ball. Low looks to hit on the counter; high holds possession.",
	"style_tempo": "How fast your side moves the ball. Low slows the game down; high speeds it up.",
	"style_press": "How far up the pitch your side presses. Low stands off; high presses high up the field.",
	"style_line": "How high your defensive line holds. Low sits deep; high pushes the line up.",
	"style_width": "How wide your side spreads in attack. Narrow keeps play central; wide stretches the pitch.",
	"style_directness": "How straight your passing is. Low plays short passes; high goes long and direct.",
	"style_crossing": "How often your side crosses. Low keeps the ball on the ground; high puts in more crosses.",
	"style_aggression": "How hard your players commit to tackles and duels. Low is cautious; high is fierce.",
}
const CLUB_EXPLAIN := {
	"style_possession": "How much a club tries to keep the ball. Low looks to hit on the counter; high holds possession.",
	"style_tempo": "How fast a club moves the ball. Low slows the game down; high speeds it up.",
	"style_press": "How far up the pitch a club presses. Low stands off; high presses high up the field.",
	"style_line": "How high a club's defensive line holds. Low sits deep; high pushes the line up.",
	"style_width": "How wide a club spreads in attack. Narrow keeps play central; wide stretches the pitch.",
	"style_directness": "How straight a club's passing is. Low plays short passes; high goes long and direct.",
	"style_crossing": "How often a club crosses. Low keeps the ball on the ground; high puts in more crosses.",
	"style_aggression": "How hard a club's players commit to tackles and duels. Low is cautious; high is fierce.",
}
const SUMMARY := {
	"steady_hand": "balanced style on a 4-2-3-1",
	"high_press": "high press, high line and quick tempo",
	"possession_control": "patient possession and short passing",
	"low_block": "deep block, slow tempo and direct balls",
	"wing_overloads": "wide play and heavy crossing",
	"set_piece_specialist": "balanced shape with set-piece focus",
}


static func band(value: float) -> int:
	var at := clampf(value, 0.0, 1.0)
	if at < 0.20:
		return 0
	if at < 0.40:
		return 1
	if at < 0.60:
		return 2
	if at < 0.80:
		return 3
	return 4


static func tag(key: String, value: float) -> String:
	var tags: Array = TAGS.get(key, [])
	if tags.size() != 5:
		return ""
	return str(tags[band(value)])


static func explain(key: String) -> String:
	return str(EXPLAIN.get(key, ""))


static func slider_ends(key: String) -> Array:
	return (ENDS.get(key, []) as Array).duplicate()


static func slider_note(key: String, draft: CustomClubDraft = null) -> String:
	var base := explain(key)
	if key == "style_line":
		return base + " " + _line_text(_style(draft, key))
	if key == "style_press":
		return base + " " + _press_text(draft, _style(draft, key))
	if key == "style_aggression":
		return base + " " + _aggression_text(draft, _style(draft, key))
	return base


static func club_note(key: String, style: Dictionary, manager: Dictionary = {}) -> String:
	var full_key := key if key.begins_with("style_") else "style_" + key
	var base := str(CLUB_EXPLAIN.get(full_key, explain(full_key)))
	var value := _club_style(full_key, style)
	match full_key:
		"style_line":
			return base + " " + _club_line_text(value)
		"style_press":
			return base + " " + _club_press_text(value, manager)
		"style_aggression":
			return base + " " + _club_aggression_text(value, manager)
	return base


static func _club_style(full_key: String, style: Dictionary) -> float:
	var short := full_key.substr(6) if full_key.begins_with("style_") else full_key
	var raw: Variant = style.get(short, 0.5)
	return float(raw) if raw is float or raw is int else 0.5


static func _club_line_text(line: float) -> String:
	var base := MatchMovementParams.LINE_BASE
	var per := MatchMovementParams.LINE_PER
	return "Held line height: now %d m (%d m at 0, %d m at 100)." % [
		roundi(base + per * line), roundi(base), roundi(base + per)]


static func _club_press_text(press: float, manager: Dictionary) -> String:
	var trigger := _kickoff_press(manager, press)
	var base := MatchMovementParams.PRESS_TRAVEL_BASE
	var per := MatchMovementParams.PRESS_TRAVEL_PER
	var bonus := MatchMovementParams.PRESS_TRIGGER_BONUS
	var bonus_now := bonus if trigger == "high" else 0.0
	var low := roundi(MatchPressBudget.LOW_PRESS * 100.0)
	var high := roundi(MatchPressBudget.HIGH_PRESS * 100.0)
	var cap := int(MatchPressBudget.ANTI_SWARM)
	var text := "Press reach: now %d m (%d m at 0, %d m at 100; +%d m with high press trigger)." % [
		roundi(base + per * press + bonus_now), roundi(base), roundi(base + per),
		roundi(bonus)]
	text += " Pressers: 1 below %d; 1–%d from %d to %d (%d on a press trigger); %d outside their own third above %d." % [
		low, cap, low, high, cap, cap, high]
	if manager.has("press_trigger"):
		text += " " + _manager_phrase(manager, "starts matches on %s press trigger." % trigger)
	elif press >= Tactics.HIGH_PRESS_FLOOR:
		text += " At %d or above, matches start on the high press trigger (+%d m reach)." % [
			roundi(Tactics.HIGH_PRESS_FLOOR * 100.0), roundi(bonus)]
	else:
		text += " Matches start on the standard press trigger (high press activates automatically at %d or above)." % roundi(Tactics.HIGH_PRESS_FLOOR * 100.0)
	return text


static func _club_aggression_text(aggression: float, manager: Dictionary) -> String:
	var text := "League neutral point for tackle wins and foul risk is %.1f." % (MatchContact.NEUTRAL * 100.0)
	var floor := roundi(Tactics.TIGHT_MARK_FLOOR * 100.0)
	if manager.has("marking"):
		var marking := Tactics.normalize_marking(manager.get("marking"))
		var short := "man" if marking == "man" else "zonal"
		text += " " + _manager_phrase(manager, "starts matches on %s marking." % short)
	elif aggression >= Tactics.TIGHT_MARK_FLOOR:
		text += " At %d or above, matches start on man marking." % floor
	else:
		text += " Matches start on zonal marking (man marking activates automatically at %d or above)." % floor
	return text


static func _manager_phrase(manager: Dictionary, tail: String) -> String:
	var name := str(manager.get("name", "")).strip_edges()
	if name == "":
		return "Manager " + tail
	return "Manager (%s) %s" % [name, tail]


static func preset_match(draft: CustomClubDraft) -> String:
	if draft == null:
		return ""
	var formation := draft.text_of("tactics/formation")
	for id in CustomClubPresets.ORDER:
		if _preset_matches(draft, str(id), formation):
			return str(id)
	return ""


static func preset_status(draft: CustomClubDraft) -> Dictionary:
	var id := preset_match(draft)
	if id == "":
		return {"text": MIX_NOTE, "tone": DIM_TONE, "id": ""}
	return {"text": "Active preset: %s — %s." % [CustomClubPresets.label(id),
		str(SUMMARY.get(id, ""))], "tone": TEXT_TONE, "id": id}


static func _style(draft: CustomClubDraft, key: String) -> float:
	if draft == null:
		return 0.5
	var raw: Variant = draft.read("tactics/" + key)
	return float(raw) if raw is float or raw is int else 0.5


static func _manager(draft: CustomClubDraft) -> Dictionary:
	if draft == null:
		return {}
	var raw: Variant = draft.club.get("manager", {})
	return raw if raw is Dictionary else {}


static func _line_text(line: float) -> String:
	var base := MatchMovementParams.LINE_BASE
	var per := MatchMovementParams.LINE_PER
	return "Held line height: now %d m (%d m at 0.00, %d m at 1.00)." % [
		roundi(base + per * line), roundi(base), roundi(base + per)]


static func _press_text(draft: CustomClubDraft, press: float) -> String:
	var manager := _manager(draft)
	var trigger := _kickoff_press(manager, press)
	var base := MatchMovementParams.PRESS_TRAVEL_BASE
	var per := MatchMovementParams.PRESS_TRAVEL_PER
	var bonus := MatchMovementParams.PRESS_TRIGGER_BONUS
	var bonus_now := bonus if trigger == "high" else 0.0
	var cap := int(MatchPressBudget.ANTI_SWARM)
	var text := "Press reach: now %d m (%d m at 0.00, %d m at 1.00; +%d m when the high press trigger is active)." % [
		roundi(base + per * press + bonus_now), roundi(base), roundi(base + per),
		roundi(bonus)]
	text += " Pressers: 1 below %.2f; 1–%d from %.2f to %.2f (%d when a press trigger fires); %d outside your own third above %.2f." % [
		MatchPressBudget.LOW_PRESS, cap, MatchPressBudget.LOW_PRESS,
		MatchPressBudget.HIGH_PRESS, cap, cap, MatchPressBudget.HIGH_PRESS]
	if manager.has("press_trigger"):
		text += " The Manager step sets the kick-off press trigger: %s." % \
			Tactics.press_trigger_label(trigger)
	elif press >= Tactics.HIGH_PRESS_FLOOR:
		text += " At %.2f or above, matches start on the high press trigger (adds %d m to press reach) unless the Manager step sets one." % [
			Tactics.HIGH_PRESS_FLOOR, roundi(bonus)]
	return text


static func _aggression_text(draft: CustomClubDraft, aggression: float) -> String:
	var text := "The league average is %.3f, the neutral point for tackle wins and foul risk." % \
		MatchContact.NEUTRAL
	var manager := _manager(draft)
	var marking := _kickoff_marking(manager, aggression)
	if manager.has("marking"):
		text += " The Manager step sets the kick-off marking: %s." % Tactics.marking_label(marking)
	elif aggression >= Tactics.TIGHT_MARK_FLOOR:
		text += " At %.2f or above, matches start on man marking unless the Manager step sets one." % \
			Tactics.TIGHT_MARK_FLOOR
	return text


static func _kickoff_press(manager: Dictionary, press: float) -> String:
	if manager.has("press_trigger"):
		return Tactics.normalize_press_trigger(manager.get("press_trigger"))
	return "high" if press >= Tactics.HIGH_PRESS_FLOOR else "standard"


static func _kickoff_marking(manager: Dictionary, aggression: float) -> String:
	if manager.has("marking"):
		return Tactics.normalize_marking(manager.get("marking"))
	return "man" if aggression >= Tactics.TIGHT_MARK_FLOOR else "zonal"


static func _preset_matches(draft: CustomClubDraft, id: String, formation: String) -> bool:
	var spec := CustomClubPresets.preset(id)
	if formation != str(spec.get("formation", Formations.DEFAULT_FORMATION)):
		return false
	var expected := CustomClubPresets.style(id)
	for key in CustomClubSchema.STYLE_KEYS:
		var want := float(expected.get(str(key), 0.5))
		if absf(_style(draft, str(key)) - want) > TOLERANCE + 0.000001:
			return false
	return true
