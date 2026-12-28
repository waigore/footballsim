extends GdToolsTest


const SCAN_ROOTS := ["res://scripts/ui", "res://ui"]
const BANNED_PATTERNS := [
	"\\b(click|tap)\\s+(a|an|the|on|to|here|elsewhere|anywhere|outside)\\b",
	"\\b(click|tap)\\s*/\\s*(tap|click)\\b",
	"\\b(click|tap)\\s+or\\s+(tap|click)\\b",
	"\\bpress\\s+(a|an|the|on|to|here|esc|enter|space|tab|backspace|up|down|left|right)\\b",
	"\\bpress\\s+(continue|skip|back|confirm|cancel|delete|start|open|close|save|apply|" \
		+ "add|remove|yes|no|retry)\\b",
	"\\bpress\\s+or\\s+esc\\b",
	"\\bpress\\s+and\\s+hold\\b",
	"\\bhold\\s+and\\s+drag\\b",
	"\\btap\\s+and\\s+hold\\b",
	"\\besc\\s+(closes|returns|cancels|to|or\\s+back)\\b",
	"\\bdrag\\s+(a|an|the|to|up|down|left|right)\\b",
	"\\bscroll\\s+(a|an|the|to|up|down|left|right|for|sideways)\\b",
	"\\bswipe\\s+(a|an|the|to|up|down|left|right)\\b",
	"\\b(hold|long-press)\\s+(a|an|the)\\s+(club|player|team|name|card|row|button)\\b",
	"\\b(hold|long-press)\\s+(a|an|the)\\s+(item|entry|result|value|control|link|label|" \
		+ "text|cell|panel|tile|chip|icon)\\b",
	"\\b(arrow|wasd|direction|keyboard)\\s+keys\\b",
	"\\buse\\s+the\\s+(arrow|w|a|s|d|esc|enter|space|tab|number|key)\\b",
	"\\btype\\s+(a|an|the)\\b",
	"\\boutside\\s+(press|click|tap)\\b",
]
const SAVE_LABEL := "\\bSAVE\\b\\s*·"
const ALLOWED := {
	"No teams yet — search above, or hold a team name anywhere.":
		"empty shortlist note explains how to fill the list",
	"No teams yet — search above, or long-press a team name anywhere.":
		"touch empty shortlist note explains how to fill the list",
	"No players yet — search above, star a player page, or hold a player name anywhere.":
		"empty player shortlist note explains how to fill the list",
	"No players yet — search above, star a player page, or long-press a player name anywhere.":
		"touch empty player shortlist note explains how to fill the list",
	"FILTER TEAMS (TYPE A CLUB)":
		"text field label explains what to type",
	"FILTER EMPLOYED MANAGERS (TYPE A NAME OR CLUB)":
		"text field label explains what to type",
	"Select a player to inspect or edit.":
		"empty player panel explains how to fill it",
	"HOLD A CLUB NAME TO FOLLOW IT":
		"the one allowed follow tip for club names",
	"HOLD A PLAYER NAME TO FOLLOW THEM":
		"the one allowed follow tip for player names",
	"HOLD A CLUB OR PLAYER NAME TO FOLLOW":
		"the one allowed follow tip for mixed pages",
	"HOLD A NAME TO FOLLOW":
		"the short follow tip",
	"LONG-PRESS A CLUB CARD TO FOLLOW":
		"touch follow tip on the fixture picker",
	"LONG-PRESS A CLUB TO FOLLOW":
		"short touch follow tip on the fixture picker",
	"HOLD A CLUB CARD TO FOLLOW":
		"mouse follow tip on the fixture picker",
	"HOLD A CLUB TO FOLLOW":
		"short mouse follow tip on the fixture picker",
}

var _banned_cache: Array = []
var _save_cache: RegEx = null


func _regexes(patterns: Array) -> Array:
	var out: Array = []
	for raw in patterns:
		var rx := RegEx.new()
		rx.compile("(?i)" + str(raw))
		out.append(rx)
	return out


func _patterns() -> void:
	if not _banned_cache.is_empty():
		return
	_banned_cache = _regexes(BANNED_PATTERNS)
	_save_cache = _regexes([SAVE_LABEL])[0] as RegEx


func _inner(literal: String) -> String:
	return literal.substr(1, literal.length() - 2)


func _literals(source: String) -> Array:
	var out: Array = []
	var rx := RegEx.new()
	rx.compile("\"(?:[^\"\\\\]|\\\\.)*\"")
	var found: Array = []
	for match_item in rx.search_all(source):
		var found_match: RegExMatch = match_item
		found.append({"start": found_match.get_start(), "end": found_match.get_end(),
			"text": found_match.get_string()})
	var i := 0
	while i < found.size():
		var finish: int = int((found[i] as Dictionary)["end"])
		var text := _inner(str((found[i] as Dictionary)["text"]))
		while i + 1 < found.size():
			var next_start: int = int((found[i + 1] as Dictionary)["start"])
			var gap := source.substr(finish, next_start - finish)
			if gap.replace("\\", "").strip_edges() != "+":
				break
			i += 1
			text += _inner(str((found[i] as Dictionary)["text"]))
			finish = int((found[i] as Dictionary)["end"])
		out.append(text)
		i += 1
	return out


func _scan(path: String, source: String) -> Array:
	var out: Array = []
	if path.get_file().begins_with("hud"):
		return out
	_patterns()
	for raw in _literals(source):
		var literal := str(raw)
		if ALLOWED.has(literal):
			continue
		var reason := ""
		for raw_rx in _banned_cache:
			var rx: RegEx = raw_rx
			if rx.search(literal) != null:
				reason = "banned instruction wording"
				break
		if reason == "" and _save_cache.search(literal) != null:
			reason = "SAVE date label"
		if reason != "":
			out.append("%s: %s (%s)" % [path, literal, reason])
	return out


func _collect(path: String, out: Array) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := path.path_join(name)
		if dir.current_is_dir():
			_collect(full, out)
		elif name.ends_with(".gd") and not name.begins_with("hud"):
			out.append(full)
		name = dir.get_next()
	dir.list_dir_end()


func _violations() -> Array:
	var out: Array = []
	var files: Array = []
	for root in SCAN_ROOTS:
		_collect(str(root), files)
	for raw in files:
		var path := str(raw)
		out.append_array(_scan(path, FileAccess.get_file_as_string(path)))
	return out


func test_no_non_match_screen_has_banned_instruction_wording() -> void:
	var found := _violations()
	assert_true(found.is_empty(),
		"non-match screens show banned wording:\n%s" % "\n".join(PackedStringArray(found)))


func test_a_planted_click_a_row_line_fails_the_wording_check() -> void:
	var found := _scan("res://scripts/ui/planted.gd",
		"var hint := \"CLICK A ROW TO OPEN\"\n")
	assert_false(found.is_empty(), "a planted CLICK A ROW TO OPEN line passed")


func test_a_planted_save_date_label_fails_the_wording_check() -> void:
	var found := _scan("res://scripts/ui/planted.gd",
		"var status := \"SAVE · 12/JUL/2026\"\n")
	assert_false(found.is_empty(), "a planted SAVE date label passed")


func test_match_hud_text_is_not_scanned() -> void:
	var found := _scan("res://scripts/ui/hud_planted.gd",
		"var hint := \"CLICK A ROW TO OPEN\"\n")
	assert_true(found.is_empty(), "a match HUD file was scanned")


func test_allowed_lines_pass_and_every_reason_is_written() -> void:
	for raw in ALLOWED:
		var line := str(raw)
		assert_false(str(ALLOWED[raw]).strip_edges().is_empty(),
			"an allowed line has no reason: %s" % line)
		var found := _scan("res://scripts/ui/planted.gd",
			"var allowed := \"%s\"\n" % line)
		assert_true(found.is_empty(), "an allowed line failed the check: %s" % line)
