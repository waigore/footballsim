class_name ClubLinks
extends RefCounted


const TABLE := "club_link"
const MULTI := "multi_club"
const AFFILIATION := "affiliation"
const PACT := "scouting_pact"
const KINDS := [MULTI, AFFILIATION, PACT]
const ACTIVE := "active"
const ENDED := "ended"
const ORIGINS := ["seed", "ai", "god"]
const FIELDS := ["kind", "group_name", "annual_fee", "sell_on_rate", "first_option",
	"loan_wage_parent", "max_pair_loans"]


static func available() -> bool:
	return PLDatabase.table_exists(TABLE)


static func read(link_id: String) -> Dictionary:
	if link_id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM club_link WHERE id = ?;", [link_id])


static func active() -> Array:
	if not available():
		return []
	return PLDatabase.rows("SELECT * FROM club_link WHERE status = 'active' ORDER BY id;")


static func for_club(club_id: String) -> Array:
	if club_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT * FROM club_link WHERE status = 'active' "
		+ "AND (parent_club_id = ? OR feeder_club_id = ?) ORDER BY kind, id;",
		[club_id, club_id])


static func between(a: String, b: String) -> Dictionary:
	if a == "" or b == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM club_link WHERE status = 'active' AND ((parent_club_id = ? "
		+ "AND feeder_club_id = ?) OR (parent_club_id = ? AND feeder_club_id = ?)) "
		+ "ORDER BY id LIMIT 1;", [a, b, b, a])


static func first_option_parent(feeder_id: String) -> String:
	if feeder_id == "" or not available():
		return ""
	var row := PLDatabase.row(
		"SELECT parent_club_id FROM club_link WHERE status = 'active' AND feeder_club_id = ? "
		+ "AND first_option = 1 ORDER BY annual_fee DESC, id LIMIT 1;", [feeder_id])
	return str(row.get("parent_club_id", ""))


static func pair_cap(a: String, b: String, fallback: int) -> int:
	var link := between(a, b)
	var cap := int(link.get("max_pair_loans", 0))
	if cap <= 0:
		return fallback
	return mini(cap, ceiling())


static func ceiling() -> int:
	return MarketRules.count("feeder", "max_pair_loans", 4)


static func pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func partner_set() -> Dictionary:
	var out := {}
	for row in active():
		out[pair_key(str(row.get("parent_club_id", "")), str(row.get("feeder_club_id", "")))] = true
	return out


static func defaults(kind: String) -> Dictionary:
	var kinds: Variant = MarketRules.section("feeder").get("kinds", {})
	var found: Variant = (kinds as Dictionary).get(kind, {}) if kinds is Dictionary else {}
	return (found as Dictionary).duplicate() if found is Dictionary else {}


static func validate(parent: String, feeder: String, fields: Dictionary,
		exclude: String = "") -> Dictionary:
	if parent == "" or feeder == "":
		return _fail("no_club", "a link needs two clubs")
	if parent == feeder:
		return _fail("self_link", "a club cannot link to itself")
	if _club(parent).is_empty() or _club(feeder).is_empty():
		return _fail("no_club", "a club in the link does not exist")
	var kind := str(fields.get("kind", ""))
	if not KINDS.has(kind):
		return _fail("kind", "the link kind is unknown")
	var existing := between(parent, feeder)
	if not existing.is_empty() and str(existing.get("id", "")) != exclude:
		return _fail("duplicate", "the two clubs already share an active link")
	if kind == AFFILIATION and reaches(feeder, parent, exclude):
		return _fail("cycle", "the affiliation would close a retainer loop")
	var loans := int(fields.get("max_pair_loans", 0))
	if loans < 0 or loans > ceiling():
		return _fail("loans", "the pair loan ceiling is off its band")
	if int(fields.get("annual_fee", 0)) < 0:
		return _fail("fee", "the retainer is negative")
	var sell_on := float(fields.get("sell_on_rate", 0.0))
	if sell_on < 0.0 or sell_on > 0.5:
		return _fail("sell_on", "the sell-on rate is off its band")
	if int(fields.get("loan_wage_parent", 0)) < 0 or int(fields.get("loan_wage_parent", 0)) > 100:
		return _fail("wage_share", "the parent wage share is off its band")
	return {"ok": true, "code": "ok", "detail": ""}


static func reaches(from: String, to: String, exclude: String = "") -> bool:
	var edges := {}
	for row in PLDatabase.rows(
			"SELECT id, parent_club_id, feeder_club_id FROM club_link WHERE status = 'active' "
			+ "AND kind = 'affiliation' ORDER BY id;"):
		if str(row.get("id", "")) == exclude:
			continue
		var parent := str(row.get("parent_club_id", ""))
		var next: Array = edges.get(parent, [])
		next.append(str(row.get("feeder_club_id", "")))
		edges[parent] = next
	var seen := {from: true}
	var queue: Array = [from]
	while not queue.is_empty():
		var here := str(queue.pop_front())
		if here == to:
			return true
		for next in edges.get(here, []):
			if seen.has(str(next)):
				continue
			seen[str(next)] = true
			queue.append(str(next))
	return false


static func forge(parent: String, feeder: String, kind: String, fields: Dictionary,
		date: String, origin: String = "god") -> Dictionary:
	if not available():
		return _fail("no_table", "the save holds no link table")
	var merged := defaults(kind)
	merged.merge(fields, true)
	merged["kind"] = kind
	var check := validate(parent, feeder, merged)
	if not bool(check.get("ok", false)):
		return check
	var count := int(PLDatabase.row("SELECT COUNT(*) AS n FROM club_link;").get("n", 0))
	var link_id := "link:%s:%s:%d" % [parent, feeder, count + 1]
	if not PLDatabase.execute(
			"INSERT INTO club_link (id, parent_club_id, feeder_club_id, kind, group_name, "
			+ "annual_fee, sell_on_rate, first_option, loan_wage_parent, max_pair_loans, origin, "
			+ "status, created_on, ended_on) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'active', ?, '');",
			[link_id, parent, feeder, kind, str(merged.get("group_name", "")),
			 int(merged.get("annual_fee", 0)), float(merged.get("sell_on_rate", 0.0)),
			 1 if int(merged.get("first_option", 0)) != 0 else 0,
			 int(merged.get("loan_wage_parent", 0)), int(merged.get("max_pair_loans", 0)),
			 origin if ORIGINS.has(origin) else "god", date]):
		return _fail("could_not_write", "the link was not written")
	return {"ok": true, "code": "ok", "detail": "", "link": link_id}


static func edit(link_id: String, fields: Dictionary) -> Dictionary:
	var link := read(link_id)
	if link.is_empty() or str(link.get("status", "")) != ACTIVE:
		return _fail("no_link", "the link is not active")
	var merged := link.duplicate()
	for key in FIELDS:
		if fields.has(key):
			merged[key] = fields[key]
	var check := validate(str(link.get("parent_club_id", "")),
		str(link.get("feeder_club_id", "")), merged, link_id)
	if not bool(check.get("ok", false)):
		return check
	PLDatabase.execute(
		"UPDATE club_link SET kind = ?, group_name = ?, annual_fee = ?, sell_on_rate = ?, "
		+ "first_option = ?, loan_wage_parent = ?, max_pair_loans = ?, origin = 'god' WHERE id = ?;",
		[str(merged.get("kind", "")), str(merged.get("group_name", "")),
		 int(merged.get("annual_fee", 0)), float(merged.get("sell_on_rate", 0.0)),
		 1 if int(merged.get("first_option", 0)) != 0 else 0,
		 int(merged.get("loan_wage_parent", 0)), int(merged.get("max_pair_loans", 0)), link_id])
	return {"ok": true, "code": "ok", "detail": "", "link": link_id}


static func end(link_id: String, date: String) -> Dictionary:
	var link := read(link_id)
	if link.is_empty() or str(link.get("status", "")) != ACTIVE:
		return _fail("no_link", "the link is not active")
	PLDatabase.execute("UPDATE club_link SET status = 'ended', ended_on = ? WHERE id = ?;",
		[date, link_id])
	return {"ok": true, "code": "ok", "detail": "", "link": link_id}


static func _club(club_id: String) -> Dictionary:
	return PLDatabase.row("SELECT id, country FROM club WHERE id = ?;", [club_id])


static func _fail(code: String, detail: String) -> Dictionary:
	return {"ok": false, "code": code, "detail": detail}
