class_name NewsConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["store", "copy", "gate"]
const DOMAIN := "news"

const ID_STORE := "C-NHUB-01"
const ID_IMMUTABLE := "C-NHUB-02"
const ID_RETENTION := "C-NHUB-03"
const ID_FOLLOWED := "C-NHUB-04"
const ID_COPY := "C-NHUB-05"
const ID_TEXT := "C-NHUB-06"
const ID_SAGA := "C-NHUB-07"
const ID_GATE_STOP := "C-NHUB-08"
const ID_GATE_VIEW := "C-NHUB-09"
const BOTH_SIDES := ["signed", "forced", "war_resolved", "loan", "loan_converted",
	"failed", "blocked", "war_blocked", "war_collapsed", "link_affiliation_formed",
	"link_affiliation_ended", "link_pact_formed", "link_pact_ended"]

static var assert_on_breach := false

static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if not NewsStore.available():
		return finish(DOMAIN, scope, [], assert_on_breach)
	var found: Array = []
	if scope == "copy":
		found.append_array(_copy())
		return finish(DOMAIN, scope, found, assert_on_breach)
	if scope == "gate":
		found.append_array(_gate(ctx))
		return finish(DOMAIN, scope, found, assert_on_breach)
	found.append_array(_store())
	found.append_array(_immutable())
	found.append_array(_retention())
	found.append_array(_followed())
	return finish(DOMAIN, scope, found, assert_on_breach)


static func _store() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	var save_seed := int(str(save.meta.get("seed", "0")))
	var needed: Array = NewsIngestFacts.blank().keys()
	var seen := {}
	for raw in PLDatabase.rows("SELECT * FROM news_article ORDER BY id;"):
		var row: Dictionary = raw
		var id := int(row.get("id", 0))
		var dedupe := str(row.get("dedupe_key", ""))
		if dedupe == "":
			found.append(breach(ID_STORE, "article %d has an empty dedupe key" % id))
		elif seen.has(dedupe):
			found.append(breach(ID_STORE, "article %d repeats dedupe key %s" % [id, dedupe]))
		seen[dedupe] = true
		var category := str(row.get("category", ""))
		if not NewsStore.CATEGORIES.has(category):
			found.append(breach(ID_STORE, "article %d has category %s" % [id, category]))
		var visual := str(row.get("visual_kind", ""))
		if not NewsStore.VISUAL_KINDS.has(visual):
			found.append(breach(ID_STORE, "article %d has visual kind %s" % [id, visual]))
		var importance := int(row.get("importance", 0))
		if importance < 0 or importance > 100:
			found.append(breach(ID_STORE, "article %d importance %d is out of range" % [
				id, importance]))
		var expected_seed := NewsSeed.of(save_seed, int(row.get("season_index", 0)), dedupe)
		if int(row.get("seed", 0)) != expected_seed:
			found.append(breach(ID_STORE, "article %d seed does not match its key" % id))
		var parsed: Variant = JSON.parse_string(str(row.get("facts_json", "{}")))
		if not parsed is Dictionary:
			found.append(breach(ID_STORE, "article %d facts are not a JSON object" % id))
			continue
		var facts: Dictionary = parsed
		for key in needed:
			if not facts.has(str(key)):
				found.append(breach(ID_STORE, "article %d facts miss %s" % [id, str(key)]))
				break
		var expected_score := NewsScoring.score(str(row.get("kind", "")),
			int(facts.get("max_reputation", 0)), int(facts.get("player_ovr", 0)),
			int(facts.get("fee", 0)), bool(facts.get("derby", false)),
			bool(facts.get("followed", false)))
		if importance != expected_score:
			found.append(breach(ID_STORE, "article %d importance %d disagrees with %d" % [
				id, importance, expected_score]))
	return found


static func _immutable() -> Array:
	var found: Array = []
	for raw in PLDatabase.rows(
			"SELECT e.article_id, e.entity_kind, e.entity_id FROM news_article_entity e "
			+ "LEFT JOIN news_article a ON a.id = e.article_id WHERE a.id IS NULL LIMIT 1;"):
		var orphan: Dictionary = raw
		found.append(breach(ID_IMMUTABLE, "orphan entity row for article %d" % int(
			orphan.get("article_id", 0))))
	for raw in PLDatabase.rows(
			"SELECT article_id, entity_kind FROM news_article_entity WHERE "
			+ "entity_id = '' OR entity_kind NOT IN ('club', 'player', 'competition', 'manager') "
			+ "LIMIT 1;"):
		var bad: Dictionary = raw
		found.append(breach(ID_IMMUTABLE, "article %d has a bad entity row %s" % [
			int(bad.get("article_id", 0)), str(bad.get("entity_kind", ""))]))
	for raw in PLDatabase.rows("SELECT id, viewed FROM news_article WHERE viewed NOT IN (0, 1);"):
		var row: Dictionary = raw
		found.append(breach(ID_IMMUTABLE, "article %d has viewed %d" % [
			int(row.get("id", 0)), int(row.get("viewed", 0))]))
	return found


static func _retention() -> Array:
	var found: Array = []
	for raw in PLDatabase.rows(
			"SELECT season_index, COUNT(*) AS n FROM news_article GROUP BY season_index "
			+ "HAVING n > ?;", [NewsStore.SEASON_CAP]):
		var row: Dictionary = raw
		found.append(breach(ID_RETENTION, "season %d holds %d articles" % [
			int(row.get("season_index", 0)), int(row.get("n", 0))]))
	var save := LeagueSave.current
	if save != null:
		var oldest := save.season_index() - (NewsStore.KEEP_SEASONS - 1)
		for raw in PLDatabase.rows(
				"SELECT id, season_index FROM news_article WHERE season_index < ? LIMIT 1;",
				[oldest]):
			var row: Dictionary = raw
			found.append(breach(ID_RETENTION, "article %d kept season %d" % [
				int(row.get("id", 0)), int(row.get("season_index", 0))]))
	for raw in PLDatabase.rows(
			"SELECT e.article_id FROM news_article_entity e LEFT JOIN news_article a "
			+ "ON a.id = e.article_id WHERE a.id IS NULL LIMIT 1;"):
		var orphan: Dictionary = raw
		found.append(breach(ID_RETENTION, "orphan entity row for article %d" % int(
			orphan.get("article_id", 0))))
	return found


static func _followed() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	var date := save.current_date()
	var masks := {}
	for raw in PLDatabase.rows(
			"SELECT li.club_id AS club_id, COALESCE(al.transfers_mask, 63) AS transfers_mask "
			+ "FROM league_interest li LEFT JOIN league_interest_alerts al "
			+ "ON al.club_id = li.club_id;"):
		var club: Dictionary = raw
		masks[str(club.get("club_id", ""))] = int(club.get("transfers_mask", 63))
	var players := {}
	for raw in PLDatabase.rows("SELECT player_id FROM player_interest;"):
		players[str((raw as Dictionary).get("player_id", ""))] = true
	var expected := {}
	for raw in PLDatabase.rows(
			"SELECT a.id AS id, a.kind AS kind, e.entity_kind AS entity_kind, "
			+ "e.entity_id AS entity_id FROM news_article a "
			+ "JOIN news_article_entity e ON e.article_id = a.id "
			+ "WHERE a.viewed = 0 AND a.date <= ?;", [date]):
		var row: Dictionary = raw
		var kind := str(row.get("kind", ""))
		var linked := str(row.get("entity_kind", ""))
		var entity_id := str(row.get("entity_id", ""))
		var keep := false
		if linked == "club" and masks.has(entity_id):
			keep = LeagueInterestAlerts.allows_kind(int(masks[entity_id]), kind)
		elif linked == "player" and players.has(entity_id):
			keep = true
		if keep:
			expected[int(row.get("id", 0))] = true
	var actual := NewsQuery.unread_followed_count(save, date)
	if actual != expected.size():
		found.append(breach(ID_FOLLOWED, "unread followed count %d differs from %d" % [
			actual, expected.size()]))
	return found


static func _copy() -> Array:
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
		found.append(breach(ID_COPY, "article %d compose consumed the global RNG" % id))
	var encoded := JSON.stringify(first, "", true)
	var second: Dictionary = NewsCopy.compose(row, stages)
	if JSON.stringify(second, "", true) != encoded:
		found.append(breach(ID_COPY, "article %d compose is not deterministic" % id))
	var parsed: Variant = JSON.parse_string(JSON.stringify(row))
	var reloaded: Dictionary = parsed if parsed is Dictionary else row
	var third: Dictionary = NewsCopy.compose(reloaded, stages)
	if JSON.stringify(third, "", true) != encoded:
		found.append(breach(ID_COPY, "article %d compose changed after save load" % id))
	var keys := ["article_id", "category", "category_label", "kind", "date", "dateline",
		"headline", "deck", "body", "key_facts", "timeline", "visual_kind"]
	for key in keys:
		if not first.has(str(key)):
			found.append(breach(ID_COPY, "article %d output misses %s" % [id, str(key)]))
	if int(first.get("article_id", -1)) != id:
		found.append(breach(ID_COPY, "article %d output carries another id" % id))
	if str(first.get("category", "")) != str(row.get("category", "")):
		found.append(breach(ID_COPY, "article %d output category drifted" % id))
	if str(first.get("kind", "")) != str(row.get("kind", "")):
		found.append(breach(ID_COPY, "article %d output kind drifted" % id))
	if str(first.get("category_label", "")) != NewsCopy.category_label(
			str(row.get("category", ""))):
		found.append(breach(ID_COPY, "article %d category label drifted" % id))
	if NewsCopyText.clean(first.get("headline", "")) == "":
		found.append(breach(ID_COPY, "article %d has an empty headline" % id))
	if NewsCopyText.clean(first.get("deck", "")) == "":
		found.append(breach(ID_COPY, "article %d has an empty deck" % id))
	var body: Variant = first.get("body", null)
	if not (body is Array) or (body as Array).size() < 3:
		found.append(breach(ID_COPY, "article %d body has fewer than three paragraphs" % id))
	else:
		for para in body:
			if NewsCopyText.clean(para) == "":
				found.append(breach(ID_COPY, "article %d has an empty paragraph" % id))
				break
	var facts: Variant = first.get("key_facts", null)
	if not (facts is Array):
		found.append(breach(ID_COPY, "article %d key facts are not an array" % id))
	else:
		for raw in facts:
			if not (raw is Dictionary):
				found.append(breach(ID_COPY, "article %d key fact is not an object" % id))
				break
			var entry: Dictionary = raw
			if NewsCopyText.clean(entry.get("label", "")) == "" \
					or NewsCopyText.clean(entry.get("value", "")) == "":
				found.append(breach(ID_COPY, "article %d has an empty key fact" % id))
				break
	if not (first.get("timeline", null) is Array):
		found.append(breach(ID_COPY, "article %d timeline is not an array" % id))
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
		if _bad_text(str(text)):
			found.append(breach(ID_TEXT, "article %d copy carries bad text: %s" % [id, str(text)]))
			break
	return found


static func _bad_text(text: String) -> bool:
	if text.strip_edges() == "":
		return true
	for token in ["<null>", "null", "None", "  ", " ,", "..", "{", "}", "_"]:
		if text.find(token) >= 0:
			return true
	return false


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
			found.append(breach(ID_SAGA, "article %d single stage saga carries a timeline" % id))
		return found
	if timeline.size() != stages.size():
		found.append(breach(ID_SAGA, "article %d timeline holds %d of %d stages" % [
			id, timeline.size(), stages.size()]))
		return found
	var current_count := 0
	for index in range(stages.size()):
		var stage: Dictionary = stages[index]
		var entry: Dictionary = timeline[index]
		var row_id := int(stage.get("id", 0))
		if str(entry.get("date", "")) != str(stage.get("date", "")) \
				or str(entry.get("kind", "")) != str(stage.get("kind", "")):
			found.append(breach(ID_SAGA, "article %d stage %d is out of order" % [id, row_id]))
		var is_current := bool(entry.get("current", false))
		if is_current:
			current_count += 1
		if is_current != (row_id == id):
			found.append(breach(ID_SAGA, "article %d stage %d current flag drifted" % [
				id, row_id]))
		var text := str(entry.get("text", ""))
		if NewsCopyText.clean(text) == "":
			found.append(breach(ID_SAGA, "article %d stage %d has empty text" % [id, row_id]))
			continue
		var facts: Dictionary = NewsCopyText.row_facts(stage)
		var seller := NewsCopyText.clean(facts.get("from_club_name", ""))
		var buyer := NewsCopyFacts.buyer(facts)
		var stage_kind := str(stage.get("kind", ""))
		if BOTH_SIDES.has(stage_kind) and seller != "" and buyer != "" \
				and (text.find(seller) < 0 or text.find(buyer) < 0):
			found.append(breach(ID_SAGA, "article %d stage %d loses seller to buyer" % [
				id, row_id]))
	if current_count != 1:
		found.append(breach(ID_SAGA, "article %d timeline marks %d current stages" % [
			id, current_count]))
	return found


static func _gate(ctx: Dictionary) -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	var day := str(save.current_date())
	var before: Dictionary = ctx.get("before", {})
	var after: Dictionary = ctx.get("after", {})
	var changed := 0
	for raw in PLDatabase.rows("SELECT * FROM news_article ORDER BY id;"):
		var id := int(raw.get("id", 0))
		if int(raw.get("viewed", 0)) != 0 and int(raw.get("viewed", 0)) != 1:
			found.append(breach(ID_GATE_VIEW, "article %d has a bad viewed flag" % id))
		if before.has(id) and after.has(id) and before[id] != after[id]:
			changed += 1
			var a: Dictionary = before[id]
			for key in a.keys():
				if str(key) == "viewed" and (int(a[key]) == 1 \
						or int((after[id] as Dictionary).get(key, 0)) != 1):
					found.append(breach(ID_GATE_VIEW, "article %d viewed went the wrong way" % id))
				elif str(key) != "viewed" and a[key] != (after[id] as Dictionary).get(key, null):
					found.append(breach(ID_GATE_VIEW, "article %d changed %s" % [id, str(key)]))
	if before.size() != after.size() or changed > 1:
		found.append(breach(ID_GATE_VIEW, "one open changed %d rows" % changed))
	var followed := NewsQuery.unread_followed_count(save, day)
	var expected := followed > 0 or not LeagueInterestEvent.unviewed(save, day).is_empty()
	if NewsQuery.has_unread(save, day) != expected:
		found.append(breach(ID_GATE_STOP, "has_unread drifted from its sources"))
	if ctx.has("stop") and (str(ctx.get("stop", "")) == "news") != expected:
		found.append(breach(ID_GATE_STOP, "the news stop drifted from has_unread"))
	if bool(ctx.get("auto", false)) and str(ctx.get("stop", "")) == "news" and str(ctx.get("lens", "")) != "following":
		found.append(breach(ID_GATE_STOP, "auto advance did not land on Following"))
	if bool(ctx.get("continue_cleared", false)) and NewsQuery.has_unread(save, day):
		found.append(breach(ID_GATE_STOP, "CONTINUE did not clear the unread sources"))
	if ctx.has("badge") and int(ctx.get("badge", -1)) != followed:
		found.append(breach(ID_GATE_VIEW, "the drawer badge drifted from unread"))
	var label := "99+" if followed > 99 else ("" if followed == 0 else str(followed))
	if ctx.has("badge_label") and str(ctx.get("badge_label", "")) != label:
		found.append(breach(ID_GATE_VIEW, "the drawer badge label drifted"))
	return found
