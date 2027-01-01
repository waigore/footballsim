class_name MarketGodConfirm
extends RefCounted

const ACTION_AUTHORITY := {
	"god:block:": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.block"], "god_coupled": false},
	"god:blockwar:": {"category": "god", "scope": "world", "sim_entry": ["MarketWars.block"], "god_coupled": false},
	"god:exercise:": {"category": "manager", "scope": "loan_loanee", "sim_entry": ["MarketLoans.exercise_option"], "god_coupled": false},
	"god:force:": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.force"], "god_coupled": false},
	"god:forceback:": {"category": "god", "scope": "world", "sim_entry": ["MarketLoanBack.force"], "god_coupled": false},
	"god:forcewar:": {"category": "god", "scope": "world", "sim_entry": ["MarketWars.force"], "god_coupled": false},
	"god:recall:": {"category": "manager", "scope": "loan_parent", "sim_entry": ["MarketLoans.recall"], "god_coupled": true},
	"god:rewrite:": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.rewrite"], "god_coupled": false},
	"market_no": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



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
