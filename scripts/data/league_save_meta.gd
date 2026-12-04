class_name LeagueSaveMeta
extends RefCounted


static func display_name(save: LeagueSave) -> String:
	if save == null:
		return ""
	return str(save.meta.get("name", save.slug))


static func theme_ready(save: LeagueSave) -> bool:
	return save != null and save.meta.has("season_index")


static func season_label(save: LeagueSave) -> String:
	if save == null:
		return ""
	return str(save.meta.get("season_label", ""))


static func set_season(save: LeagueSave, index: int, label: String) -> bool:
	if save == null:
		return false
	var ok := save.put_meta("season_index", str(maxi(index, 0)))
	return save.put_meta("season_label", label) and ok


static func matchday(save: LeagueSave) -> int:
	if save == null:
		return 1
	return int(save.meta.get("matchday", "1"))


static func set_matchday(save: LeagueSave, value: int) -> void:
	if save == null:
		return
	save.put_meta("matchday", str(maxi(value, 1)))


static func advance_mode(save: LeagueSave) -> String:
	if save == null:
		return "fixture_days"
	return str(save.meta.get("advance_mode", save.rules.get("advance_mode", "fixture_days")))


static func season_start_epoch(save: LeagueSave) -> String:
	if save == null:
		return "europe"
	return str(save.meta.get("season_start_epoch", "europe"))


static func conmebol_on(save: LeagueSave) -> bool:
	return save != null and str(save.meta.get("conmebol", "off")) == "on"


static func uefa_on(save: LeagueSave) -> bool:
	return save != null and str(save.meta.get("uefa", "off")) == "on"
