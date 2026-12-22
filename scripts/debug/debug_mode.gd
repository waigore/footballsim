class_name DebugMode
extends RefCounted


const FLAG := "--debug"
const PORT_FLAG := "--debug-port="
const FEATURE := "debug_mode"
const DEFAULT_PORT := 8765
const CAPTURE_ACTION := &"debug_capture"
const CAPTURE_KEY := KEY_F1


static func enabled(args: PackedStringArray = OS.get_cmdline_user_args(),
		feature: bool = OS.has_feature(FEATURE)) -> bool:
	return feature or args.has(FLAG)


static func port(args: PackedStringArray = OS.get_cmdline_user_args()) -> int:
	for a in args:
		if not a.begins_with(PORT_FLAG):
			continue
		var raw := a.substr(PORT_FLAG.length())
		if not raw.is_valid_int():
			return DEFAULT_PORT
		var value := int(raw)
		if value < 1 or value > 65535:
			return DEFAULT_PORT
		return value
	return DEFAULT_PORT


static func ensure_capture_action() -> void:
	if InputMap.has_action(CAPTURE_ACTION):
		return
	InputMap.add_action(CAPTURE_ACTION)
	var key := InputEventKey.new()
	key.keycode = CAPTURE_KEY
	InputMap.action_add_event(CAPTURE_ACTION, key)
