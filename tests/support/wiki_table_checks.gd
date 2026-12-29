class_name WikiTableChecks
extends RefCounted


const TABLE_IDS := {
	"team": ["team.squad", "team.academy", "team.lists", "team.transfers", "team.network",
		"team.pipeline", "team.wars", "team.finance", "team.scorers", "team.results",
		"team.fixtures"],
	"league": ["league.table", "league.honours", "league.scorers", "league.insim_scorers",
		"league.results"],
	"cup": ["cup.bracket", "cup.fixtures", "cup.results"],
	"player": ["player.log", "player.career", "player.transfers", "player.development"],
	"manager": ["manager.spells"],
}
const MULTI_BLOCK := ["team.lists", "cup.bracket"]


static func tables(t, page_kind: String, page: Dictionary) -> Dictionary:
	var out := {}
	var allowed: Array = TABLE_IDS.get(page_kind, [])
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) != "table":
			continue
		var table_id := str(block.get("table_id", ""))
		t.assert_ne(table_id, "", "a %s table has no table_id" % page_kind)
		t.assert_in(table_id, allowed,
			"%s is not an agreed %s table id" % [table_id, page_kind])
		if out.has(table_id):
			t.assert_true(MULTI_BLOCK.has(table_id),
				"%s repeated unexpectedly on the %s page" % [table_id, page_kind])
		out[table_id] = block
		assert_block(t, table_id, block)
	return out


static func assert_block(t, table_id: String, block: Dictionary) -> void:
	var cols: Array = block.get("cols", [])
	var col_ids: Array = block.get("col_ids", [])
	var sortable: Array = block.get("sortable", [])
	t.assert_eq(col_ids.size(), cols.size(), "%s col_ids do not align" % table_id)
	t.assert_eq(sortable.size(), cols.size(), "%s sortable flags do not align" % table_id)
	for i in range(cols.size()):
		var col_id := str(col_ids[i])
		if bool(sortable[i]):
			t.assert_ne(col_id, "", "%s has a sortable blank column id" % table_id)
	for row in block.get("rows", []):
		var keys: Variant = (row as Dictionary).get("sort_keys", null)
		t.assert_true(keys is Array, "%s row has no sort_keys" % table_id)
		t.assert_eq((keys as Array).size(), cols.size(), "%s row keys do not align" % table_id)


static func sorted_keys(t, block: Dictionary, col_id: String, dir: String,
		expect_natural: bool = true) -> Array:
	var table_id := str(block.get("table_id", ""))
	if expect_natural:
		t.assert_eq(str(WikiTableSort.next({}, [block], table_id, col_id).get("dir", "")), dir,
			"%s.%s did not declare its natural direction %s" % [table_id, col_id, dir])
	WikiTableSort.apply_blocks([block], {table_id: {"col": col_id, "dir": dir}})
	t.assert_eq(str(block.get("sort_col", "")), col_id, "%s.%s was not recorded" % [table_id, col_id])
	t.assert_eq(str(block.get("sort_dir", "")), dir,
		"%s.%s recorded the wrong direction" % [table_id, col_id])
	var idx := (block.get("col_ids", []) as Array).find(col_id)
	t.assert_gte(idx, 0, "%s has no %s column" % [table_id, col_id])
	var keys: Array = []
	for raw in block.get("rows", []):
		keys.append(WikiTableSort.row_key(raw, idx))
	var seen_empty := false
	var previous: Variant = null
	var sign := 1 if dir == "asc" else -1
	for key in keys:
		if WikiTableSort.is_empty(key):
			seen_empty = true
			continue
		t.assert_false(seen_empty, "%s.%s put a real value under an empty" % [table_id, col_id])
		if previous != null:
			t.assert_true(WikiTableSort.compare_keys(previous, key) * sign <= 0,
				"%s.%s is out of order for %s" % [table_id, col_id, dir])
		previous = key
	return keys
