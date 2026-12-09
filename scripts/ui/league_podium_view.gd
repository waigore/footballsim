class_name LeaguePodiumView
extends RefCounted


static func build(screen: Object, state: Dictionary, rules: Dictionary) -> Dictionary:
	return {"summary": state.get("summary", {}), "name": state.get("name", ""),
		"season": state.get("season_label", ""),
		"table": state.get("table", []), "rules": state.get("rules", rules),
		"continental": state.get("continental", []),
		"player_interests": state.get("player_interests", []),
		"touch": bool(screen.touch)}
