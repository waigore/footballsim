class_name ManagerProfileCopy
extends RefCounted

const TOLERANCE := 0.005
const TEXT_TONE := &"text"
const DIM_TONE := &"dim"
const HIGH_PRESS_NOTE := "(starts matches with high press trigger and man marking)"
const MIX_NOTE := "Custom mix — edited from presets."
const LEVER_LABEL := {"mentality": "Mentality", "press": "Press", "formation": "Formation",
	"width": "Width", "tempo": "Tempo", "line": "Line", "set_piece": "Set pieces",
	"time_wasting": "Time wasting", "press_trigger": "Press trigger", "marking": "Marking"}
const LEVER_EFFECT := {
	"mentality": "Jumps two steps towards attack when chasing or conceding late.",
	"press": "Adds extra pressing when chasing or reacting, and eases off further when tired.",
	"formation": "Gambles with 4-3-3 / 4-4-2 when chasing, or 5-3-2 / 4-1-4-1 to hold a lead.",
	"width": "Stretches play wider when chasing a game.",
	"tempo": "Slows the tempo when ahead or tired.",
	"line": "Pushes the defensive line higher when behind and drops it deeper when protecting.",
	"set_piece": "Switches corners to near-post when behind or chasing.",
	"time_wasting": "Holds restarts longer when protecting a late lead.",
	"press_trigger": "May switch up to a high press trigger during the match.",
	"marking": "May switch to man marking during the match.",
}
const CONTROL_EXPLAIN := {
	"personality": "Fills the manager settings below without changing your Style step. You can still edit anything.",
	"mentality": "His starting attitude. In matches he moves it up or down a seven-step scale.",
	"levers": "Preferred in-match changes. Highlighted levers unlock extra or stronger calls on top of normal match reactions.",
	"reactive": "How readily he responds to goals, red cards and the other manager's changes.",
	"stubborn": "Resists changes in the match, and keeps his preferred line-up even when another looks stronger.",
	"risk": "Above the middle he chases games with attacking shapes, a high press and man marking. Below it he plays safe.",
	"sub_style": "How early and how often he turns to his bench, including multi-sub stoppages.",
	"trait": "A short description shown on his manager page. It does not change how he plays.",
}
const SLIDER_ENDS := {
	"reactive": ["Calm", "Reactive"],
	"stubborn": ["Flexible", "Stubborn"],
	"risk": ["Safe", "Bold"],
	"sub_style": ["Late", "Early"],
}
const TAGS := {
	"reactive": ["Very Calm", "Calm", "Balanced", "Reactive", "Instant"],
	"stubborn": ["Flexible", "Open", "Balanced", "Stubborn", "Rigid"],
	"risk": ["Very Safe", "Safe", "Balanced", "Bold", "All-Out"],
	"patience": ["Quick", "Active", "Balanced", "Patient", "Very Patient"],
	"sub_style": ["Very Late", "Late", "Balanced", "Early", "Proactive"],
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
	if key == "patience":
		return patience_note({})
	if CONTROL_EXPLAIN.has(key):
		return str(CONTROL_EXPLAIN[key])
	return lever_effect(key)


static func lever_label(lever: String) -> String:
	return str(LEVER_LABEL.get(lever, lever.capitalize()))


static func lever_effect(lever: String) -> String:
	return str(LEVER_EFFECT.get(lever, ""))


static func lever_line(lever: String, active: bool) -> String:
	var mark := "✓" if active else "·"
	return "%s %s — %s" % [mark, lever_label(lever), lever_effect(lever)]


static func lever_guide(levers: Array) -> Array:
	var out: Array = []
	for lever in CustomClubSchema.LEVERS:
		var key := str(lever)
		var active := levers.has(key)
		out.append({"text": lever_line(key, active), "tone": TEXT_TONE if active else DIM_TONE})
	return out


static func slider_ends(key: String) -> Array:
	if key == "patience":
		return ["%d min" % low_minutes(), "Patient"]
	return (SLIDER_ENDS.get(key, []) as Array).duplicate()


static func encyclopedia_note(key: String, manager: Dictionary = {}) -> String:
	if key != "patience":
		return explain(key)
	return "Shortest wait between tactical changes: %d min at %d or below, rising to %d min at 100 (now %d min)." % [
		low_minutes(), roundi(MatchCadence.NEUTRAL_PATIENCE * 100.0), high_minutes(),
		patience_minutes(manager)]


static func slider_note(key: String, manager: Dictionary = {}) -> String:
	if key == "patience":
		return patience_note(manager)
	return explain(key)

static func patience_minutes(profile: Dictionary) -> int:
	return roundi(MatchCadence.tactics_gap(profile) / 60.0)


static func low_minutes() -> int:
	return roundi(MatchCadence.tactics_gap({"patience": MatchCadence.NEUTRAL_PATIENCE}) / 60.0)


static func high_minutes() -> int:
	return roundi(MatchCadence.tactics_gap({"patience": 1.0}) / 60.0)


static func patience_note(manager: Dictionary = {}) -> String:
	return "Shortest wait between tactical changes: %d min at %.2f or below, rising to %d min at 1.00 (now %d min)." % [
		low_minutes(), MatchCadence.NEUTRAL_PATIENCE, high_minutes(), patience_minutes(manager)]


static func preset_match(manager: Dictionary) -> String:
	for id in CustomClubPresets.ORDER:
		if _preset_matches(manager, CustomClubPresets.manager(str(id))):
			return str(id)
	return ""


static func preset_status(manager: Dictionary) -> Dictionary:
	var id := preset_match(manager)
	if id == "":
		return {"text": MIX_NOTE, "tone": DIM_TONE, "id": ""}
	var spec := CustomClubPresets.preset(id)
	var tail := " %s" % HIGH_PRESS_NOTE if id == "high_press" else ""
	return {"text": "Active preset: %s — %s%s." % [str(spec.get("label", id)),
		str(spec.get("trait", "")), tail], "tone": TEXT_TONE, "id": id}


static func _preset_matches(manager: Dictionary, spec: Dictionary) -> bool:
	if str(manager.get("mentality", "")) != str(spec.get("mentality", "")):
		return false
	if str(manager.get("trait", "")) != str(spec.get("trait", "")):
		return false
	if not _same_set(manager.get("levers", []), spec.get("levers", [])):
		return false
	for key in CustomClubSchema.PERSONALITY_KEYS:
		var want := float(spec.get(key, ManagerData.DEFAULT.get(key, 0.0)))
		var got := float(manager.get(key, NAN))
		if is_nan(got) or absf(got - want) > TOLERANCE + 0.000001:
			return false
	for key in ["press_trigger", "marking"]:
		if _optional(manager.get(key)) != _optional(spec.get(key)):
			return false
	return true


static func _same_set(raw: Variant, other: Variant) -> bool:
	if not raw is Array or not other is Array:
		return false
	var a: Array = []
	for item in raw:
		var text := str(item)
		if not a.has(text):
			a.append(text)
	var b: Array = []
	for item in other:
		var text := str(item)
		if not b.has(text):
			b.append(text)
	a.sort()
	b.sort()
	return a == b


static func _optional(value: Variant) -> String:
	if value == null:
		return ""
	return str(value)
