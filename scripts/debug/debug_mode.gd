class_name DebugMode
extends RefCounted


const FLAG := "--debug"
const PORT_FLAG := "--debug-port="
const FEATURE := "debug_mode"
const DEFAULT_PORT := 8765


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
