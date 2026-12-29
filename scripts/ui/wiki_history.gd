class_name WikiHistory
extends RefCounted


static func club_transfer_blocks(club_id: String) -> Array:
	var spells := PlayerHistory.club_spells(club_id)
	if spells.is_empty():
		return []
	var rows: Array = []
	for spell in spells:
		rows.append({
			"cells": [
				str(spell.get("player_name", "")).to_upper(),
				FixtureCalendar.day_label(str(spell.get("from_date", ""))),
				FixtureCalendar.day_label(str(spell.get("to_date", ""))),
			],
			"sort_keys": [
				str(spell.get("player_name", "")),
				str(spell.get("from_date", "")),
				str(spell.get("to_date", "")),
			],
			"target": {"page": WikiModel.PLAYER, "id": str(spell.get("player_id", ""))},
		})
	return [
		{"k": "section", "text": "TRANSFERS"},
		{"k": "table", "table_id": "team.transfers", "cols": ["PLAYER", "FROM", "TO"],
			"col_ids": ["player", "from", "to"], "sortable": [true, true, true],
			"widths": [0.46, 0.27, 0.27], "text_cols": [0, 1, 2], "rows": rows},
	]


static func player_blocks(player_id: String) -> Array:
	var out: Array = []
	var lines := PlayerHistory.club_lines(player_id)
	if not lines.is_empty():
		out.append({"k": "section", "text": "CAREER BY CLUB"})
		var rows: Array = []
		for line in lines:
			var apps := int(line.get("apps", 0))
			var goals := int(line.get("goals", 0))
			var assists := int(line.get("assists", 0))
			rows.append({
				"cells": [
					str(line.get("club_name", "")).to_upper(),
					str(line.get("competition_id", "")),
					"SEASON %d" % (int(line.get("season_index", 0)) + 1),
					str(apps), str(goals), str(assists),
				],
				"sort_keys": [
					str(line.get("club_name", "")), str(line.get("competition_id", "")),
					int(line.get("season_index", 0)), apps, goals, assists,
				],
				"target": {"page": WikiModel.TEAM, "id": str(line.get("club_id", ""))},
			})
		out.append({
			"k": "table", "table_id": "player.career",
			"cols": ["CLUB", "COMP", "SEASON", "APPS", "GOALS", "ASSISTS"],
			"col_ids": ["club", "comp", "season", "apps", "goals", "assists"],
			"sortable": [true, true, true, true, true, true],
			"widths": [0.40, 0.14, 0.14, 0.10, 0.11, 0.11], "text_cols": [0, 1, 2], "rows": rows,
		})
	var spells := PlayerHistory.player_spells(player_id)
	if not spells.is_empty():
		out.append({"k": "section", "text": "TRANSFER HISTORY"})
		var rows: Array = []
		for spell in spells:
			var fee: Variant = spell.get("fee")
			var fee_text := "—"
			var fee_key: Variant = null
			if fee != null and int(fee) > 0:
				fee_text = MarketCurrency.format(int(fee))
				fee_key = int(fee)
			rows.append({
				"cells": [
					str(spell.get("club_name", "")).to_upper(),
					FixtureCalendar.day_label(str(spell.get("from_date", ""))),
					FixtureCalendar.day_label(str(spell.get("to_date", ""))),
					fee_text,
				],
				"sort_keys": [
					str(spell.get("club_name", "")),
					str(spell.get("from_date", "")),
					str(spell.get("to_date", "")),
					fee_key,
				],
				"target": {"page": WikiModel.TEAM, "id": str(spell.get("club_id", ""))},
			})
		out.append({
			"k": "table", "table_id": "player.transfers",
			"cols": ["CLUB", "FROM", "TO", "FEE"],
			"col_ids": ["club", "from", "to", "fee"],
			"sortable": [true, true, true, true],
			"widths": [0.40, 0.20, 0.20, 0.20], "text_cols": [0, 1, 2, 3], "rows": rows,
		})
	return out
