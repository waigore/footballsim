class_name TestWatchEnvelope
extends RefCounted


static func leftover_watch(season: LeagueSeason, fixture_id: String, watch,
		seed_in: int, home: String, away: String,
		already_recorded: bool = true) -> Dictionary:
	var eng := MatchEngine.new(seed_in, home, away, Callable(), {})
	eng.verbose = false
	eng.phase = "full_time"
	eng.score = [2, 0]
	var host = watch.host
	host.game.engine = eng
	host.game.result_recorded = already_recorded
	watch.engine = eng
	watch.tick()
	return {
		"finishing": bool(season.finishing),
		"watching_fixture": str(season.watching_fixture),
		"played": bool((season.report(fixture_id) as Dictionary).get("played", false)),
		"recorded": bool(host.game.result_recorded),
	}
