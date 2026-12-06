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
	clear_wizard(screen)
	if was != "":
		screen.refresh()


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
		count = int(screen.get("advance_days"))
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


static func clear_wizard(screen: Object) -> void:
	var state = screen.get("state") if screen != null else null
	if state != null and state.get("wizard") != null:
		var wizard: Dictionary = state.get("wizard")
		wizard["busy"] = ""
		wizard["busy_count"] = 0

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
