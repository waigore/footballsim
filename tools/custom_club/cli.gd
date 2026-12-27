extends SceneTree

const PREFIX := "CLUB_TOOL_JSON "
const Core = preload("res://tools/custom_club/core.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var outcome: Dictionary = Core.execute(args)
	var result: Variant = outcome.get("result", {})
	print(PREFIX + JSON.stringify(result))
	quit(int(outcome.get("exit", 1)))
