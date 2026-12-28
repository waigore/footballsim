class_name LeagueBusy
extends RefCounted


const CREATE := "create"
const CONTINUE := "continue"
const BACK := "back"
const ADVANCE := "advance_date"


static func gated(id: String) -> bool:
	return id == CREATE or id == CONTINUE or id == BACK or id == ADVANCE


static func busy(screen: Object) -> bool:
	if screen == null:
		return false
	return screen.get("busy") == true


static func claim(screen: Object, id: String) -> bool:
	if screen == null or not gated(id) or busy(screen):
		return false
	screen.set("busy", true)
	screen.set("busy_hold", 1)
	screen.set("busy_door", id)
	screen.set("busy_work", Callable())
	screen.set("busy_job", null)
	screen.set("busy_done", 0)
	screen.set("busy_total", 0)
	screen.set("busy_painted", -1)
	screen.set("busy_clock", 0.0)
	screen.set("busy_stop", false)
	if id == CONTINUE and screen.get("season") != null:
		var season = screen.get("season")
		if season.get("save") != null and LeagueInterest.active(season.get("save")):
			screen.set_meta("busy_stop_ok", true)
	return true


static func release(screen: Object) -> void:
	if not busy(screen):
		return
	var was := str(screen.get("busy_door"))
	screen.set("busy", false)
	screen.set("busy_hold", 0)
	screen.set("busy_door", "")
	screen.set("busy_work", Callable())
	screen.set("busy_job", null)
	screen.set("busy_done", 0)
	screen.set("busy_total", 0)
	screen.set("busy_painted", 0)
	screen.set("busy_stop", false)
	screen.set_meta("busy_stop_ok", false)
	clear_wizard(screen)
	if was != "":
		screen.refresh()


static func can_stop(screen: Object) -> bool:
	if not busy(screen) or bool(screen.get("busy_stop")):
		return false
	var door := str(screen.get("busy_door"))
	return door == ADVANCE or (door == CONTINUE and bool(screen.get_meta("busy_stop_ok", false)))


static func stop(screen: Object) -> bool:
	if not can_stop(screen):
		return false
	screen.set("busy_stop", true)
	var job = screen.get("busy_job")
	if job is LeagueBusyJob:
		(job as LeagueBusyJob).request_stop()
	screen.refresh()
	return true


static func advance_state(screen: Object) -> Dictionary:
	var target := ""
	var state = screen.get("state") if screen != null else null
	if state is LeagueUiState:
		target = str((state as LeagueUiState).advance_target)
	elif state is Dictionary:
		target = str((state as Dictionary).get("advance_target", ""))
	var current := ""
	var season = screen.get("season") if screen != null else null
	if season != null:
		var save = season.get("save")
		if save != null:
			current = str(save.current_date())
	var running := busy(screen) and str(screen.get("busy_door")) == ADVANCE
	var stopping := running and bool(screen.get("busy_stop"))
	var remaining := 0
	if target != "" and current != "":
		remaining = maxi(FixtureCalendar.days_from(target) - FixtureCalendar.days_from(current), 0)
	return {"running": running, "stopping": stopping,
		"current": FixtureCalendar.day_label(current), "remaining": remaining}


static func advance_label(adv: Dictionary) -> String:
	if bool(adv.get("stopping", false)):
		return "%s STOPPING" % ChromeRhythm.PENDING
	return "STOP · %d" % int(adv.get("remaining", 0))


static func stop_hit(screen: Object, p: Vector2) -> String:
	if not can_stop(screen):
		return ""
	var door := str(screen.get("busy_door"))
	var doors = screen.get("buttons")
	if not (doors is Array):
		return ""
	for item in doors:
		if str((item as Dictionary).get("id", "")) == door \
				and (item.get("rect") as Rect2).has_point(p):
			return ADVANCE if door == CONTINUE else door
	return ""


static func auto_label(screen: Object) -> String:
	if bool(screen.get("busy_stop")):
		return "%s STOPPING" % ChromeRhythm.PENDING
	var date := ""
	var season = screen.get("season") if screen != null else null
	if season != null and season.get("save") != null:
		date = str(season.get("save").current_date())
	return "STOP · %s" % FixtureCalendar.day_label(date)


static func loading(id: String, count: int = -1) -> String:
	var mark: String = ChromeRhythm.PENDING
	var text := "%s WAITING" % mark
	match id:
		CREATE:
			text = "%s CREATING" % mark
		CONTINUE:
			text = "%s CONTINUING" % mark
		ADVANCE:
			text = "%s ADVANCING" % mark
		BACK:
			text = "%s WAITING" % mark
	if count >= 0:
		text += " %d" % count
	return text


static func mark(screen: Object, items: Array) -> void:
	if screen == null or not busy(screen):
		return
	var door := str(screen.get("busy_door"))
	if door == "":
		return
	var count := int(screen.get("busy_done")) if screen.get("busy_job") != null else -1
	if door == ADVANCE:
		var adv := advance_state(screen)
		for item in items:
			if str(item.get("id", "")) == door:
				item["label"] = advance_label(adv)
				item["disabled"] = bool(adv.get("stopping", false))
			elif str(item.get("id", "")) == BACK:
				item["disabled"] = true
		return
	if door == CONTINUE and bool(screen.get_meta("busy_stop_ok", false)):
		for item in items:
			if str(item.get("id", "")) == door:
				item["label"] = auto_label(screen)
				item["disabled"] = bool(screen.get("busy_stop"))
			elif str(item.get("id", "")) == BACK:
				item["disabled"] = true
		return
	var text := loading(door, count)
	for item in items:
		if str(item.get("id", "")) != door:
			continue
		item["label"] = text
		item["disabled"] = true
	if door == CREATE:
		var state = screen.get("state")
		if state != null and state.get("wizard") != null:
			var wizard: Dictionary = state.get("wizard")
			wizard["busy"] = CREATE
			wizard["busy_count"] = maxi(count, 0)
			wizard["busy_step"] = step_label(screen)


static func step_label(screen: Object) -> String:
	var job = screen.get("busy_job") if screen != null else null
	if job is LeagueBusyJob:
		return str((job as LeagueBusyJob).label)
	return ""


static func clear_wizard(screen: Object) -> void:
	var state = screen.get("state") if screen != null else null
	if state != null and state.get("wizard") != null:
		var wizard: Dictionary = state.get("wizard")
		wizard["busy"] = ""
		wizard["busy_count"] = 0
		wizard["busy_step"] = ""

static func next(screen: Object, id: String, work: Callable) -> bool:
	if not claim(screen, id):
		return false
	screen.set("busy_work", work)
	screen.refresh()
	return true


static func hold(screen: Object, id: String, work: Callable) -> bool:
	if not claim(screen, id):
		return false
	work.call()
	release(screen)
	return true


static func tick(screen: Object, delta: float = 0.0) -> void:
	if not busy(screen):
		return
	var job = screen.get("busy_job")
	if job is LeagueBusyJob:
		_pump(screen, job as LeagueBusyJob, delta)
		return
	var work = screen.get("busy_work")
	if not (work is Callable) or (work as Callable).is_null():
		return
	screen.set("busy_work", Callable())
	var started: Variant = (work as Callable).call()
	if started is LeagueBusyJob:
		if bool(screen.get("busy_stop")):
			(started as LeagueBusyJob).request_stop()
		screen.set("busy_job", started)
		_pump(screen, started as LeagueBusyJob, delta)
		return
	release(screen)


static func run_to_end(screen: Object) -> void:
	var job = screen.get("busy_job")
	if job is LeagueBusyJob:
		(job as LeagueBusyJob).run_to_end()
		_finish(screen, job as LeagueBusyJob)
		return
	if not busy(screen):
		return
	var work = screen.get("busy_work")
	if not (work is Callable) or (work as Callable).is_null():
		return
	screen.set("busy_work", Callable())
	var started: Variant = (work as Callable).call()
	if started is LeagueBusyJob:
		if bool(screen.get("busy_stop")):
			(started as LeagueBusyJob).request_stop()
		(started as LeagueBusyJob).run_to_end()
		_finish(screen, started as LeagueBusyJob)
		return
	release(screen)


static func _pump(screen: Object, job: LeagueBusyJob, delta: float) -> void:
	if not job.finished():
		job.step(LeagueBusyJob.BUDGET_USEC)
	screen.set("busy_done", job.done)
	screen.set("busy_total", job.total)
	if job.finished():
		_finish(screen, job)
		return
	_progress(screen, delta)


static func _progress(screen: Object, delta: float) -> void:
	var done := int(screen.get("busy_done"))
	if done == int(screen.get("busy_painted")):
		return
	screen.set("busy_clock", float(screen.get("busy_clock")) + delta)
	if int(screen.get("busy_painted")) >= 0 \
			and float(screen.get("busy_clock")) < float(LeagueBusyJob.REPAINT_MS) / 1000.0:
		return
	screen.set("busy_clock", 0.0)
	screen.set("busy_painted", done)
	screen.refresh()


static func _finish(screen: Object, job: LeagueBusyJob) -> void:
	var finish = screen.get("busy_finish")
	screen.set("busy_job", null)
	screen.set("busy_finish", Callable())
	release(screen)
	if job.failed:
		screen.set("busy_error", job.error)
	if finish is Callable and not (finish as Callable).is_null():
		(finish as Callable).call(job)
	screen.refresh()
