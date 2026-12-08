class_name SeasonRollover
extends RefCounted


static func apply(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {"ok": false, "reason": "no_season"}
	if SeasonHemisphere.both_continents(season):
		return _apply_finished_hemisphere(season)
	if season.save.status() != "complete" or season.record.fixtures.unplayed() > 0:
		return {"ok": false, "reason": "season_open"}
	var played_index := season.save.season_index()
	return SeasonRolloverRun.new(season, {
		"hemisphere": "", "competitions": [],
		"played_index": played_index, "index": played_index + 1,
		"played_label": season.save.season_label(),
		"from_date": str(season.save.current_date()),
	}).run()


static func _apply_finished_hemisphere(season: LeagueSeason) -> Dictionary:
	var hemisphere := _finished_hemisphere(season)
	if hemisphere == "":
		return {"ok": false, "reason": "season_open"}
	var played_index := SeasonHemisphereRollover.index_of(season.save, hemisphere)
	return SeasonRolloverRun.new(season, {
		"hemisphere": hemisphere,
		"competitions": SeasonHemisphere.competitions(season, hemisphere),
		"played_index": played_index, "index": played_index + 1,
		"played_label": SeasonHemisphereRollover.label_of(season.save, hemisphere),
		"from_date": str(season.save.current_date()),
	}).run()


static func _finished_hemisphere(season: LeagueSeason) -> String:
	if SeasonHemisphere.finished(season, SeasonHemisphere.EUROPE):
		return SeasonHemisphere.EUROPE
	if SeasonHemisphere.finished(season, SeasonHemisphere.SOUTH_AMERICA):
		return SeasonHemisphere.SOUTH_AMERICA
	return ""
