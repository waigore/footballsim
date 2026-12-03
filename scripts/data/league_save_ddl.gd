class_name LeagueSaveDdl
extends RefCounted

const SIDE_COLUMNS := [
	"home_played", "home_won", "home_drawn", "home_lost", "home_gf", "home_ga",
	"away_played", "away_won", "away_drawn", "away_lost", "away_gf", "away_ga",
]

const SEASON_TABLES := [
	"league_fixture", "league_table", "league_player_stat", "cup_round", "cup_tie",
	"season_archive", "player_season_archive", "player_history", "player_contract",
	"player_condition", "uefa_club_coefficient", "uefa_association_coefficient",
	"uefa_honours", "uefa_access_binding",
]

const TABLES := [
	"CREATE TABLE IF NOT EXISTS save_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);",
	"CREATE TABLE IF NOT EXISTS save_competition (competition_id TEXT PRIMARY KEY, "
	+ "active INTEGER NOT NULL DEFAULT 1, position INTEGER NOT NULL DEFAULT 0);",
	"CREATE TABLE IF NOT EXISTS league_interest (club_id TEXT PRIMARY KEY);",
	"CREATE TABLE IF NOT EXISTS cup_round (competition_id TEXT NOT NULL, "
	+ "round_id TEXT NOT NULL, position INTEGER NOT NULL DEFAULT 0, "
	+ "status TEXT NOT NULL DEFAULT 'open', PRIMARY KEY (competition_id, round_id));",
	"CREATE TABLE IF NOT EXISTS cup_tie (competition_id TEXT NOT NULL, "
	+ "round_id TEXT NOT NULL, tie_index INTEGER NOT NULL, "
	+ "home_club_id TEXT NOT NULL, away_club_id TEXT NOT NULL, "
	+ "winner_club_id TEXT NOT NULL DEFAULT '', home_goals INTEGER NOT NULL DEFAULT 0, "
	+ "away_goals INTEGER NOT NULL DEFAULT 0, pens_home INTEGER NOT NULL DEFAULT -1, "
	+ "pens_away INTEGER NOT NULL DEFAULT -1, extra_time INTEGER NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (competition_id, round_id, tie_index));",
	"CREATE TABLE IF NOT EXISTS league_fixture (id TEXT PRIMARY KEY, "
	+ "competition_id TEXT NOT NULL DEFAULT '', matchday INTEGER NOT NULL, "
	+ "kickoff TEXT NOT NULL, kickoff_time TEXT NOT NULL DEFAULT '', "
	+ "home_club_id TEXT NOT NULL, away_club_id TEXT NOT NULL, "
	+ "home_goals INTEGER NOT NULL DEFAULT 0, away_goals INTEGER NOT NULL DEFAULT 0, "
	+ "status TEXT NOT NULL DEFAULT 'pending', watched INTEGER NOT NULL DEFAULT 0, "
	+ "suggested INTEGER NOT NULL DEFAULT 0, stage TEXT NOT NULL DEFAULT '', "
	+ "leg INTEGER NOT NULL DEFAULT 0, extra_time INTEGER NOT NULL DEFAULT 0, "
	+ "pens_home INTEGER NOT NULL DEFAULT -1, pens_away INTEGER NOT NULL DEFAULT -1, "
	+ "tie_winner TEXT NOT NULL DEFAULT '', result_kind TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS league_table (club_id TEXT NOT NULL, "
	+ "competition_id TEXT NOT NULL DEFAULT '', "
	+ "played INTEGER NOT NULL DEFAULT 0, won INTEGER NOT NULL DEFAULT 0, "
	+ "drawn INTEGER NOT NULL DEFAULT 0, lost INTEGER NOT NULL DEFAULT 0, "
	+ "gf INTEGER NOT NULL DEFAULT 0, ga INTEGER NOT NULL DEFAULT 0, "
	+ "points INTEGER NOT NULL DEFAULT 0, "
	+ "home_played INTEGER NOT NULL DEFAULT 0, home_won INTEGER NOT NULL DEFAULT 0, "
	+ "home_drawn INTEGER NOT NULL DEFAULT 0, home_lost INTEGER NOT NULL DEFAULT 0, "
	+ "home_gf INTEGER NOT NULL DEFAULT 0, home_ga INTEGER NOT NULL DEFAULT 0, "
	+ "away_played INTEGER NOT NULL DEFAULT 0, away_won INTEGER NOT NULL DEFAULT 0, "
	+ "away_drawn INTEGER NOT NULL DEFAULT 0, away_lost INTEGER NOT NULL DEFAULT 0, "
	+ "away_gf INTEGER NOT NULL DEFAULT 0, away_ga INTEGER NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (club_id, competition_id));",
	"CREATE TABLE IF NOT EXISTS match_event (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "fixture_id TEXT NOT NULL, minute INTEGER NOT NULL, kind TEXT NOT NULL, "
	+ "player_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL DEFAULT '', "
	+ "detail TEXT NOT NULL DEFAULT '', penalty INTEGER NOT NULL DEFAULT 0, "
	+ "second_yellow INTEGER NOT NULL DEFAULT 0, "
	+ "own_goal INTEGER NOT NULL DEFAULT 0);",
	"CREATE TABLE IF NOT EXISTS league_player_stat (player_id TEXT NOT NULL, "
	+ "competition_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, "
	+ "apps INTEGER NOT NULL DEFAULT 0, goals INTEGER NOT NULL DEFAULT 0, "
	+ "assists INTEGER NOT NULL DEFAULT 0, yellow INTEGER NOT NULL DEFAULT 0, "
	+ "red INTEGER NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (player_id, competition_id, club_id));",
	"CREATE TABLE IF NOT EXISTS league_absence (player_id TEXT NOT NULL, "
	+ "competition_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL, kind TEXT NOT NULL, "
	+ "grade TEXT NOT NULL DEFAULT '', days_left INTEGER NOT NULL DEFAULT 0, "
	+ "matches_left INTEGER NOT NULL DEFAULT 0, started_on TEXT NOT NULL DEFAULT '', "
	+ "due_on TEXT NOT NULL DEFAULT '', rate REAL NOT NULL DEFAULT 1.0, "
	+ "PRIMARY KEY (player_id, competition_id));",
	"CREATE TABLE IF NOT EXISTS league_discipline (player_id TEXT NOT NULL, "
	+ "competition_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL, "
	+ "yellows INTEGER NOT NULL DEFAULT 0, yellow_mark INTEGER NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (player_id, competition_id));",
	"CREATE TABLE IF NOT EXISTS goal_highlight (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "fixture_id TEXT NOT NULL, goal_index INTEGER NOT NULL, "
	+ "match_event_id INTEGER NOT NULL DEFAULT 0, minute INTEGER NOT NULL DEFAULT 0, "
	+ "club_id TEXT NOT NULL DEFAULT '', scorer_id TEXT NOT NULL DEFAULT '', "
	+ "scorer_name TEXT NOT NULL DEFAULT '', assist_id TEXT NOT NULL DEFAULT '', "
	+ "assist_name TEXT NOT NULL DEFAULT '', commentary TEXT NOT NULL DEFAULT '', "
	+ "source TEXT NOT NULL DEFAULT 'auto', codec TEXT NOT NULL DEFAULT '', "
	+ "version INTEGER NOT NULL DEFAULT 0, home_club_id TEXT NOT NULL DEFAULT '', "
	+ "away_club_id TEXT NOT NULL DEFAULT '', bytes BLOB, "
	+ "penalty INTEGER NOT NULL DEFAULT 0, own_goal INTEGER NOT NULL DEFAULT 0, "
	+ "UNIQUE(fixture_id, goal_index));",
	"CREATE TABLE IF NOT EXISTS season_archive (season_index INTEGER NOT NULL, "
	+ "competition_id TEXT NOT NULL, club_id TEXT NOT NULL, "
	+ "club_name TEXT NOT NULL DEFAULT '', position INTEGER NOT NULL DEFAULT 0, "
	+ "played INTEGER NOT NULL DEFAULT 0, won INTEGER NOT NULL DEFAULT 0, "
	+ "drawn INTEGER NOT NULL DEFAULT 0, lost INTEGER NOT NULL DEFAULT 0, "
	+ "gf INTEGER NOT NULL DEFAULT 0, ga INTEGER NOT NULL DEFAULT 0, "
	+ "points INTEGER NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (season_index, competition_id, club_id));",
	"CREATE TABLE IF NOT EXISTS player_season_archive (season_index INTEGER NOT NULL, "
	+ "player_id TEXT NOT NULL, player_name TEXT NOT NULL DEFAULT '', "
	+ "competition_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL, "
	+ "apps INTEGER NOT NULL DEFAULT 0, goals INTEGER NOT NULL DEFAULT 0, "
	+ "assists INTEGER NOT NULL DEFAULT 0, yellow INTEGER NOT NULL DEFAULT 0, "
	+ "red INTEGER NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (season_index, player_id, competition_id, club_id));",
	"CREATE TABLE IF NOT EXISTS player_history (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "player_id TEXT NOT NULL, season_index INTEGER NOT NULL, "
	+ "club_id TEXT NOT NULL DEFAULT '', competition_id TEXT NOT NULL DEFAULT '', "
	+ "kind TEXT NOT NULL DEFAULT 'spell', from_date TEXT NOT NULL DEFAULT '', "
	+ "to_date TEXT NOT NULL DEFAULT '', "
	+ "UNIQUE (player_id, season_index, club_id, kind));",
	"CREATE TABLE IF NOT EXISTS player_contract (player_id TEXT NOT NULL, "
	+ "club_id TEXT NOT NULL, season_index INTEGER NOT NULL DEFAULT 0, "
	+ "start_date TEXT NOT NULL, end_date TEXT NOT NULL, "
	+ "wage INTEGER NOT NULL DEFAULT 0, signing_bonus INTEGER NOT NULL DEFAULT 0, "
	+ "agent_fee INTEGER NOT NULL DEFAULT 0, release_clause INTEGER NOT NULL DEFAULT 0, "
	+ "option_years INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'active', "
	+ "deal_id TEXT NOT NULL DEFAULT '', declined INTEGER NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (player_id, start_date));",
	"CREATE TABLE IF NOT EXISTS player_condition (player_id TEXT PRIMARY KEY, "
	+ "condition REAL NOT NULL DEFAULT 1.0, updated_on TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS club_finance (club_id TEXT PRIMARY KEY, "
	+ "cash INTEGER NOT NULL DEFAULT 0, reputation INTEGER NOT NULL DEFAULT 0, "
	+ "revenue_base INTEGER NOT NULL DEFAULT 0, wage_budget INTEGER NOT NULL DEFAULT 0, "
	+ "in_arrears INTEGER NOT NULL DEFAULT 0, ffp_state TEXT NOT NULL DEFAULT '', "
	+ "updated_on TEXT NOT NULL DEFAULT '', season_index INTEGER NOT NULL DEFAULT 0);",
	"CREATE TABLE IF NOT EXISTS club_ledger (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '', "
	+ "club_id TEXT NOT NULL, kind TEXT NOT NULL, amount INTEGER NOT NULL DEFAULT 0, "
	+ "counterparty TEXT NOT NULL DEFAULT '', player_id TEXT NOT NULL DEFAULT '', "
	+ "deal_id TEXT NOT NULL DEFAULT '', amortisation INTEGER NOT NULL DEFAULT 0);",
	"CREATE TABLE IF NOT EXISTS amort_schedule (deal_id TEXT NOT NULL, "
	+ "club_id TEXT NOT NULL, player_id TEXT NOT NULL, season_index INTEGER NOT NULL, "
	+ "amount INTEGER NOT NULL, posted INTEGER NOT NULL DEFAULT 0, "
	+ "voided INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (deal_id, season_index));",
	"CREATE TABLE IF NOT EXISTS deal (id TEXT PRIMARY KEY, "
	+ "kind TEXT NOT NULL DEFAULT 'permanent', season_index INTEGER NOT NULL DEFAULT 0, "
	+ "state TEXT NOT NULL DEFAULT 'proposed', from_club_id TEXT NOT NULL DEFAULT '', "
	+ "to_club_id TEXT NOT NULL, player_id TEXT NOT NULL, fee INTEGER NOT NULL DEFAULT 0, "
	+ "wage INTEGER NOT NULL DEFAULT 0, signing_bonus INTEGER NOT NULL DEFAULT 0, "
	+ "agent_fee INTEGER NOT NULL DEFAULT 0, years INTEGER NOT NULL DEFAULT 1, "
	+ "sell_on REAL NOT NULL DEFAULT 0, window_id TEXT NOT NULL DEFAULT '', "
	+ "reason TEXT NOT NULL DEFAULT '', god TEXT NOT NULL DEFAULT '', "
	+ "opened_on TEXT NOT NULL DEFAULT '', signed_on TEXT NOT NULL DEFAULT '', "
	+ "clears_on TEXT NOT NULL DEFAULT '', deal_terms TEXT NOT NULL DEFAULT '{}', "
	+ "war_id TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS deal_event (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "deal_id TEXT NOT NULL, date TEXT NOT NULL DEFAULT '', state TEXT NOT NULL, "
	+ "reason TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS player_registration (player_id TEXT NOT NULL, "
	+ "competition_id TEXT NOT NULL, club_id TEXT NOT NULL DEFAULT '', "
	+ "kind TEXT NOT NULL DEFAULT 'permanent', state TEXT NOT NULL DEFAULT 'registered', "
	+ "reason TEXT NOT NULL DEFAULT '', deal_id TEXT NOT NULL DEFAULT '', "
	+ "season_index INTEGER NOT NULL DEFAULT 0, u21_exempt INTEGER NOT NULL DEFAULT 0, "
	+ "homegrown_club_id TEXT NOT NULL DEFAULT '', association TEXT NOT NULL DEFAULT '', "
	+ "permit_state TEXT NOT NULL DEFAULT 'ok', permit_reason TEXT NOT NULL DEFAULT '', "
	+ "PRIMARY KEY (player_id, competition_id));",
	"CREATE TABLE IF NOT EXISTS player_loan (id TEXT PRIMARY KEY, "
	+ "player_id TEXT NOT NULL, parent_club_id TEXT NOT NULL, "
	+ "loanee_club_id TEXT NOT NULL, season_index INTEGER NOT NULL DEFAULT 0, "
	+ "start_date TEXT NOT NULL DEFAULT '', end_date TEXT NOT NULL DEFAULT '', "
	+ "wage_parent INTEGER NOT NULL DEFAULT 0, wage_loanee INTEGER NOT NULL DEFAULT 0, "
	+ "fee INTEGER NOT NULL DEFAULT 0, option_kind TEXT NOT NULL DEFAULT 'none', "
	+ "buy_fee INTEGER NOT NULL DEFAULT 0, trigger_kind TEXT NOT NULL DEFAULT '', "
	+ "trigger_value TEXT NOT NULL DEFAULT '', years INTEGER NOT NULL DEFAULT 3, "
	+ "status TEXT NOT NULL DEFAULT 'active', "
	+ "deal_id TEXT NOT NULL DEFAULT '', returned_on TEXT NOT NULL DEFAULT '', "
	+ "return_reason TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS market_news (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '', "
	+ "kind TEXT NOT NULL, deal_id TEXT NOT NULL DEFAULT '', "
	+ "player_id TEXT NOT NULL DEFAULT '', from_club_id TEXT NOT NULL DEFAULT '', "
	+ "to_club_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL DEFAULT '', "
	+ "war_id TEXT NOT NULL DEFAULT '', points INTEGER NOT NULL DEFAULT 0, "
	+ "dedupe_key TEXT NOT NULL DEFAULT '', "
	+ "UNIQUE (dedupe_key));",
	"CREATE TABLE IF NOT EXISTS market_war (id TEXT PRIMARY KEY, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, player_id TEXT NOT NULL, "
	+ "from_club_id TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL DEFAULT 'permanent', "
	+ "window_id TEXT NOT NULL DEFAULT '', country TEXT NOT NULL DEFAULT '', "
	+ "opens_on TEXT NOT NULL DEFAULT '', closes_on TEXT NOT NULL DEFAULT '', "
	+ "state TEXT NOT NULL DEFAULT 'open', winner_bid_id TEXT NOT NULL DEFAULT '', "
	+ "winner_deal_id TEXT NOT NULL DEFAULT '', ask INTEGER NOT NULL DEFAULT 0, "
	+ "god TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS market_bid (id TEXT PRIMARY KEY, "
	+ "war_id TEXT NOT NULL, buyer_id TEXT NOT NULL, fee INTEGER NOT NULL DEFAULT 0, "
	+ "wage INTEGER NOT NULL DEFAULT 0, years INTEGER NOT NULL DEFAULT 1, "
	+ "agent_fee INTEGER NOT NULL DEFAULT 0, signing_bonus INTEGER NOT NULL DEFAULT 0, "
	+ "sell_on REAL NOT NULL DEFAULT 0, loan_fee INTEGER NOT NULL DEFAULT 0, "
	+ "obligation_kind TEXT NOT NULL DEFAULT 'none', buy_fee INTEGER NOT NULL DEFAULT 0, "
	+ "clause_met INTEGER NOT NULL DEFAULT 0, state TEXT NOT NULL DEFAULT 'active', "
	+ "reason TEXT NOT NULL DEFAULT '', opened_on TEXT NOT NULL DEFAULT '', "
	+ "updated_on TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS market_war_event (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "war_id TEXT NOT NULL, date TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, "
	+ "bidder_id TEXT NOT NULL DEFAULT '', detail TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS market_war_block (player_id TEXT NOT NULL, "
	+ "window_id TEXT NOT NULL DEFAULT '', war_id TEXT NOT NULL DEFAULT '', "
	+ "date TEXT NOT NULL DEFAULT '', PRIMARY KEY (player_id, window_id));",
	"CREATE TABLE IF NOT EXISTS season_penalty (club_id TEXT NOT NULL, "
	+ "competition_id TEXT NOT NULL, season_index INTEGER NOT NULL, "
	+ "points INTEGER NOT NULL DEFAULT 0, reason TEXT NOT NULL DEFAULT '', "
	+ "booked_on TEXT NOT NULL DEFAULT '', applied INTEGER NOT NULL DEFAULT 0, "
	+ "voided INTEGER NOT NULL DEFAULT 0, voided_on TEXT NOT NULL DEFAULT '', "
	+ "god TEXT NOT NULL DEFAULT '', "
	+ "PRIMARY KEY (club_id, competition_id, season_index));",
	"CREATE TABLE IF NOT EXISTS market_shed (player_id TEXT PRIMARY KEY, "
	+ "club_id TEXT NOT NULL DEFAULT '', competition_id TEXT NOT NULL DEFAULT '', "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS subsequent_submission (player_id TEXT NOT NULL, "
	+ "competition_id TEXT NOT NULL, club_id TEXT NOT NULL DEFAULT '', "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '', "
	+ "PRIMARY KEY (player_id, competition_id));",
	"CREATE TABLE IF NOT EXISTS market_event (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "date TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, club_id TEXT NOT NULL DEFAULT '', "
	+ "player_id TEXT NOT NULL DEFAULT '', detail TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS uefa_club_coefficient (season_index INTEGER NOT NULL, "
	+ "club_id TEXT NOT NULL, association TEXT NOT NULL DEFAULT '', "
	+ "match_points REAL NOT NULL DEFAULT 0, bonus REAL NOT NULL DEFAULT 0, "
	+ "minimum REAL NOT NULL DEFAULT 0, total REAL NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (season_index, club_id));",
	"CREATE TABLE IF NOT EXISTS uefa_association_coefficient (season_index INTEGER NOT NULL, "
	+ "association TEXT NOT NULL, club_points REAL NOT NULL DEFAULT 0, "
	+ "clubs_entered INTEGER NOT NULL DEFAULT 0, coefficient REAL NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (season_index, association));",
	"CREATE TABLE IF NOT EXISTS uefa_honours (season_index INTEGER NOT NULL, "
	+ "competition_id TEXT NOT NULL, winner_club_id TEXT NOT NULL DEFAULT '', "
	+ "runner_up_club_id TEXT NOT NULL DEFAULT '', "
	+ "PRIMARY KEY (season_index, competition_id));",
	"CREATE TABLE IF NOT EXISTS uefa_access_binding (effective_season INTEGER NOT NULL, "
	+ "competition_id TEXT NOT NULL, association TEXT NOT NULL, round_id TEXT NOT NULL, "
	+ "slots INTEGER NOT NULL DEFAULT 0, source TEXT NOT NULL DEFAULT 'base', "
	+ "slot_kind TEXT NOT NULL DEFAULT 'place', "
	+ "PRIMARY KEY (effective_season, competition_id, association, round_id, source));",
]

const INDEXES := [
	"CREATE INDEX IF NOT EXISTS league_fixture_kickoff_idx ON league_fixture (kickoff);",
	"CREATE INDEX IF NOT EXISTS league_fixture_comp_idx ON league_fixture (competition_id);",
	"CREATE INDEX IF NOT EXISTS match_event_fixture_idx ON match_event (fixture_id);",
	"CREATE INDEX IF NOT EXISTS goal_highlight_fixture_idx ON goal_highlight (fixture_id);",
	"CREATE INDEX IF NOT EXISTS cup_tie_round_idx ON cup_tie (competition_id, round_id);",
	"CREATE INDEX IF NOT EXISTS player_contract_club_idx ON player_contract (club_id, status);",
	"CREATE INDEX IF NOT EXISTS club_ledger_club_idx ON club_ledger (club_id, season_index);",
	"CREATE INDEX IF NOT EXISTS club_ledger_season_idx ON club_ledger (season_index, date);",
	"CREATE INDEX IF NOT EXISTS amort_schedule_due_idx "
	+ "ON amort_schedule (club_id, season_index, posted, voided);",
	"CREATE INDEX IF NOT EXISTS deal_player_idx ON deal (player_id, state);",
	"CREATE INDEX IF NOT EXISTS deal_event_deal_idx ON deal_event (deal_id);",
	"CREATE INDEX IF NOT EXISTS player_registration_club_idx ON player_registration (club_id, state);",
	"CREATE INDEX IF NOT EXISTS player_loan_player_idx ON player_loan (player_id, status);",
	"CREATE INDEX IF NOT EXISTS player_loan_parent_idx ON player_loan (parent_club_id, season_index);",
	"CREATE INDEX IF NOT EXISTS player_loan_loanee_idx ON player_loan (loanee_club_id, season_index);",
	"CREATE INDEX IF NOT EXISTS season_penalty_club_idx ON season_penalty (club_id, season_index);",
	"CREATE INDEX IF NOT EXISTS market_war_player_idx ON market_war (player_id, state);",
	"CREATE INDEX IF NOT EXISTS market_war_state_idx ON market_war (state, closes_on);",
	"CREATE UNIQUE INDEX IF NOT EXISTS market_war_live_idx ON market_war (player_id) "
	+ "WHERE state = 'open';",
	"CREATE INDEX IF NOT EXISTS market_bid_war_idx ON market_bid (war_id, state);",
	"CREATE INDEX IF NOT EXISTS market_bid_buyer_idx ON market_bid (buyer_id, state);",
	"CREATE INDEX IF NOT EXISTS market_war_event_war_idx ON market_war_event (war_id);",
	"CREATE INDEX IF NOT EXISTS market_war_block_player_idx ON market_war_block (player_id);",
	"CREATE INDEX IF NOT EXISTS uefa_club_coefficient_season_idx "
	+ "ON uefa_club_coefficient (season_index, association);",
	"CREATE INDEX IF NOT EXISTS uefa_access_binding_season_idx "
	+ "ON uefa_access_binding (effective_season, competition_id);",
]


static func create_sql(name: String) -> String:
	for sql in TABLES:
		if "CREATE TABLE IF NOT EXISTS %s (" % name in sql:
			return sql
	return ""


static func player_stat_table() -> String:
	return create_sql("league_player_stat")
