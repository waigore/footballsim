class_name LeagueBusyJob
extends RefCounted


const BUDGET_USEC := 12000

const REPAINT_MS := 250

var steps: Array = []
var done := 0
var total := 0
var failed := false
var error := ""
var label := ""
var result: Variant = null
var stop_requested := false


func _init(list: Array = []) -> void:
	for step_callable in list:
		push(step_callable)


func push(step_callable: Callable) -> void:
	steps.append(step_callable)
	total = steps.size()


func finished() -> bool:
	return failed or done >= total


func request_stop() -> void:
	stop_requested = true


func step(budget_usec: int = BUDGET_USEC) -> bool:
	if finished():
		return true
	var spent := 0
	while done < total:
		var started := Time.get_ticks_usec()
		var out: Variant = steps[done].call()
		spent += Time.get_ticks_usec() - started
		var again := false
		if out is Dictionary:
			var row := out as Dictionary
			if row.has("result"):
				result = row["result"]
			if not bool(row.get("ok", true)):
				failed = true
				error = str(row.get("error", "the step failed"))
				return true
			again = bool(row.get("again", false))
		if not again:
			done += 1
		if budget_usec >= 0 and spent >= budget_usec and done < total:
			return false
	return true


func run_to_end() -> Variant:
	while not step(-1):
		pass
	return result
