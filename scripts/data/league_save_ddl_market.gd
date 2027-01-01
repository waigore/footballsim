class_name LeagueSaveDdlMarket
extends RefCounted

const TABLES := [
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
	+ "war_id TEXT NOT NULL DEFAULT '', rationale TEXT NOT NULL DEFAULT '{}');",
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
	+ "return_reason TEXT NOT NULL DEFAULT '', rationale TEXT NOT NULL DEFAULT '{}');",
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
	+ "updated_on TEXT NOT NULL DEFAULT '', rationale TEXT NOT NULL DEFAULT '{}');",
	"CREATE TABLE IF NOT EXISTS market_war_event (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "war_id TEXT NOT NULL, date TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, "
	+ "bidder_id TEXT NOT NULL DEFAULT '', detail TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS market_war_block (player_id TEXT NOT NULL, "
	+ "window_id TEXT NOT NULL DEFAULT '', war_id TEXT NOT NULL DEFAULT '', "
	+ "date TEXT NOT NULL DEFAULT '', PRIMARY KEY (player_id, window_id));",
	"CREATE TABLE IF NOT EXISTS market_shed (player_id TEXT PRIMARY KEY, "
	+ "club_id TEXT NOT NULL DEFAULT '', competition_id TEXT NOT NULL DEFAULT '', "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS market_event (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "date TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, club_id TEXT NOT NULL DEFAULT '', "
	+ "player_id TEXT NOT NULL DEFAULT '', detail TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS subsequent_submission (player_id TEXT NOT NULL, "
	+ "competition_id TEXT NOT NULL, club_id TEXT NOT NULL DEFAULT '', "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '', "
		+ "PRIMARY KEY (player_id, competition_id));",
	"CREATE TABLE IF NOT EXISTS club_link (id TEXT PRIMARY KEY, "
	+ "parent_club_id TEXT NOT NULL, feeder_club_id TEXT NOT NULL, "
	+ "kind TEXT NOT NULL DEFAULT 'affiliation', group_name TEXT NOT NULL DEFAULT '', "
	+ "annual_fee INTEGER NOT NULL DEFAULT 0, sell_on_rate REAL NOT NULL DEFAULT 0, "
	+ "first_option INTEGER NOT NULL DEFAULT 0, loan_wage_parent INTEGER NOT NULL DEFAULT 0, "
	+ "max_pair_loans INTEGER NOT NULL DEFAULT 0, origin TEXT NOT NULL DEFAULT 'seed', "
	+ "status TEXT NOT NULL DEFAULT 'active', created_on TEXT NOT NULL DEFAULT '', "
	+ "ended_on TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS player_residency (player_id TEXT NOT NULL, "
	+ "association TEXT NOT NULL, days INTEGER NOT NULL DEFAULT 0, "
	+ "threshold_days INTEGER NOT NULL DEFAULT 0, checked_on TEXT NOT NULL DEFAULT '', "
	+ "granted_on TEXT NOT NULL DEFAULT '', nationality TEXT NOT NULL DEFAULT '', "
	+ "PRIMARY KEY (player_id, association));",
	"CREATE TABLE IF NOT EXISTS deal_loan_back (deal_id TEXT PRIMARY KEY, "
	+ "loan_id TEXT NOT NULL, player_id TEXT NOT NULL, buyer_club_id TEXT NOT NULL, "
	+ "seller_club_id TEXT NOT NULL, until TEXT NOT NULL DEFAULT '', "
	+ "created_on TEXT NOT NULL DEFAULT '');",
]

const INDEXES := [
	"CREATE INDEX IF NOT EXISTS deal_player_idx ON deal (player_id, state);",
	"CREATE INDEX IF NOT EXISTS deal_event_deal_idx ON deal_event (deal_id);",
	"CREATE INDEX IF NOT EXISTS player_registration_club_idx ON player_registration (club_id, state);",
	"CREATE INDEX IF NOT EXISTS player_loan_player_idx ON player_loan (player_id, status);",
	"CREATE INDEX IF NOT EXISTS player_loan_parent_idx ON player_loan (parent_club_id, season_index);",
	"CREATE INDEX IF NOT EXISTS player_loan_loanee_idx ON player_loan (loanee_club_id, season_index);",
	"CREATE INDEX IF NOT EXISTS market_war_player_idx ON market_war (player_id, state);",
	"CREATE INDEX IF NOT EXISTS market_war_state_idx ON market_war (state, closes_on);",
	"CREATE UNIQUE INDEX IF NOT EXISTS market_war_live_idx ON market_war (player_id) "
	+ "WHERE state = 'open';",
	"CREATE INDEX IF NOT EXISTS market_bid_war_idx ON market_bid (war_id, state);",
	"CREATE INDEX IF NOT EXISTS market_bid_buyer_idx ON market_bid (buyer_id, state);",
	"CREATE INDEX IF NOT EXISTS market_war_event_war_idx ON market_war_event (war_id);",
	"CREATE INDEX IF NOT EXISTS market_war_block_player_idx ON market_war_block (player_id);",
	"CREATE INDEX IF NOT EXISTS club_link_parent_idx ON club_link (parent_club_id, status);",
	"CREATE INDEX IF NOT EXISTS club_link_feeder_idx ON club_link (feeder_club_id, status);",
]
