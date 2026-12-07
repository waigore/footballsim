extends SceneTree

## Witness for the AUTO own-goal share: how often a watched match's goals are
## own goals. The synthetic report may mark a share of its goals as own goals,
## and that share has to be the rate the physics engine actually produces, not
## a number picked by hand.
##
##   godot --headless --path . --script res://tools/shots/own_goal_sweep.gd \
##       -- --seeds=1-12 [--budget=600]
##
## Fixed seed sample: the same seed range prints the same ratio. One full match
## per seed, sim only (no pitch, HUD or highlights), with the goals read off the
## engine's own `goal_sheet`.

const HOME := "ENG-MUN1"
const AWAY := "ENG-MCI1"
const DEFAULT_BUDGET_SEC := 600.0
const PROGRESS_EVERY := 3600

var budget := DEFAULT_BUDGET_SEC

func _init() -> void:
	var seeds := _seeds()
	var goals := 0
	var own := 0
	for seed in seeds:
		var started := Time.get_ticks_msec()
		var eng := MatchEngine.new(seed, HOME, AWAY)
		eng.verbose = false
		eng.record_trails = false
		var ticks := 0
		while eng.phase != "full_time":
			if eng.phase == "half_time":
				eng.begin_second_half()
			eng.tick()
			ticks += 1
			if ticks % PROGRESS_EVERY == 0:
				var at := float(Time.get_ticks_msec() - started) / 1000.0
				print("seed %d running %.0fs phase=%s clock=%s" % [
					seed, at, eng.phase, eng.display_clock()])
				if at > budget:
					print("FAIL seed %d did not reach full time" % seed)
					quit(1)
					return
		var match_goals: int = eng.goal_sheet.size()
		var match_own := 0
		for row in eng.goal_sheet:
			if bool((row as Dictionary).get("own_goal", false)):
				match_own += 1
		goals += match_goals
		own += match_own
		print("seed %d  %d-%d  goals=%d own=%d  (%.0fs)" % [
			seed, int(eng.score[0]), int(eng.score[1]), match_goals, match_own,
			float(Time.get_ticks_msec() - started) / 1000.0])
	var share := float(own) / maxf(float(goals), 1.0)
	print("TOTAL seeds=%d goals=%d own=%d share=%.4f (1 in %.1f)" % [
		seeds.size(), goals, own, share, 1.0 / maxf(share, 0.0001)])
	quit(0)

func _seeds() -> Array:
	var out: Array = []
	for arg in OS.get_cmdline_user_args():
		var text := str(arg)
		if text.begins_with("--budget="):
			budget = float(text.trim_prefix("--budget="))
			continue
		if not text.begins_with("--seeds="):
			continue
		for part in text.trim_prefix("--seeds=").split(","):
			var bounds := str(part).split("-")
			if bounds.size() == 1:
				out.append(int(bounds[0]))
				continue
			if bounds.size() == 2:
				for seed in range(int(bounds[0]), int(bounds[1]) + 1):
					out.append(seed)
	if out.is_empty():
		out = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
	return out
