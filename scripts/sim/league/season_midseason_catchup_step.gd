class_name SeasonMidseasonCatchupStep
extends RefCounted


static func run(ctx: Dictionary, job: LeagueBusyJob) -> Dictionary:
	var state: Dictionary = ctx.get("catchup", {})
	if state.is_empty():
		var q0 := PLDatabase.query_count
		var t0 := Time.get_ticks_usec()
		state = SeasonMidseasonCatchup.begin(ctx["season"], ctx.get("seed_scores", {}))
		ctx["catchup"] = state
		var first_queries := PLDatabase.query_count - q0
		var first_ms := maxi(1, int((Time.get_ticks_usec() - t0) / 1000))
		sync_metrics(state, first_queries, first_ms, first_ms)
		if not bool(state.get("ok", true)):
			LeagueInterest.quiet_installs = false
			LeagueSeasonSteps.abort_create(ctx)
			return {"ok": false, "error": "the mid-season catch-up could not start"}
		if not bool(state.get("pending", false)):
			state["summary"] = SeasonMidseasonCatchup.last_summary.duplicate(true)
			ctx["seed_scores"] = {}
			ctx["catchup"] = {}
			job.label = ""
			return {"ok": true, "result": state.get("summary", {})}
		job.label = SeasonMidseasonCatchup.LABEL
		return {"ok": true, "again": true}
	var q1 := PLDatabase.query_count
	var t1 := Time.get_ticks_usec()
	job.label = SeasonMidseasonCatchup.LABEL
	SeasonMidseasonCatchup.slice(state, LeagueBusyJob.BUDGET_USEC)
	var slice_ms := maxi(1, int((Time.get_ticks_usec() - t1) / 1000))
	var total_queries := int(state.get("queries", 0)) + (PLDatabase.query_count - q1)
	var total_wall := int(state.get("wall_ms", 0)) + slice_ms
	var worst := maxi(int(state.get("worst_slice_ms", 0)), slice_ms)
	sync_metrics(state, total_queries, total_wall, worst)
	if bool(state.get("pending", false)):
		return {"ok": true, "again": true}
	job.label = ""
	ctx["seed_scores"] = {}
	ctx["catchup"] = {}
	return {"ok": true, "result": state.get("summary", {})}


static func sync_metrics(state: Dictionary, queries: int, wall_ms: int, worst_ms: int) -> void:
	state["queries"] = queries
	state["wall_ms"] = wall_ms
	state["worst_slice_ms"] = worst_ms
	SeasonMidseasonCatchup.last_summary["queries"] = queries
	SeasonMidseasonCatchup.last_summary["wall_ms"] = wall_ms
	SeasonMidseasonCatchup.last_summary["worst_slice_ms"] = worst_ms
	if state.get("summary") is Dictionary:
		(state["summary"] as Dictionary)["queries"] = queries
		(state["summary"] as Dictionary)["wall_ms"] = wall_ms
		(state["summary"] as Dictionary)["worst_slice_ms"] = worst_ms
