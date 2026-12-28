class_name ColourPickerActions
extends RefCounted

const DEFAULT_HEX := "#c8102e"
const SWATCHES := ["#c8102e", "#e03a3e", "#f47a20", "#fdb913", "#f2d24b", "#00a650",
	"#1f7a4c", "#6cabdd", "#1d428a", "#003399", "#5a2d82", "#7a263a", "#ffffff",
	"#d9d9d6", "#141a1f", "#8b4513"]


static func normal_hex(text: String) -> String:
	var raw := text.strip_edges().to_lower()
	if raw.begins_with("#"):
		raw = raw.substr(1)
	if raw.length() != 6:
		return ""
	for ch in raw:
		if not "0123456789abcdef".contains(ch):
			return ""
	return "#" + raw


static func _value_hex(draft: CustomClubDraft, target: String) -> String:
	var value := normal_hex(draft.text_of(target))
	return value if value != "" else DEFAULT_HEX


static func action(draft: CustomClubDraft, arg: String) -> bool:
	var parts := arg.split(":")
	if parts.is_empty():
		return false
	var verb := str(parts[0])
	if verb == "toggle" and parts.size() >= 2:
		var target := ":".join(parts.slice(1))
		if draft.colour_open == target:
			close(draft)
		else:
			draft.colour_open = target
			draft.colour_hex_path = ""
			draft.colour_hex_text = ""
			draft.colour_hex_fresh = false
			draft.colour_hue = Color.from_string(_value_hex(draft, target),
				Color(DEFAULT_HEX)).h
			draft.focus = ""
		return true
	if verb == "done" and parts.size() >= 2:
		close(draft)
		return true
	if verb == "swatch" and parts.size() >= 3:
		var target := ":".join(parts.slice(1, parts.size() - 1))
		var index := str(parts[parts.size() - 1])
		if not index.is_valid_int() or int(index) < 0 or int(index) >= SWATCHES.size():
			return false
		var chip := str(SWATCHES[int(index)])
		draft.write(target, chip)
		draft.colour_hue = Color.from_string(chip, Color(DEFAULT_HEX)).h
		draft.colour_hex_path = ""
		draft.colour_hex_text = ""
		return true
	if verb == "hex" and parts.size() >= 2:
		var target := ":".join(parts.slice(1))
		if draft.colour_hex_path == target:
			draft.colour_hex_path = ""
			draft.colour_hex_text = ""
		else:
			draft.colour_hex_path = target
			draft.colour_hex_text = _value_hex(draft, target)
			draft.colour_hex_fresh = true
			draft.focus = ""
		return true
	return false


static func close(draft: CustomClubDraft) -> void:
	draft.colour_open = ""
	draft.colour_hex_path = ""
	draft.colour_hex_text = ""
	draft.colour_hex_fresh = false


static func apply_hex(draft: CustomClubDraft, text: String) -> bool:
	var target := draft.colour_hex_path
	if target == "":
		return false
	var chip := normal_hex(text)
	if chip == "":
		return false
	draft.write(target, chip)
	var parsed := Color.from_string(chip, Color(DEFAULT_HEX))
	if parsed.s > 0.0 and parsed.v > 0.0:
		draft.colour_hue = parsed.h
	return true
