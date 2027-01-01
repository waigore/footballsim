class_name NewsConstraintCopy
extends RefCounted


static func find() -> Array:
	var found: Array = []
	var rows := PLDatabase.rows("SELECT * FROM news_article ORDER BY id;")
	var sagas := _saga_groups(rows)
	for raw in rows:
		var row: Dictionary = raw
		var saga_key := str(row.get("saga_key", ""))
		var stages: Array = sagas.get(saga_key, []) if saga_key != "" else []
		var out := _copy_contract(row, stages)
		var id := int(row.get("id", 0))
		found.append_array(out)
		found.append_array(_copy_text(row, stages, id))
		found.append_array(_copy_saga(row, stages, id))
	return found


static func _saga_groups(rows: Array) -> Dictionary:
	var groups := {}
	for raw in rows:
		var row: Dictionary = raw
		var key := str(row.get("saga_key", ""))
		if key == "":
			continue
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(row)
	for key in groups:
		var bucket: Array = groups[key]
		bucket.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var da := str(a.get("date", ""))
			var db := str(b.get("date", ""))
			if da != db:
				return da < db
			return int(a.get("id", 0)) < int(b.get("id", 0)))
		if bucket.size() > NewsQuery.SAGA_LIMIT:
			groups[key] = bucket.slice(0, NewsQuery.SAGA_LIMIT)
	return groups


static func _copy_contract(row: Dictionary, stages: Array) -> Array:
	var found: Array = []
	var id := int(row.get("id", 0))
	seed(9173)
	var control := randi()
	seed(9173)
	var first: Dictionary = NewsCopy.compose(row, stages)
	var after := randi()
	if after != control:
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d compose consumed the global RNG" % id))
	var encoded := JSON.stringify(first, "", true)
	var second: Dictionary = NewsCopy.compose(row, stages)
	if JSON.stringify(second, "", true) != encoded:
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d compose is not deterministic" % id))
	var parsed: Variant = JSON.parse_string(JSON.stringify(row))
	var reloaded: Dictionary = parsed if parsed is Dictionary else row
	var third: Dictionary = NewsCopy.compose(reloaded, stages)
	if JSON.stringify(third, "", true) != encoded:
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d compose changed after save load" % id))
	var keys := ["article_id", "category", "category_label", "kind", "date", "dateline",
		"headline", "deck", "body", "key_facts", "timeline", "visual_kind"]
	for key in keys:
		if not first.has(str(key)):
			found.append(_breach(NewsConstraints.ID_COPY,
				"article %d output misses %s" % [id, str(key)]))
	if int(first.get("article_id", -1)) != id:
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d output carries another id" % id))
	if str(first.get("category", "")) != str(row.get("category", "")):
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d output category drifted" % id))
	if str(first.get("kind", "")) != str(row.get("kind", "")):
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d output kind drifted" % id))
	if str(first.get("category_label", "")) != NewsCopy.category_label(
			str(row.get("category", ""))):
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d category label drifted" % id))
	if NewsCopyText.clean(first.get("headline", "")) == "":
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d has an empty headline" % id))
	if NewsCopyText.clean(first.get("deck", "")) == "":
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d has an empty deck" % id))
	var body: Variant = first.get("body", null)
	if not (body is Array) or (body as Array).size() < 3:
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d body has fewer than three paragraphs" % id))
	else:
		for para in body:
			if NewsCopyText.clean(para) == "":
				found.append(_breach(NewsConstraints.ID_COPY,
					"article %d has an empty paragraph" % id))
				break
	var facts: Variant = first.get("key_facts", null)
	if not (facts is Array):
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d key facts are not an array" % id))
	else:
		for raw in facts:
			if not (raw is Dictionary):
				found.append(_breach(NewsConstraints.ID_COPY,
					"article %d key fact is not an object" % id))
				break
			var entry: Dictionary = raw
			if NewsCopyText.clean(entry.get("label", "")) == "" \
					or NewsCopyText.clean(entry.get("value", "")) == "":
				found.append(_breach(NewsConstraints.ID_COPY,
					"article %d has an empty key fact" % id))
				break
	if not (first.get("timeline", null) is Array):
		found.append(_breach(NewsConstraints.ID_COPY,
			"article %d timeline is not an array" % id))
	return found


static func _copy_text(row: Dictionary, stages: Array, id: int) -> Array:
	var found: Array = []
	var out: Dictionary = NewsCopy.compose(row, stages)
	var texts: Array = [str(out.get("headline", "")), str(out.get("deck", "")),
		str(out.get("dateline", ""))]
	for para in out.get("body", []):
		texts.append(str(para))
	for raw in out.get("key_facts", []):
		if raw is Dictionary:
			texts.append(str((raw as Dictionary).get("label", "")))
			texts.append(str((raw as Dictionary).get("value", "")))
	for raw in out.get("timeline", []):
		if raw is Dictionary:
			texts.append(str((raw as Dictionary).get("text", "")))
	for text in texts:
		if NewsConstraints._bad_text(str(text)):
			found.append(_breach(NewsConstraints.ID_TEXT,
				"article %d copy carries bad text: %s" % [id, str(text)]))
			break
	return found


static func _copy_saga(row: Dictionary, stages: Array, id: int) -> Array:
	var found: Array = []
	if str(row.get("category", "")).to_lower() != "transfers":
		return found
	var saga_key := str(row.get("saga_key", ""))
	if saga_key == "":
		return found
	var out: Dictionary = NewsCopy.compose(row, stages)
	var timeline: Array = out.get("timeline", [])
	if stages.size() < 2:
		if not timeline.is_empty():
			found.append(_breach(NewsConstraints.ID_SAGA,
				"article %d single stage saga carries a timeline" % id))
		return found
	if timeline.size() != stages.size():
		found.append(_breach(NewsConstraints.ID_SAGA,
			"article %d timeline holds %d of %d stages" % [
				id, timeline.size(), stages.size()]))
		return found
	var current_count := 0
	for index in range(stages.size()):
		var stage: Dictionary = stages[index]
		var entry: Dictionary = timeline[index]
		var row_id := int(stage.get("id", 0))
		if str(entry.get("date", "")) != str(stage.get("date", "")) \
				or str(entry.get("kind", "")) != str(stage.get("kind", "")):
			found.append(_breach(NewsConstraints.ID_SAGA,
				"article %d stage %d is out of order" % [id, row_id]))
		var is_current := bool(entry.get("current", false))
		if is_current:
			current_count += 1
		if is_current != (row_id == id):
			found.append(_breach(NewsConstraints.ID_SAGA,
				"article %d stage %d current flag drifted" % [id, row_id]))
		var text := str(entry.get("text", ""))
		if NewsCopyText.clean(text) == "":
			found.append(_breach(NewsConstraints.ID_SAGA,
				"article %d stage %d has empty text" % [id, row_id]))
			continue
		var facts: Dictionary = NewsCopyText.row_facts(stage)
		var seller := NewsCopyText.clean(facts.get("from_club_name", ""))
		var buyer := NewsCopyFacts.buyer(facts)
		var stage_kind := str(stage.get("kind", ""))
		if NewsConstraints.BOTH_SIDES.has(stage_kind) and seller != "" and buyer != "" \
				and (text.find(seller) < 0 or text.find(buyer) < 0):
			found.append(_breach(NewsConstraints.ID_SAGA,
				"article %d stage %d loses seller to buyer" % [id, row_id]))
	if current_count != 1:
		found.append(_breach(NewsConstraints.ID_SAGA,
			"article %d timeline marks %d current stages" % [id, current_count]))
	return found


static func _breach(id: String, detail: String) -> Dictionary:
	return NewsConstraints.breach(id, detail)
