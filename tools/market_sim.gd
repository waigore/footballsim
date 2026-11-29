extends SceneTree

## Market sandbox CLI: one verb per subsystem, one headless command.
##   godot --headless --path . --script res://tools/market_sim.gd -- windows --date 2026-08-01
## The CLI holds no rule: it parses flags, calls MarketSandbox and prints the
## verb's dictionary. `--json` prints one object and nothing else.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var verb := "season"
	var options := {}
	var i := 0
	if not args.is_empty() and not str(args[0]).begins_with("--"):
		verb = str(args[0])
		i = 1
	while i < args.size():
		var flag := str(args[i])
		if flag.begins_with("--"):
			var key := flag.substr(2)
			var value := "1"
			if i + 1 < args.size() and not str(args[i + 1]).begins_with("--"):
				value = str(args[i + 1])
				i += 1
			options[key] = value
		i += 1
	if not MarketSandbox.has_verb(verb):
		print("market_sim: unknown verb '%s' (verbs: %s)" % [verb, ", ".join(MarketSandbox.verbs())])
		quit(2)
		return
	var json := _flag(options, "json")
	MarketSandbox.set_quiet(json)
	MarketSandbox.begin(options)
	var isolate := MarketSandbox.isolated(verb)
	options["verb"] = verb
	var result: Dictionary = MarketSandbox.run(verb, options)
	MarketSandbox.set_quiet(false)
	var payload := result.duplicate(true)
	payload["verb"] = verb
	payload["isolated"] = isolate
	payload["loaded"] = MarketSandbox.loaded_modules(verb)
	if options.has("inject"):
		payload["injected"] = str(options.get("inject", ""))
	print(JSON.stringify(payload) if json else _summary(verb, result, isolate))
	if not _flag(options, "keep"):
		MarketSandbox.clean(options)
	quit(0 if _passed(result, isolate, options) else 1)


func _passed(result: Dictionary, isolate: bool, options: Dictionary) -> bool:
	if not isolate:
		return false
	if MarketSandbox.is_failure_inject(str(options.get("inject", ""))):
		return false
	return bool(result.get("ok", false))


func _summary(verb: String, result: Dictionary, isolate: bool) -> String:
	var line := "market_sim %s: ok=%s isolated=%s" % [verb,
		str(bool(result.get("ok", false))), str(isolate)]
	if not isolate:
		line += " (allowlist drift: %s)" % ", ".join(MarketSandbox.allowlist(verb))
	return line + "\n" + JSON.stringify(result)


func _flag(options: Dictionary, key: String) -> bool:
	return str(options.get(key, "")).to_lower() in ["1", "true", "yes"]
