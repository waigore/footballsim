class_name MarketGodConfirm
extends RefCounted


var verb := ""
var rest := ""
var title := ""
var body := ""
var ok := ""

var _flow := ConfirmFlow.new()


func bind(sheet: ConfirmSheet, host: Control) -> void:
	_flow.bind(sheet, host, _answer, _cancel)


func is_open() -> bool:
	return verb != ""


func ask(next_verb: String, next_rest: String, next_title: String, next_body: String,
		next_ok: String) -> void:
	verb = next_verb
	rest = next_rest
	title = next_title
	body = next_body
	ok = next_ok
	_flow.paint(title, body, ok)


func clear() -> void:
	verb = ""
	rest = ""
	title = ""
	body = ""
	ok = ""
	_flow.close()


func hit(p: Vector2) -> String:
	return _flow.hit(p, "market_yes", "market_no")


func answer(screen: Object) -> void:
	var target := verb
	var tail := rest
	clear()
	if target != "":
		LeagueMarketDoors.god(screen, "%s:%s" % [target, tail])
	elif screen != null:
		screen.refresh()


func cancel(screen: Object) -> void:
	clear()
	if screen != null:
		screen.refresh()


func sync() -> void:
	_flow.resync(is_open(), title, body, ok)


func _answer() -> void:
	answer(_flow.host())


func _cancel() -> void:
	cancel(_flow.host())
