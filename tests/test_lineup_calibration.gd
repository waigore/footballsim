extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_lineup_calibration_933")
var CACHE_DIR := TestScratch.dir("cache_lineup_calibration_933")
const SEED := 9331
const COMP := "PL"
const LOW_MAX := 0.35
const HIGH_MIN := 0.55
const TOP_CAP := 0.10
const MARGIN := 0.10
const MIN_CLUBS := 100

var season: LeagueSeason = null


func before_all() -> void:
	LineupConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("_lineup_calibration", "generated", "fixture_days", SEED,
		[COMP], false)
	assert_not_null(season, "the lineup calibration season was not created")


func after_all() -> void:
	LineupConstraints.assert_on_breach = true
	if season != null:
		season.close()
		season = null
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _candidates() -> Array:
	var out: Array = []
	for row in PLRepository.shared().leagues():
		var cid := str(row.get("id", ""))
		for club_id in TeamData.team_ids(cid):
			var team := TeamData.get_team(club_id)
			var preferred := str(team.get("preferred_formation", ""))
			if preferred == "" or not TeamData.is_catalogue(preferred):
				preferred = str(team.get("formation", ""))
			var second := str(team.get("second_formation", ""))
			if not TeamData.is_catalogue(preferred) or not TeamData.is_catalogue(second) \
					or second == preferred:
				continue
			out.append({"club_id": str(club_id), "team": team, "preferred": preferred,
				"second": second,
				"stubborn": float(ManagerData.profile(str(club_id)).get("stubborn", 0.5))})
	return out


func _bucket(stubborn: float, low: Dictionary, mid: Dictionary, high: Dictionary) -> Dictionary:
	if stubborn <= LOW_MAX:
		return low
	if stubborn >= HIGH_MIN:
		return high
	return mid


func _rate(bucket: Dictionary) -> float:
	return float(int(bucket["switch"])) / maxf(float(int(bucket["n"])), 1.0)


func test_flexible_profiles_switch_more_than_stubborn_ones_on_a_first_choice_absence() -> void:
	assert_not_null(season, "the lineup calibration season is missing")
	var cands := _candidates()
	assert_gte(cands.size(), MIN_CLUBS,
		"only %d clubs carry a distinct catalogue second shape" % cands.size())
	var low := {"n": 0, "switch": 0}
	var mid := {"n": 0, "switch": 0}
	var high := {"n": 0, "switch": 0}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for entry in cands:
		var club_id := str(entry["club_id"])
		var team: Dictionary = entry["team"]
		var second := str(entry["second"])
		var bucket := _bucket(float(entry["stubborn"]), low, mid, high)
		var already := SeasonAvailability.unavailable(club_id, "")
		for p in StrongestXI.pick_in(team, str(entry["preferred"]), "", ""):
			var pid := str(p.get("id", ""))
			if already.has(pid):
				continue
			SeasonAvailability.injure(pid, club_id, "2026-08-15", "knock", 5, 1.0)
			var chose := str(StrongestXI.choose(team, "", "").get("chosen", ""))
			PLDatabase.execute(
				"DELETE FROM league_absence WHERE player_id = ? AND competition_id = '';", [pid])
			bucket["n"] = int(bucket["n"]) + 1
			if chose == second:
				bucket["switch"] = int(bucket["switch"]) + 1
	PLDatabase.transaction("COMMIT;")
	var low_rate := _rate(low)
	var mid_rate := _rate(mid)
	var high_rate := _rate(high)
	print("CALIBRATION one-out clubs=%d low=%d/%d (%.1f%%) mid=%d/%d (%.1f%%) high=%d/%d (%.1f%%) margin=%.1f points" % [
		cands.size(), int(low["switch"]), int(low["n"]), low_rate * 100.0,
		int(mid["switch"]), int(mid["n"]), mid_rate * 100.0,
		int(high["switch"]), int(high["n"]), high_rate * 100.0,
		(low_rate - high_rate) * 100.0])
	assert_gt(int(low["n"]), 0, "the low-stubbornness quartile drew no samples")
	assert_gt(int(mid["n"]), 0, "the mid-stubbornness band drew no samples")
	assert_gt(int(high["n"]), 0, "the high-stubbornness quartile drew no samples")
	assert_gt(low_rate, mid_rate,
		"flexible sides switched %.1f%% and the middle band %.1f%%" % [
			low_rate * 100.0, mid_rate * 100.0])
	assert_gt(mid_rate, high_rate,
		"the middle band switched %.1f%% and stubborn sides %.1f%%" % [
			mid_rate * 100.0, high_rate * 100.0])
	assert_lte(high_rate, TOP_CAP,
		"the top stubbornness quartile switched %.1f%% of fixtures, over the %.0f%% cap" % [
			high_rate * 100.0, TOP_CAP * 100.0])
	assert_gte(low_rate - high_rate, MARGIN,
		"the bottom quartile leads the top by only %.1f points, under %.0f" % [
			(low_rate - high_rate) * 100.0, MARGIN * 100.0])
