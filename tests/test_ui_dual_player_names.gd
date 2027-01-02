extends GdToolsTest


const EXAMPLE := "res://data/custom_club_example.json"
const LONG_FULL := "Maximiliano Alexander Fernández de la Cruz González Romero III"
const SEARCH_LONG := "Bukayo Ayoyinka Temidayo Saka"

var example: Dictionary = {}


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))


func after_each() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func _draft_squad() -> CustomClubDraft:
	var draft := CustomClubDraft.new(example.duplicate(true), false)
	CustomClubActions.apply(draft, [], "step:4")
	CustomClubActions.apply(draft, [], "player:0")
	return draft


func _row(rows: Array, label: String) -> Dictionary:
	for raw in rows:
		if str((raw as Dictionary).get("label", "")) == label:
			return raw
	return {}


func test_step5_shows_full_and_display_name_with_single_name_lock() -> void:
	var draft := _draft_squad()
	assert_eq(draft.read("players/0/full_name"), draft.read("players/0/name"),
		"a legacy player without full_name did not fall back to the display name")
	assert_false((draft.club["players"][0] as Dictionary).has("full_name"),
		"reading a legacy full name mutated the player")
	var rows := CustomClubPlayerInspector.rows(draft, true)
	var full := _row(rows, "Full Name")
	var display := _row(rows, "Display Name")
	assert_eq(str(full.get("path", "")), "players/0/full_name", "Full Name path wrong")
	assert_eq(str(display.get("path", "")), "players/0/name", "Display Name path wrong")
	assert_eq(str((full.get("lock", {}) as Dictionary).get("id", "")), "act:lock:name",
		"the Name padlock is not on Full Name")
	assert_false((display as Dictionary).has("lock"), "Display Name kept a second padlock")
	assert_true(bool(display.get("lock_reserve", false)), "Display Name lost its lock reserve")
	assert_eq(rows.find(full) + 1, rows.find(display), "Display Name is not below Full Name")
	var locks := 0
	for raw in rows:
		if raw.has("lock") and str((raw["lock"] as Dictionary).get("id", "")) == "act:lock:name":
			locks += 1
	assert_eq(locks, 1, "the inspector shows more than one Name padlock")


func test_step5_caps_full_name_at_64_and_display_name_at_32() -> void:
	assert_eq(CustomClubDraft.max_length_for("players/0/full_name"), 64, "full name cap wrong")
	assert_eq(CustomClubDraft.max_length_for("players/0/name"), 32, "display name cap wrong")
	var draft := _draft_squad()
	draft.write("players/0/full_name", "")
	draft.focus = "players/0/full_name"
	assert_true(draft.type_text("A".repeat(64)), "the 64-character full name was refused")
	assert_eq(str(draft.read("players/0/full_name")).length(), 64, "full name did not fill 64")
	assert_false(draft.type_text("B"), "the 65th full-name character was accepted")
	draft.focus = ""
	draft.write("players/0/name", "")
	draft.focus = "players/0/name"
	assert_true(draft.type_text("C".repeat(32)), "the 32-character display name was refused")
	assert_eq(str(draft.read("players/0/name")).length(), 32, "display name did not fill 32")
	assert_false(draft.type_text("D"), "the 33rd display-name character was accepted")


func test_step5_auto_sync_override_and_blur_rederive() -> void:
	var draft := _draft_squad()
	draft.write("players/0/nationality", "ESP")
	draft.write("players/0/full_name", "")
	draft.focus = "players/0/full_name"
	assert_true(draft.type_text("Pedro González López"), "typing the full name failed")
	assert_eq(str(draft.read("players/0/name")), "P. González", "Full Name did not auto-sync")
	assert_false(draft.display_name_custom, "auto-sync marked the display name custom")
	draft.focus = "players/0/name"
	for i in range(str(draft.read("players/0/name")).length()):
		draft.backspace()
	assert_eq(str(draft.read("players/0/name")), "",
		"clearing the display name refilled while focused")
	assert_false(draft.display_name_custom, "clearing the display name kept it custom")
	draft.focus = "players/0/full_name"
	assert_eq(str(draft.read("players/0/name")), "P. González",
		"Display Name did not re-derive on blur")
	draft.focus = "players/0/name"
	for i in range(str(draft.read("players/0/name")).length()):
		draft.backspace()
	draft.type_text("Pedri")
	assert_true(draft.display_name_custom, "typing a nickname did not mark it custom")
	assert_eq(str(draft.read("players/0/name")), "Pedri", "the nickname did not stick")
	draft.focus = "players/0/full_name"
	draft.type_text(" Jr")
	assert_eq(str(draft.read("players/0/name")), "Pedri",
		"editing Full Name overwrote a custom nickname")
	draft.focus = "players/0/name"
	for i in range(str(draft.read("players/0/name")).length()):
		draft.backspace()
	assert_eq(str(draft.read("players/0/name")), "", "clearing Display Name refilled early")
	draft.focus = "players/0/full_name"
	assert_eq(str(draft.read("players/0/name")), "P. González",
		"the cleared Display Name did not re-derive when focus left it")
	draft.focus = "players/0/full_name"
	while str(draft.read("players/0/full_name")) != "":
		draft.backspace()
	assert_eq(str(draft.read("players/0/name")), "",
		"clearing Full Name did not clear Display Name")
	draft.write("players/0/nationality", "BRA")
	draft.write("players/0/full_name", "Pedro Almeida da Silva")
	draft.write("players/0/name", "P. da Silva")
	assert_eq(str(draft.read("players/0/name")), "P. da Silva",
		"changing Nation overwrote the player name")
	draft.write("players/0/full_name", "")
	draft.focus = "players/0/full_name"
	assert_true(draft.type_text("Pedro Almeida da Silva"), "typing the lusophone name failed")
	assert_eq(str(draft.read("players/0/name")), "P. da Silva",
		"lusophone display-name rule missed the final surname")


func test_step5_transient_custom_flag_resets_and_never_leaks() -> void:
	var draft := _draft_squad()
	draft.display_name_custom = true
	CustomClubActions.apply(draft, [], "act:lock:name")
	assert_true(draft.display_name_custom, "toggling the Name lock reset the custom flag")
	CustomClubActions.apply(draft, [], "act:subs")
	assert_true(draft.display_name_custom, "toggling Edit sub-stats reset the custom flag")
	CustomClubActions.apply(draft, [], "act:lock:age")
	assert_true(draft.display_name_custom, "toggling another lock reset the custom flag")
	draft.display_name_custom = true
	CustomClubActions.apply(draft, [], "player:1")
	assert_false(draft.display_name_custom, "switching players kept the custom flag")
	CustomClubActions.apply(draft, [], "player:0")
	draft.display_name_custom = true
	CustomClubActions.apply(draft, [], "act:randomize")
	assert_false(draft.display_name_custom, "an unlocked RANDOMIZE kept the custom flag")
	draft.display_name_custom = true
	CustomClubActions.apply(draft, [], "act:lock:name")
	draft.display_name_custom = true
	CustomClubActions.apply(draft, [], "act:randomize")
	assert_true(draft.display_name_custom, "a locked RANDOMIZE reset the custom flag")
	draft.display_name_custom = true
	CustomClubActions.apply(draft, [], "act:randomize_subs")
	assert_true(draft.display_name_custom, "RANDOMIZE SUB-STATS reset the custom flag")
	draft.display_name_custom = true
	CustomClubActions.apply(draft, [], "act:close")
	assert_false(draft.display_name_custom, "closing the inspector kept the custom flag")
	CustomClubActions.apply(draft, [], "player:0")
	draft.display_name_custom = true
	CustomClubActions.go(draft, 3)
	assert_false(draft.display_name_custom, "leaving Step 5 kept the custom flag")
	CustomClubActions.go(draft, 4)
	CustomClubActions.apply(draft, [], "player:0")
	draft.display_name_custom = true
	draft.add_player()
	assert_false(draft.display_name_custom, "ADD PLAYER kept the custom flag")
	draft.remove_player(draft.player)
	assert_false(draft.display_name_custom, "REMOVE PLAYER kept the custom flag")
	CustomClubActions.apply(draft, [], "player:0")
	draft.display_name_custom = true
	CustomClubActions.apply(draft, [], "act:regen")
	assert_false(draft.display_name_custom, "REGENERATE kept the custom flag")
	var serialized := JSON.stringify(draft.club)
	assert_false(serialized.contains("display_name_custom"), "the transient flag entered the club")
	assert_false(CustomClubSchema.fingerprint(draft.club).contains("display_name_custom"),
		"the transient flag entered the fingerprint")


func test_step5_focused_long_field_keeps_its_tail_and_caret() -> void:
	var draft := _draft_squad()
	draft.write("players/0/full_name", LONG_FULL)
	draft.focus = "players/0/full_name"
	var form := CustomClubForm.new()
	add_child(form)
	form.size = Vector2(300, 600)
	form.show_rows([CustomWizardRows.text(draft, "players/0/full_name", "Full Name")])
	form.settle()
	var holder := form._holders[0] as Control
	var value := holder.get_node("Field").get_node("Value") as Label
	assert_true(value.text.ends_with("▏"), "the focused field lost its caret")
	assert_true(value.text.begins_with("…"), "the overlong focused value did not trim its head")
	var shown := value.text.trim_suffix("▏").trim_prefix("…")
	assert_true(LONG_FULL.ends_with(shown), "the focused field dropped the tail of the full name")
	var font := value.get_theme_font("font")
	var px := value.get_theme_font_size("font_size")
	assert_lte(font.get_string_size(value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
		(holder.get_node("Field") as Control).size.x + 0.5,
		"the fitted focused value overflows its field")
	draft.focus = ""
	form.show_rows([CustomWizardRows.text(draft, "players/0/full_name", "Full Name")])
	form.settle()
	holder = form._holders[0] as Control
	value = holder.get_node("Field").get_node("Value") as Label
	assert_eq(value.text, LONG_FULL, "the unfocused field lost its value")
	assert_false(value.text.contains("▏"), "the unfocused field kept the caret")
	assert_eq(value.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS,
		"the unfocused field lost its ellipsis overrun")
	form.queue_free()


func test_step5_name_rows_share_edges_on_desktop_and_phone() -> void:
	var draft := _draft_squad()
	for width in [536.0, 300.0]:
		var form := CustomClubForm.new()
		add_child(form)
		form.size = Vector2(width, 700)
		form.show_rows(CustomClubPlayerInspector.rows(draft, width >= 420.0))
		form.settle()
		var holders := {}
		for i in range(form.rows.size()):
			var row: Dictionary = form.rows[i]
			var label := str(row.get("label", ""))
			if label in ["Full Name", "Display Name", "Shirt"]:
				holders[label] = form._holders[i] as Control
		var full_holder := holders["Full Name"] as Control
		var display_holder := holders["Display Name"] as Control
		var shirt_holder := holders["Shirt"] as Control
		assert_not_null(full_holder.get_node_or_null("Lock"), "Full Name lost its padlock")
		assert_null(display_holder.get_node_or_null("Lock"), "Display Name regained a padlock")
		var full_field := full_holder.get_node("Field") as Control
		var display_field := display_holder.get_node("Field") as Control
		var shirt_left := shirt_holder.get_node("Less") as Control
		var shirt_right := shirt_holder.get_node("More") as Control
		assert_almost_eq(full_field.position.x, display_field.position.x, 0.5,
			"Display Name left edge missed Full Name at %.0f" % width)
		assert_almost_eq(full_field.position.x + full_field.size.x,
			display_field.position.x + display_field.size.x, 0.5,
			"Display Name right edge missed Full Name at %.0f" % width)
		assert_almost_eq(full_field.position.x, shirt_left.position.x, 0.5,
			"Full Name missed the Shirt left edge at %.0f" % width)
		assert_almost_eq(full_field.position.x + full_field.size.x,
			shirt_right.position.x + shirt_right.size.x, 0.5,
			"Full Name missed the Shirt right edge at %.0f" % width)
		assert_almost_eq((full_holder.get_node("Label") as Control).size.x,
			(display_holder.get_node("Label") as Control).size.x, 0.5,
			"the name labels do not share a column at %.0f" % width)
		form.queue_free()


func test_player_encyclopedia_header_grows_for_full_name_at_densities() -> void:
	for density in [1.0, 2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		for vp in [Vector2(1600, 900), Vector2(520, 900)]:
			var base := WikiHeader.metrics(vp, false, false, false, true)
			var full := WikiHeader.metrics(vp, false, false, false, true, SEARCH_LONG)
			assert_gt(float(full["head"]), float(base["head"]),
				"desktop header did not grow at density %s" % density)
			assert_gt(float(full["sub_top"]), float(base["sub_top"]),
				"the meta subtitle did not shift below the full name at %s" % density)
			assert_gte(float(full["full_h"]), float(base["full_h"]) + 1.0,
				"the full-name block has no height at density %s" % density)
			var plain_body := WikiHeader.body_rect(vp, false, false, false, 40.0, true, true)
			var full_body := WikiHeader.body_rect(vp, false, false, false, 40.0, true, true,
				SEARCH_LONG)
			assert_almost_eq(full_body.position.y - plain_body.position.y,
				float(full["head"]) - float(base["head"]), 0.01,
				"the body top did not follow the header at density %s" % density)
			assert_gte(full_body.position.y, float(full["head"]) + 40.0 - 0.01,
				"the desktop tabs overlap the full name at density %s" % density)
		var compact_base := WikiHeader.metrics(Vector2(411, 914), true, true, false, true)
		var compact_full := WikiHeader.metrics(Vector2(411, 914), true, true, false, true,
			SEARCH_LONG)
		assert_eq(float(compact_full["head"]), float(compact_base["head"]),
			"the compact phone header grew for a full name at density %s" % density)
	var wrapped := WikiHeader.metrics(Vector2(480, 900), false, false, false, true, LONG_FULL)
	var single := WikiHeader.metrics(Vector2(480, 900), false, false, false, true, "S. A")
	assert_gte(int(wrapped["full_lines"]), 2, "the wrapped full name did not take two lines")
	assert_gte(float(wrapped["full_h"]), float(single["full_h"]) + 1.0,
		"the second wrapped line added no header height")


func test_player_encyclopedia_compact_card_dedups_and_wraps() -> void:
	var p := {"name": "B. Saka", "full_name": "Bukayo Ayoyinka Temidayo Saka",
		"pos": "RW", "role": "RW", "number": 7, "age": 24, "nationality": "England",
		"ovr": 88, "height": 178, "club_id": "ARS", "squad": "starter"}
	var club := {"name": "Arsenal", "abbr": "ARS"}
	var frame := WikiPlayer._frame(p, "p1", club, "SIMPLIFIED")
	assert_eq(str(frame["full_name"]), "Bukayo Ayoyinka Temidayo Saka",
		"the frame dropped the authentic full name")
	var same := {"name": "Pedri", "full_name": "pedri", "pos": "CM", "role": "CM",
		"number": 8, "age": 24, "nationality": "Spain", "ovr": 88, "height": 174,
		"club_id": "BAR", "squad": "starter"}
	var same_frame := WikiPlayer._frame(same, "p2", club, "SIMPLIFIED")
	assert_eq(str(same_frame["full_name"]), "",
		"a mononym kept a duplicate full name")
	WikiPlayer._summary(same_frame, same, "p2")
	for raw in same_frame["blocks"]:
		var items: Array = (raw as Dictionary).get("items", [])
		if not items.is_empty():
			assert_ne(str((items[0] as Array)[0]), "FULL NAME",
				"a mononym still added a FULL NAME card")
	WikiPlayer._summary(frame, p, "p1")
	var card := {}
	for raw in frame["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "kv" and not block.get("items", []).is_empty() \
				and str((block["items"][0] as Array)[0]) == "FULL NAME":
			card = block
	assert_false(card.is_empty(), "the compact FULL NAME card is missing")
	assert_true(bool(card.get("compact_only", false)), "the card is not compact-only")
	assert_true(bool(card.get("wrap", false)), "the card does not wrap")
	assert_eq(int(card.get("cols", 0)), 1, "the card is not single-column")
	assert_true(bool(card.get("card", false)), "the card lost its card plate")
	for density in [1.0, 2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var blocks: Array = [card]
		var compact := WikiBodyLayout.build(blocks, 360.0, true, true)
		var phone := WikiBodyLayout.build(blocks, 411.0, true, true)
		var desktop := WikiBodyLayout.build(blocks, 1200.0, false, false)
		var lane_blocks: Array = [card, {"k": "bar", "label": "PACE", "value": 0.5,
			"lane": "body"}]
		var desktop_lane := WikiBodyLayout.build(lane_blocks, 1200.0, false, false)
		assert_eq(compact["rows"].size(), 1, "compact dropped the FULL NAME card")
		assert_eq(phone["rows"].size(), 1, "phone dropped the FULL NAME card")
		assert_eq(desktop["rows"].size(), 0, "desktop duplicated the FULL NAME card")
		for raw in desktop_lane["rows"]:
			assert_ne(str((raw as Dictionary).get("k", "")), "kv",
				"an attrs-lane desktop duplicated the FULL NAME card")
		var row: Dictionary = compact["rows"][0]
		var rect: Rect2 = row["rect"]
		var wiki_row := WikiRow.new()
		add_child(wiki_row)
		wiki_row.size = rect.size
		wiki_row.show_row(row, false)
		var value := wiki_row.get_node("Val0") as Label
		assert_eq(value.text, "Bukayo Ayoyinka Temidayo Saka",
			"the compact full name was truncated at density %s" % density)
		assert_eq(value.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART,
			"the compact full name does not wrap at density %s" % density)
		assert_false(value.clip_text, "the compact full name clips at density %s" % density)
		assert_almost_eq(value.position.y + value.size.y + WikiBodyLayout.KV_BOTTOM,
			rect.size.y, 0.5, "the wrapped full name left its card at density %s" % density)
		wiki_row.queue_free()
		var long_blocks: Array = [{"k": "kv", "items": [["FULL NAME", LONG_FULL, false]],
			"cols": 1, "wrap": true, "card": true, "compact_only": true}]
		var long_built := WikiBodyLayout.build(long_blocks, 360.0, true, true)
		var long_rect: Rect2 = (long_built["rows"][0] as Dictionary)["rect"]
		assert_gt(long_rect.size.y, WikiBodyLayout.KV_H,
			"the long full name did not grow its card at density %s" % density)


func test_wiki_chrome_wrapped_label_resets_for_single_line_reuse() -> void:
	var view := WikiChromeView.new()
	add_child(view)
	view.begin()
	view.wrapped(Rect2(10.0, 10.0, 220.0, 40.0), "Bukayo Ayoyinka Temidayo Saka",
		&"subhead", true, UiTheme.color(&"soft"))
	view.end()
	var node := view._labels.items[0] as Label
	assert_eq(node.text, "Bukayo Ayoyinka Temidayo Saka", "the wrapped line changed casing")
	assert_eq(node.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "the full name does not wrap")
	assert_false(node.clip_text, "the wrapped full name clips")
	assert_eq(node.vertical_alignment, VERTICAL_ALIGNMENT_TOP,
		"the wrapped full name is not top aligned")
	view.begin()
	view.label(Vector2(10.0, 30.0), "B. SAKA", &"display", true, UiTheme.color(&"text"))
	view.end()
	assert_eq(node.text, "B. SAKA", "the pooled label kept stale wrapped text")
	assert_eq(node.autowrap_mode, TextServer.AUTOWRAP_OFF,
		"the pooled single-line label kept autowrap")
	assert_true(node.clip_text, "the pooled single-line label lost clip_text")
	view.queue_free()


func _detail_texts(view: WikiChromeView) -> Array:
	var out: Array = []
	for raw in view._labels.items:
		var label := raw as Label
		if label.visible and label.text.begins_with(" · "):
			out.append(label.text)
	return out


func test_global_search_row_shows_full_name_context_and_clips() -> void:
	for density in [1.0, 2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var parent := Control.new()
		parent.theme = UiTheme.theme()
		add_child(parent)
		var row := SearchOverlayRow.new()
		row.build(parent, "Row0")
		var rect := Rect2(0.0, 0.0, 398.0, SearchBand.row_h(false))
		var hit := {"type": EntitySearch.PLAYER, "id": "p1", "label": "B. Saka",
			"caption": "ARS · RW", "full_name": "Bukayo Saka", "matched_full_name": true}
		row.show(hit, rect, false, false, false, Color.RED)
		assert_true(row.shown, "the player row never showed at density %s" % density)
		assert_true(row.detail.visible, "the full-name context is missing at density %s" % density)
		assert_eq(row.detail.text, " · Bukayo Saka", "the full-name suffix is wrong")
		assert_eq(row.detail.get_theme_color("font_color"), UiTheme.color(&"dim"),
			"the full-name context is not muted")
		assert_gte(row.detail.position.x, row.name.position.x,
			"the context starts before the display name")
		assert_lte(row.detail.position.x + row.detail.size.x, row.caption.position.x + 0.5,
			"the full-name context overlaps the club caption")
		assert_eq(row.skin.size.y, SearchBand.row_h(false), "the row grew for the context")
		var direct := hit.duplicate()
		direct["matched_full_name"] = false
		row.show(direct, rect, false, false, false, Color.RED)
		assert_false(row.detail.visible, "an unmatched full name kept the context")
		var mononym := hit.duplicate()
		mononym["label"] = "Pedri"
		mononym["full_name"] = "pedri"
		row.show(mononym, rect, false, false, false, Color.RED)
		assert_false(row.detail.visible, "a duplicate full name kept the context")
		var club_hit := hit.duplicate()
		club_hit["type"] = EntitySearch.CLUB
		row.show(club_hit, rect, false, false, false, Color.RED)
		assert_false(row.detail.visible, "a club row showed player context")
		var narrow := Rect2(0.0, 0.0, 120.0, SearchBand.row_h(false))
		row.show(hit, narrow, false, false, false, Color.RED)
		assert_false(row.detail.visible, "the context ignored the width guard at density %s"
			% density)
		parent.queue_free()


func test_compare_picker_shows_full_name_context_and_projects_fields() -> void:
	var picker := WikiRadarPicker.new()
	picker.items = [{"id": "p1", "name": "B. Saka", "caption": "ARS · RW",
		"full_name": "Bukayo Saka", "matched_full_name": true}]
	var built := picker.layout(Vector2(1600, 900))
	var row: Dictionary = built["rows"][0]
	assert_eq(str(row.get("full_name", "")), "Bukayo Saka", "picker layout dropped full_name")
	assert_true(bool(row.get("matched_full_name", false)),
		"picker layout dropped matched_full_name")
	var view := WikiChromeView.new()
	add_child(view)
	var rows: Array = []
	for i in range(4):
		var entry := {"index": i, "id": "p%d" % i, "caption": "ARS · RW",
			"full": Rect2(0.0, float(i) * 34.0, 400.0, 34.0),
			"rect": Rect2(0.0, float(i) * 34.0, 400.0, 34.0)}
		if i == 0:
			entry["name"] = "B. Saka"
			entry["full_name"] = "Bukayo Saka"
			entry["matched_full_name"] = true
		elif i == 1:
			entry["name"] = "J. Bellingham"
			entry["full_name"] = "Jude Bellingham"
			entry["matched_full_name"] = false
		elif i == 2:
			entry["name"] = "Pedri"
			entry["full_name"] = "Pedri"
			entry["matched_full_name"] = true
		else:
			entry["name"] = "B. Saka"
			entry["full_name"] = "Bukayo Saka"
			entry["matched_full_name"] = true
		rows.append(entry)
	var frame := {"rows": rows, "highlight": -1, "row_h": 34.0, "scroll": 0.0,
		"max_scroll": 0.0, "query": "bukayo"}
	view.begin()
	WikiRadarPicker._paint_rows(view, frame, Rect2(0.0, 0.0, 400.0, 136.0),
		Vector2(-1000.0, -1000.0))
	view.end()
	var texts := _detail_texts(view)
	assert_true(texts.has(" · Bukayo Saka"), "the compare picker lost its full-name context")
	assert_false(texts.has(" · Jude Bellingham"), "an unmatched full name showed context")
	assert_false(texts.has(" · Pedri"), "a duplicate full name showed context")
	var narrow := Rect2(0.0, 0.0, 130.0, 34.0)
	view.begin()
	WikiRadarPicker._paint_rows(view, {"rows": [rows[0]], "highlight": -1, "row_h": 34.0,
		"scroll": 0.0, "max_scroll": 0.0, "query": "bukayo"}, narrow,
		Vector2(-1000.0, -1000.0))
	view.end()
	assert_true(_detail_texts(view).is_empty(),
		"the compare picker ignored the clipping width guard")
	view.queue_free()
