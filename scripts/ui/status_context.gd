class_name StatusContext
extends RefCounted


static var _snapshot_date := ""
static var _snapshot_ready := false


static func warm() -> void:
	if _snapshot_ready or LeagueLedger.bound():
		return
	_snapshot_ready = true
	_snapshot_date = str(PLRepository.shared().meta().get("snapshot_date", ""))


static func snapshot_date() -> String:
	warm()
	return _snapshot_date


static func season_context(season: LeagueSeasonCore) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var save: LeagueSave = season.save
	var label := str(season.published_season_label)
	if label == "":
		label = save.season_label()
	return {"save_open": true, "name": save.name(), "season_label": label,
		"date": save.current_date()}


static func snapshot_context() -> Dictionary:
	return {"save_open": false, "name": "", "season_label": "",
		"date": snapshot_date()}


static func open_context(season: LeagueSeasonCore) -> Dictionary:
	var ctx := season_context(season)
	return ctx if not ctx.is_empty() else snapshot_context()
