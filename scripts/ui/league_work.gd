class_name LeagueWork
extends RefCounted


const BUDGET_USEC := 12000

const REPAINT_MS := 250


static func tick(screen: LeagueScreen, delta: float) -> void:
	var job: LeagueBusyJob = screen.busy_job
	if job == null:
		return
	if not job.finished():
		job.step(BUDGET_USEC)
	screen.busy_done = job.done
	screen.busy_total = job.total
	if not job.finished():
		_paint_progress(screen, delta)
		return
	_complete(screen, job)


static func run_to_end(screen: LeagueScreen) -> void:
	var job: LeagueBusyJob = screen.busy_job
	if job == null:
		return
	job.run_to_end()
	screen.busy_done = job.done
	screen.busy_total = job.total
	_complete(screen, job)


static func _paint_progress(screen: LeagueScreen, delta: float) -> void:
	if screen.busy_done == screen.busy_painted:
		return
	screen.busy_clock += delta
	if screen.busy_painted >= 0 and screen.busy_clock < float(REPAINT_MS) / 1000.0:
		return
	screen.busy_clock = 0.0
	screen.busy_painted = screen.busy_done
	screen.refresh()


static func _complete(screen: LeagueScreen, job: LeagueBusyJob) -> void:
	var kind := str(screen.busy)
	screen.clear_busy()
	if job.failed:
		_failed(screen, kind, job)
		return
	match kind:
		"create":
			LeagueSaveDoors.finish_create(screen, job)
		"continue":
			LeagueSeasonDoors.finish_continue(screen, job)
		_:
			screen.refresh()


static func _failed(screen: LeagueScreen, kind: String, job: LeagueBusyJob) -> void:
	if kind == "create":
		screen.state.wizard["error"] = job.error if job.error != "" \
			else "The season could not be created."
		screen.mode = LeagueScreen.MODE_WIZARD
	screen.refresh()
