class_name LeagueView
extends RefCounted


static func panel_reading(mode: String) -> String:
	return LeaguePose.reading_of(mode)


static func header_primary(mode: String) -> bool:
	return LeaguePose.primary_of(mode)


static func scroll_cue(mode: String) -> bool:
	return LeaguePose.cue_of(mode)


static func build(screen: Object) -> Dictionary:
	var mode := str(screen.mode)
	var builder := LeaguePose.build_of(mode)
	if builder == "" or not LeagueViewBuilders.BUILDERS.has(builder):
		return {}
	var made: Dictionary = (LeagueViewBuilders.BUILDERS[builder] as Callable).call(screen)
	made["screen"] = mode
	return made
