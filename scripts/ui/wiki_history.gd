class_name WikiHistory
extends RefCounted


static func player_spells(player_id: String) -> Array:
	if player_id == "" or not _has("player_history"):
		return []
	return PLDatabase.rows(
		"SELECT h.club_id, h.competition_id, h.from_date, h.to_date, "
		+ "COALESCE(c.name, h.club_id) AS club_name, "
		+ "(SELECT d.fee FROM deal d WHERE d.player_id = h.player_id "
		+ "AND d.from_club_id = h.club_id AND d.signed_on = h.to_date AND d.state = 'signed' "
		+ "ORDER BY d.rowid DESC LIMIT 1) AS fee "
		+ "FROM player_history h LEFT JOIN club c ON c.id = h.club_id "
		+ "WHERE h.player_id = ? AND h.kind = 'spell' "
		+ "ORDER BY h.from_date, h.id;", [player_id])


static func club_spells(club_id: String) -> Array:
	if club_id == "" or not _has("player_history"):
		return []
	return PLDatabase.rows(
		"SELECT h.player_id, h.from_date, h.to_date, p.name AS player_name, p.pos AS pos "
		+ "FROM player_history h JOIN player p ON p.id = h.player_id "
		+ "WHERE h.club_id = ? AND h.kind = 'spell' "
		+ "ORDER BY h.to_date DESC, p.name;", [club_id])


static func club_transfer_blocks(club_id: String) -> Array:
	var spells := club_spells(club_id)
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
			"target": {"page": WikiModel.PLAYER, "id": str(spell.get("player_id", ""))},
		})
	return [
		{"k": "section", "text": "TRANSFERS"},
		{"k": "table", "cols": ["PLAYER", "FROM", "TO"],
			"widths": [0.46, 0.27, 0.27], "text_cols": [0, 1, 2], "rows": rows},
	]


static func player_blocks(player_id: String) -> Array:
	var out: Array = []
	var lines := player_club_lines(player_id)
	if not lines.is_empty():
		out.append({"k": "section", "text": "CAREER BY CLUB"})
		var rows: Array = []
		for line in lines:
			rows.append({
				"cells": [
					str(line.get("club_name", "")).to_upper(),
					str(line.get("competition_id", "")),
					"SEASON %d" % (int(line.get("season_index", 0)) + 1),
					str(int(line.get("apps", 0))),
					str(int(line.get("goals", 0))),
					str(int(line.get("assists", 0))),
				],
				"target": {"page": WikiModel.TEAM, "id": str(line.get("club_id", ""))},
			})
		out.append({
			"k": "table", "cols": ["CLUB", "COMP", "SEASON", "APPS", "GOALS", "ASSISTS"],
			"widths": [0.40, 0.14, 0.14, 0.10, 0.11, 0.11], "text_cols": [0, 1, 2], "rows": rows,
		})
	var spells := player_spells(player_id)
	if not spells.is_empty():
		out.append({"k": "section", "text": "TRANSFER HISTORY"})
		var rows: Array = []
		for spell in spells:
			var fee: Variant = spell.get("fee")
			var fee_text := "—"
			if fee != null and int(fee) > 0:
				fee_text = MarketCurrency.format(int(fee))
			rows.append({
				"cells": [
					str(spell.get("club_name", "")).to_upper(),
					FixtureCalendar.day_label(str(spell.get("from_date", ""))),
					FixtureCalendar.day_label(str(spell.get("to_date", ""))),
					fee_text,
				],
				"target": {"page": WikiModel.TEAM, "id": str(spell.get("club_id", ""))},
			})
		out.append({
			"k": "table", "cols": ["CLUB", "FROM", "TO", "FEE"],
			"widths": [0.40, 0.20, 0.20, 0.20], "text_cols": [0, 1, 2, 3], "rows": rows,
		})
	return out


static func player_club_lines(player_id: String) -> Array:
	if player_id == "":
		return []
	var parts: Array = []
	if _has("league_player_stat"):
		parts.append(
			"SELECT club_id, competition_id, season_index, apps, goals, assists, yellow, red "
			+ "FROM league_player_stat WHERE player_id = ?")
	if _has("player_season_archive"):
		parts.append(
			"SELECT club_id, competition_id, season_index, apps, goals, assists, yellow, red "
			+ "FROM player_season_archive WHERE player_id = ?")
	if parts.is_empty():
		return []
	var rows := PLDatabase.rows(" UNION ALL ".join(parts) + " ORDER BY season_index, club_id;",
		[player_id, player_id])
	for row in rows:
		var club := PLDatabase.row("SELECT name, abbr FROM club WHERE id = ?;",
			[str(row.get("club_id", ""))])
		row["club_name"] = str(club.get("name", row.get("club_id", "")))
		row["club_abbr"] = str(club.get("abbr", ""))
	return rows


static func _has(table: String) -> bool:
	return not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?;", [table]).is_empty()
