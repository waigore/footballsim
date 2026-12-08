extends RefCounted

## sweep shot scenarios: the former per-theme drivers, one inner class
## each. `run.gd --theme <id>` instantiates `<id>` and awaits `_initialize`.


class aggression_sweep extends "res://tools/shots/scenario.gd":

	## The witness for the aggression lever: what the same staged challenge does as a
	## side's `aggression` bar moves. A full match yields ~10 fouls, which cannot
	## resolve a style at any sane n; a staged duel sweep can, the same way
	## `cross_choice_sweep.gd` resolves the cross preference.
	##
	##   godot --headless --path . --script res://tools/shots/run.gd -- --theme=aggression_sweep
	##
	## `MatchContact` leans both halves of the duel, so read both columns: a side
	## higher on the bar must win more of the same challenge **and** give more of
	## them away when it misses. A bar that raised only the wins would be a free
	## upgrade, not a style.
	##
	## The duel is staged 25 m from the **carrier's** own goal — still outside the
	## box, so a foul is a free kick rather than a penalty — because that is where
	## `_attempt_tackle` prices a foul at its highest and the missed half can be read
	## at a sane n. The win column does not depend on where the duel is.


	const TRIALS := 3000
	const LEVELS := [0.0, 0.48, 0.535, 0.62, 1.0]


	func _initialize() -> void:
		print("aggression | won%  | fouls per 100 lost")
		for level in LEVELS:
			var eng := MatchEngine.new(4242, "ENG-MUN1", "ENG-MCI1")
			eng.phase = "play"
			eng.possession_team = 0
			var def = null
			for q in eng.players:
				if q.team == 1 and not q.is_gk:
					def = q
					break
			var carrier = null
			for q in eng.players:
				if q.team == 0 and not q.is_gk:
					carrier = q
					break
			var style: Dictionary = eng.style_of(1).duplicate()
			style["aggression"] = level
			eng.live_style[1] = style
			var spot: Vector2 = eng.own_goal_pos(0) + Vector2(float(eng.teams[0]["dir"]) * 25.0, 0.0)
			var won := 0
			var fouls := 0
			for i in range(TRIALS):
				# The same challenge every time: 1.2 m apart, facing, level speed.
				carrier.pos = spot
				carrier.vel = Vector2.ZERO
				carrier.has_ball = true
				carrier.cooldown = 0.0
				carrier.sent_off = false
				def.pos = spot + Vector2(-float(eng.teams[0]["dir"]) * 1.2, 0.0)
				def.vel = Vector2.ZERO
				def.facing = Vector2(float(eng.teams[0]["dir"]), 0.0)
				def.cooldown = 0.0
				def.sent_off = false
				def.yellow = 0
				eng.ball.pos = spot
				eng.ball.owner_id = carrier.id
				eng.ball.vel = Vector2.ZERO
				eng.ball.shot_team = -1
				var t0: int = int(def.stats["tackles"])
				var f0: int = int(eng.stats[1]["fouls"])
				eng._attempt_tackle(def, carrier)
				won += int(def.stats["tackles"]) - t0
				fouls += int(eng.stats[1]["fouls"]) - f0
			var lost: int = TRIALS - won
			print("%.3f      | %.1f | %.2f" % [
				level, float(won) * 100.0 / float(TRIALS),
				float(fouls) * 100.0 / maxf(float(lost), 1.0)])
		quit(0)

class cross_choice_sweep extends "res://tools/shots/scenario.gd":

	## The witness for DR-20261126-22: how many staged wide-carrier geometries change
	## the ball they play when the side's `crossing` lever moves from its low end to
	## its high end. A full match produces about five crosses, which cannot resolve a
	## preference at any sane n; a geometry sweep can.
	##
	##   godot --headless --path . --script res://tools/shots/run.gd -- --theme=cross_choice_sweep
	##
	## The shipped slope (`CROSS_PULL_SPAN` 2.0) changes ~91 of 375 cells; a flat pull
	## changes 2, which is why the slope is fitted rather than assumed.


	func _initialize() -> void:
		var differs := 0
		var cells := 0
		var low_cross := 0
		var high_cross := 0
		var sample: Array = []
		for cy in [0.05, 0.10, 0.15, 0.20, 0.25]:
			for cx in [0.62, 0.68, 0.74, 0.80, 0.86]:
				for my in [0.30, 0.40, 0.50, 0.60, 0.70]:
					for mx in [0.86, 0.90, 0.94]:
						var kinds: Array = []
						for level in [0.0, 1.0]:
							var eng := MatchEngine.new(770 + cells, "ENG-MUN1", "ENG-MCI1")
							eng.phase = "play"
							eng.possession_team = 0
							# Park the other side on its own byline, keeper in goal.
							for q in eng.players:
								if q.team == 1 and not q.is_gk:
									q.pos = Vector2(eng.L - 2.0, 2.0 + float(q.id % 60))
							var p = null
							for q in eng.players:
								if q.team == 0 and not q.is_gk:
									p = q
									break
							var mate = null
							for q in eng.players:
								if q.team == 0 and q.id != p.id and not q.is_gk:
									mate = q
									break
							p.pos = eng.to_world(0, Vector2(cx, cy))
							mate.pos = Vector2(eng.L * mx if eng.teams[0]["dir"] == 1 else eng.L * (1.0 - mx), eng.W * my)
							eng.ball.pos = p.pos
							eng.ball.owner_id = p.id
							eng.ball.vel = Vector2.ZERO
							var style: Dictionary = eng.style_of(0).duplicate()
							style["crossing"] = level
							eng.live_style[0] = style
							eng.brain.on_ball.reset_state()
							var choice: Dictionary = eng.brain.on_ball.passes.best_pass(p, style)
							kinds.append(str(choice["kind"]))
						cells += 1
						if kinds[0] == "cross":
							low_cross += 1
						if kinds[1] == "cross":
							high_cross += 1
						if kinds[0] != kinds[1]:
							differs += 1
							if sample.size() < 6:
								sample.append("c=(%.2f,%.2f) m=(%.2f,%.2f) %s->%s" % [cx, cy, mx, my, kinds[0], kinds[1]])
		print("CELLS %d  cross@low=%d  cross@high=%d  CHOICE DIFFERS=%d" % [cells, low_cross, high_cross, differs])
		for s in sample:
			print("  ", s)
		quit()

class kicking_sweep extends "res://tools/shots/scenario.gd":

	## The witness for the keeper's KICKING bar: where the same staged goal kick
	## lands as the keeper's boot moves. A full match gives a handful of keeper long
	## balls, which cannot resolve a rating at any sane n; a staged goal kick can,
	## the same way `aggression_sweep.gd` resolves the challenge and
	## `cross_choice_sweep.gd` resolves the cross.
	##
	##   godot --headless --path . --script res://tools/shots/run.gd -- --theme=kicking_sweep
	##
	## Two columns, because `MatchKicking` reads both halves of the same ball:
	##
	##   travel  — metres the punt carries from the goal-kick spot (a strong boot
	##             puts it past the target the engine asks for, a weak one drops it
	##             short of it);
	##   off     — metres the ball lands off its own line (a boot at or above the
	##             league's mean lands it true, exactly as the engine always did).
	##
	## The kick is staged on the real goal-kick spot and line, and the landing point
	## is read through the same pure module the engine calls, with the seed's own
	## draws — the rule reads only the keeper's rating, so the geometry can be fixed.


	const TRIALS := 400
	const LEVELS := [44.0, 49.0, 56.0, 64.75, 70.0, 79.0]


	func _initialize() -> void:
		print("kicking | travel m | off-line m | line err")
		for level in LEVELS:
			var eng := MatchEngine.new(4242, "ENG-MUN1", "ENG-MCI1")
			eng.phase = "play"
			var gk = eng._gk_of(0)
			var bars: Dictionary = gk.gk.duplicate()
			bars["kic"] = level
			var dir: float = float(eng.teams[0]["dir"])
			gk.pos = Vector2(5.5 if dir == 1 else eng.L - 5.5, eng.W * 0.5)
			var aim: Vector2 = Vector2(eng.L * 0.5 + dir * 12.0, eng.W * 0.5)
			var travel := 0.0
			var off := 0.0
			for i in range(TRIALS):
				var landing: Vector2 = MatchKicking.landing(bars, gk.pos, aim,
					eng.rng.randf_range(-1.0, 1.0), eng.rng.randf_range(-1.0, 1.0))
				var line: Vector2 = (aim - gk.pos).normalized()
				var rel: Vector2 = landing - gk.pos
				travel += rel.dot(line)
				off += absf(rel.cross(line))
			travel /= float(TRIALS)
			off /= float(TRIALS)
			print("%5.2f   | %6.2f   | %6.2f     | %.2f deg" % [
				level, travel, off, rad_to_deg(atan2(off, maxf(travel, 0.01)))])
		quit()

class marking_sweep extends "res://tools/shots/scenario.gd":

	## Witness for the `marking` opposition instruction (wiki Live tactics:
	## `zonal` / `man` — "man-marking radius (30 m vs 26 m)").
	##
	## Staged geometry sweep: one home striker stands a fixed distance from the away
	## goal, one away centre-back stands `gap` metres further out, and the ball sits
	## beyond them both — the picture where a defender may legally step out to a man
	## (a mark upfield of the ball is refused by the block's own guard). For each
	## cell it records the mark handed out and the target the defender runs to, under
	## `zonal` and under `man`.
	##
	##   godot --headless --path . --script res://tools/shots/run.gd -- --theme=marking_sweep
	##
	## Only the 26–30 m band can tell the two instructions apart: inside 26 m both
	## reach, beyond 30 m neither does. A whole match cannot resolve it — one
	## defender's mark moves a metre or two inside a chaotic picture.


	func _initialize() -> void:
		var cells := 0
		var differs := 0
		var zonal_marks := 0
		var man_marks := 0
		var band_hits := 0
		for gap in [14.0, 18.0, 22.0, 25.0, 26.5, 28.0, 29.5, 33.0]:
			for ay in [0.38, 0.46, 0.54, 0.62]:
				var z: Dictionary = _cell(gap, ay, "zonal")
				var m: Dictionary = _cell(gap, ay, "man")
				cells += 1
				if z["mark"] >= 0:
					zonal_marks += 1
				if m["mark"] >= 0:
					man_marks += 1
				if gap > 26.0 and gap < 30.0:
					band_hits += 1
					var line := "gap=%4.1f ay=%.2f  zonal %s  man %s  z=(%.1f,%.1f) m=(%.1f,%.1f)" % [
						gap, ay,
						"MARK " if z["mark"] >= 0 else "free ",
						"MARK " if m["mark"] >= 0 else "free ",
						z["target"].x, z["target"].y, m["target"].x, m["target"].y]
					if z["mark"] != m["mark"]:
						line += "  <- assignment differs"
					print(line)
				if z["target"].distance_to(m["target"]) > 0.05:
					differs += 1
		print("CELLS %d  band cells=%d  zonal marks=%d  man marks=%d  TARGET DIFFERS=%d" % [
			cells, band_hits, zonal_marks, man_marks, differs])
		quit()

	## One cell: away (team 1) defends and carries the instruction; its right
	## centre-back is `gap` metres from a home striker who has dropped goal-side of
	## the ball.
	func _cell(gap: float, ay: float, instruction: String) -> Dictionary:
		var eng := MatchEngine.new(770)
		eng.phase = "play"
		eng.possession_team = 0
		# Park every other body out of the picture so only this pair is read.
		for q in eng.players:
			if q.sent_off or q.is_gk:
				continue
			q.pos = Vector2(eng.L * 0.02 if q.team == 1 else eng.L * 0.98, 1.0 + float(q.id % 66))
		var own: Vector2 = eng.own_goal_pos(1)
		var dir: float = 1.0 if own.x < eng.L * 0.5 else -1.0
		var runner = null
		for q in eng.players:
			if q.team == 0 and q.role == "ST":
				runner = q
				break
		runner.pos = own + Vector2(dir * 36.0, eng.W * ay - eng.W * 0.5)
		var back = null
		for q in eng.players:
			if q.team == 1 and q.role == "RCB":
				back = q
				break
		back.pos = runner.pos - Vector2(dir * gap, 0.0)
		# The ball sits beyond the pair, away from the away goal: the block's guard
		# refuses a mark that is further upfield than the ball.
		eng.ball.pos = own + Vector2(dir * 46.0, 0.0)
		eng.ball.owner_id = -1
		eng.ball.vel = Vector2.ZERO
		var t: Tactics = eng.manager.tactics_for(1)
		t.opposition["marking"] = instruction
		eng.live_style[1] = t.style()
		eng.brain._assign_marks()
		var mark: int = back.mark_id
		eng.brain._update_shapes()
		return {"target": back.target, "mark": mark}

class own_goal_sweep extends "res://tools/shots/scenario.gd":

	## Witness for the AUTO own-goal share: how often a watched match's goals are
	## own goals. The synthetic report may mark a share of its goals as own goals,
	## and that share has to be the rate the physics engine actually produces, not
	## a number picked by hand.
	##
	##   godot --headless --path . --script res://tools/shots/run.gd -- --theme=own_goal_sweep \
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

	func _initialize() -> void:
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
