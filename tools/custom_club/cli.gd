extends SceneTree

const Core = preload("res://tools/custom_club/core.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var verb := ""
	var options := {}
	var i := 0
	while i < args.size():
		var arg := str(args[i])
		if arg.begins_with("--"):
			var body := arg.substr(2)
			var key := body
			var value := "1"
			var split := body.find("=")
			if split >= 0:
				key = body.substr(0, split)
				value = body.substr(split + 1)
			elif i + 1 < args.size() and not str(args[i + 1]).begins_with("--"):
				value = str(args[i + 1])
				i += 1
			if options.has(key):
				var held: Variant = options[key]
				if held is Array:
					(held as Array).append(value)
				else:
					options[key] = [held, value]
			else:
				options[key] = value
		elif verb == "":
			verb = arg
		i += 1
	var result: Dictionary = Core.run(verb, options)
	var text := JSON.stringify(result)
	var output_path := OS.get_environment("CUSTOM_CLUB_CLI_OUT")
	if output_path != "":
		var out := FileAccess.open(output_path, FileAccess.WRITE)
		if out != null:
			out.store_string(text + "\n")
			out.close()
	else:
		print(text)
	quit(0 if bool(result.get("ok", false)) else 1)
