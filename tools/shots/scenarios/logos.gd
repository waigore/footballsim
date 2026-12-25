extends RefCounted

## Logo VLM capture scenario (`run.gd --theme=logo_vlm_shots`).
##
## Renders isolated 512x512 code-drawn VectorLogo PNGs on a neutral backdrop so
## `tools/ux_vlm/check_logos.py` can compare them side-by-side against real
## reference logos.
##
## Args:
##   --ids=club:ENG-ARS1,comp:PL   Comma-separated `club:<id>` / `comp:<id>` list
##   --all-bespoke                 Render every bespoke club + competition in LogoRegistry
##   --out-dir=res://shots/logo_vlm  Output directory (default res://shots/logo_vlm)


class logo_vlm_shots extends "res://tools/shots/scenario.gd":

	const DEFAULT_OUT_DIR := "res://shots/logo_vlm"
	const CANVAS_SIZE := 512
	const LOGO_PAD := 48
	const BACKDROP_COLOR := Color(0.91, 0.925, 0.94, 1.0)

	func _initialize() -> void:
		var out_dir := _arg_value("--out-dir=", DEFAULT_OUT_DIR)
		var items := _resolve_items()
		if items.is_empty():
			print("LOGO_VLM no ids to render")
			quit(0)
			return

		DisplayServer.window_set_size(Vector2i(CANVAS_SIZE, CANVAS_SIZE))
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.content_scale_factor = 1.0
		await _frames(2)

		var stage := Control.new()
		stage.set_anchors_preset(Control.PRESET_FULL_RECT)

		var bg := ColorRect.new()
		bg.color = BACKDROP_COLOR
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		stage.add_child(bg)

		var view_size: Vector2 = root.get_visible_rect().size
		var side := minf(view_size.x, view_size.y) * 0.84
		var logo := VectorLogo.new()
		logo.position = (view_size - Vector2(side, side)) * 0.5
		logo.size = Vector2(side, side)
		logo.custom_minimum_size = Vector2(side, side)
		stage.add_child(logo)

		root.add_child(stage)
		await _frames(3)

		var rendered := 0
		for item in items:
			var kind := str(item["kind"])
			var entity_id := str(item["id"])
			if kind == "club":
				logo.show_club(entity_id)
			elif kind == "comp":
				logo.show_competition(entity_id)
			else:
				push_error("logo_vlm_shots: unknown kind %s for %s" % [kind, entity_id])
				quit(1)
				continue
			await _frames(2)
			var fname := "%s__%s" % [kind, entity_id]
			await _shot_to(fname, out_dir, 1)
			rendered += 1

		stage.queue_free()
		print("LOGO_VLM rendered=%d out_dir=%s" % [rendered, out_dir])

	func _arg_value(prefix: String, fallback: String) -> String:
		for raw in OS.get_cmdline_user_args():
			var text := str(raw)
			if text.begins_with(prefix):
				return text.substr(prefix.length()).strip_edges()
		return fallback

	func _has_flag(flag: String) -> bool:
		for raw in OS.get_cmdline_user_args():
			if str(raw).strip_edges() == flag:
				return true
		return false

	func _resolve_items() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		var seen: Dictionary = {}
		var ids_arg := _arg_value("--ids=", "")
		if ids_arg != "":
			for token in ids_arg.split(","):
				var entry := str(token).strip_edges()
				if entry == "":
					continue
				var colon := entry.find(":")
				if colon <= 0:
					push_error("logo_vlm_shots: expected kind:id, got %s" % entry)
					quit(1)
					continue
				var kind := entry.substr(0, colon).to_lower()
				var entity_id := entry.substr(colon + 1)
				var key := "%s:%s" % [kind, entity_id]
				if not seen.has(key):
					seen[key] = true
					out.append({"kind": kind, "id": entity_id})
			return out

		if _has_flag("--all-bespoke"):
			for row_v in PLDatabase.rows("SELECT id FROM club ORDER BY id;"):
				var cid := str((row_v as Dictionary).get("id", ""))
				if cid != "" and LogoRegistry.has_bespoke_club(cid):
					out.append({"kind": "club", "id": cid})
			for row_v in PLDatabase.rows("SELECT id FROM competition ORDER BY id;"):
				var comp_id := str((row_v as Dictionary).get("id", ""))
				if comp_id != "" and LogoRegistry.has_bespoke_competition(comp_id):
					out.append({"kind": "comp", "id": comp_id})
			return out

		return out
