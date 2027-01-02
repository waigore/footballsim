class_name NewsQuery
extends RefCounted


const HUB_LIMIT := 60
const TOP_LIMIT := 8
const LATEST_LIMIT := 30
const RELATED_LIMIT := 5
const SAGA_LIMIT := 100
const RELATED_SECTION_LIMIT := 50
const PICKER_LIMIT := 30


static func unread_followed_ids(save: LeagueSave, date: String = "") -> Array:
	if save == null or not save.ensure_open():
		return []
	var out: Array = []
	for row in _linked_rows(save, date):
		if int(row.get("viewed", 0)) != 0:
			continue
		var id := int(row.get("id", 0))
		if not out.has(id):
			out.append(id)
	return out


static func unread_followed_count(save: LeagueSave, date: String = "") -> int:
	return unread_followed_ids(save, date).size()


static func front_page(save: LeagueSave, filter: Dictionary, limit: int = HUB_LIMIT) -> Dictionary:
	var empty := {"rows": [], "hero": {}, "top": [], "latest": [], "unread": 0, "follows": false}
	if save == null or not save.ensure_open() or not NewsStore.available():
		return empty
	var day := save.current_date()
	var lens := str(filter.get("lens", "world"))
	var sql := "SELECT a.* FROM news_article a WHERE a.season_index = ? AND a.date <= ?"
	var binds: Array = [save.season_index(), day]
	var category := str(filter.get("category", ""))
	if category != "":
		sql += " AND a.category = ?"
		binds.append(category)
	for pair in [["competition_id", "competition"], ["club_id", "club"],
			["player_id", "player"]]:
		var value := str(filter.get(pair[0], ""))
		if value == "":
			continue
		sql += " AND EXISTS (SELECT 1 FROM news_article_entity e WHERE e.article_id = a.id "
		sql += "AND e.entity_kind = '%s' AND e.entity_id = ?)" % str(pair[1])
		binds.append(value)
	if lens == "following":
		sql += " AND EXISTS (SELECT 1 FROM news_article_entity e WHERE e.article_id = a.id "
		sql += "AND ((e.entity_kind = 'club' AND e.entity_id IN (SELECT club_id FROM league_interest)) "
		sql += "OR (e.entity_kind = 'player' AND e.entity_id IN (SELECT player_id FROM player_interest))))"
	sql += " ORDER BY a.importance DESC, a.date DESC, a.id DESC LIMIT ?;"
	binds.append(maxi(limit, 1))
	var rows := PLDatabase.rows(sql, binds)
	rows = _attach_entities(rows)
	var linked := _linked_rows(save, day)
	var unread := 0
	var allowed := {}
	for row in linked:
		var linked_id := int(row.get("id", 0))
		allowed[linked_id] = true
		if int(row.get("viewed", 0)) == 0:
			unread += 1
	if lens == "following":
		var kept: Array = []
		for row in rows:
			if allowed.has(int(row.get("id", 0))):
				kept.append(row)
		rows = kept
	var kept_rows: Array = []
	for row in rows:
		kept_rows.append(decode(row))
	var hero: Dictionary = kept_rows[0] if not kept_rows.is_empty() else {}
	var top_end := mini(1 + TOP_LIMIT, kept_rows.size())
	var top: Array = []
	if top_end > 1:
		top = kept_rows.slice(1, top_end)
	var rest: Array = []
	if top_end < kept_rows.size():
		rest = kept_rows.slice(top_end)
	rest.sort_custom(_latest_order)
	if rest.size() > LATEST_LIMIT:
		rest = rest.slice(0, LATEST_LIMIT)
	return {"rows": kept_rows, "hero": hero, "top": top, "latest": rest, "unread": unread,
		"follows": _follows(save)}


static func article(save: LeagueSave, article_id: int) -> Dictionary:
	var empty := {"article": {}, "entities": [], "saga": [], "related": []}
	if save == null or not save.ensure_open() or not NewsStore.available():
		return empty
	var row := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [article_id])
	if row.is_empty():
		return empty
	var decoded := decode(row)
	var entities := PLDatabase.rows(
		"SELECT entity_kind, entity_id FROM news_article_entity WHERE article_id = ? "
		+ "ORDER BY entity_kind, entity_id;", [article_id])
	var saga: Array = []
	var saga_key := str(decoded.get("saga_key", ""))
	if saga_key != "":
		saga = PLDatabase.rows(
			"SELECT * FROM news_article WHERE saga_key = ? ORDER BY date ASC, id ASC LIMIT ?;",
			[saga_key, SAGA_LIMIT])
		for i in range(saga.size()):
			saga[i] = decode(saga[i])
	var related := _related(article_id, entities)
	return {"article": decoded, "entities": entities, "saga": saga, "related": related}


static func for_war(save: LeagueSave, war_id: String, limit: int = RELATED_SECTION_LIMIT) -> Array:
	if save == null or not save.ensure_open() or not NewsStore.available() or war_id == "":
		return []
	var rows := PLDatabase.rows(
		"SELECT * FROM news_article WHERE saga_key = ? OR (ref_kind = 'war' AND ref_id = ?) "
		+ "ORDER BY date DESC, id DESC LIMIT ?;",
		["war|" + war_id, war_id, maxi(limit, 1)])
	return _decoded(rows)


static func for_deal(save: LeagueSave, deal_id: String, war_id: String = "",
		limit: int = RELATED_SECTION_LIMIT) -> Array:
	if save == null or not save.ensure_open() or not NewsStore.available():
		return []
	var saga := ("war|" + war_id) if war_id != "" else ("deal|" + deal_id)
	var rows := PLDatabase.rows(
		"SELECT * FROM news_article WHERE (saga_key = ? AND saga_key <> '') "
		+ "OR (ref_kind = 'deal' AND ref_id = ?) ORDER BY date DESC, id DESC LIMIT ?;",
		[saga, deal_id, maxi(limit, 1)])
	return _decoded(rows)


static func has_unread(save: LeagueSave, date: String = "") -> bool:
	if save == null:
		return false
	var day := date if date != "" else save.current_date()
	if unread_followed_count(save, day) > 0:
		return true
	return day != "" and not LeagueInterestEvent.unviewed(save, day).is_empty()


static func mark_viewed(save: LeagueSave, article_id: int) -> bool:
	if save == null or not save.ensure_open() or not NewsStore.available():
		return false
	return PLDatabase.execute(
		"UPDATE news_article SET viewed = 1 WHERE id = ? AND viewed = 0;", [article_id])


static func mark_followed_viewed(save: LeagueSave, date: String = "") -> int:
	var ids := unread_followed_ids(save, date)
	if ids.is_empty():
		return 0
	var marks := PackedStringArray()
	for i in range(ids.size()):
		marks.append("?")
	PLDatabase.execute(
		"UPDATE news_article SET viewed = 1 WHERE id IN (" + ", ".join(marks) + ");", ids)
	return ids.size()


static func decode(row: Dictionary) -> Dictionary:
	var json := JSON.new()
	if json.parse(str(row.get("facts_json", "{}"))) != OK:
		row["facts"] = {}
	elif json.data is Dictionary:
		row["facts"] = json.data
	else:
		row["facts"] = {}
	return row


static func _decoded(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		out.append(decode(row))
	return out


static func _latest_order(a: Dictionary, b: Dictionary) -> bool:
	var da := str(a.get("date", ""))
	var db := str(b.get("date", ""))
	if da != db:
		return da > db
	return int(a.get("id", 0)) > int(b.get("id", 0))


static func _linked_rows(save: LeagueSave, date: String = "") -> Array:
	var day := date if date != "" else save.current_date()
	var sql := "SELECT a.id AS id, a.kind AS kind, a.viewed AS viewed, 'club' AS linked, "
	sql += "COALESCE(al.transfers_mask, 63) AS transfers_mask FROM news_article a "
	sql += "JOIN news_article_entity e ON e.article_id = a.id AND e.entity_kind = 'club' "
	sql += "JOIN league_interest li ON li.club_id = e.entity_id "
	sql += "LEFT JOIN league_interest_alerts al ON al.club_id = e.entity_id "
	sql += "WHERE a.date <= ? UNION ALL "
	sql += "SELECT a.id AS id, a.kind AS kind, a.viewed AS viewed, 'player' AS linked, "
	sql += "0 AS transfers_mask FROM news_article a "
	sql += "JOIN news_article_entity e ON e.article_id = a.id AND e.entity_kind = 'player' "
	sql += "JOIN player_interest pi ON pi.player_id = e.entity_id WHERE a.date <= ? "
	sql += "ORDER BY id;"
	var rows := PLDatabase.rows(sql, [day, day])
	var out: Array = []
	for row in rows:
		var linked := str(row.get("linked", ""))
		var ok := linked == "player"
		if linked == "club":
			ok = LeagueInterestAlerts.allows_kind(int(row.get("transfers_mask", 63)),
				str(row.get("kind", "")))
		if not ok:
			continue
		out.append({"id": int(row.get("id", 0)), "viewed": int(row.get("viewed", 0))})
	return out


static func _follows(save: LeagueSave) -> bool:
	var sql := "SELECT ((SELECT COUNT(*) FROM league_interest) "
	sql += "+ (SELECT COUNT(*) FROM player_interest)) AS n;"
	return int(PLDatabase.row(sql).get("n", 0)) > 0


static func _attach_entities(rows: Array) -> Array:
	if rows.is_empty():
		return rows
	var ids: Array = []
	for row in rows:
		ids.append(int(row.get("id", 0)))
	var linked := PLDatabase.select_in(
		"SELECT article_id, entity_kind, entity_id FROM news_article_entity WHERE",
		"article_id", ids, " ORDER BY article_id, entity_kind, entity_id;")
	var by_article := {}
	for entry in linked:
		var id := int(entry.get("article_id", 0))
		if not by_article.has(id):
			by_article[id] = []
		(by_article[id] as Array).append({
			"entity_kind": str(entry.get("entity_kind", "")),
			"entity_id": str(entry.get("entity_id", "")),
		})
	for row in rows:
		row["entities"] = by_article.get(int(row.get("id", 0)), [])
	return rows


static func _related(article_id: int, entities: Array) -> Array:
	if entities.is_empty():
		return []
	var clauses := PackedStringArray()
	var binds: Array = [article_id]
	for entry in entities:
		clauses.append("(e.entity_kind = ? AND e.entity_id = ?)")
		binds.append(str(entry.get("entity_kind", "")))
		binds.append(str(entry.get("entity_id", "")))
	binds.append(RELATED_LIMIT)
	var sql := "SELECT DISTINCT a.* FROM news_article a JOIN news_article_entity e "
	sql += "ON e.article_id = a.id WHERE a.id <> ? AND ("
	sql += " OR ".join(clauses)
	sql += ") ORDER BY a.date DESC, a.id DESC LIMIT ?;"
	return _decoded(PLDatabase.rows(sql, binds))


static func picker_clubs(query: String, limit: int = 30) -> Array:
	var text := query.strip_edges()
	if text == "":
		return PLDatabase.rows("SELECT id, name, abbr FROM club ORDER BY name LIMIT %d;" % limit)
	return EntitySearch.clubs(text, [], limit)
