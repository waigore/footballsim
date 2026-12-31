class_name NewsCopyTransfer
extends RefCounted


const DEAL_KINDS := ["signed", "forced", "war_resolved"]
const WITHDRAWN_KINDS := ["bid_withdrawn"]
const BID_KINDS := ["interest_open", "bid_raised", "rumour"]
const UNREGISTERED_KINDS := ["unregistered"]
const FAIL_KINDS := ["failed", "blocked", "war_blocked", "war_collapsed"]
const OTHER_KINDS := ["loan", "loan_converted", "loan_option", "loan_recall",
	"loan_expiry", "shed", "relisted", "released", "ffp_embargo", "ffp_lift",
	"ffp_book", "ffp_clear", "link_affiliation_formed", "link_affiliation_ended",
	"link_pact_formed", "link_pact_ended", "promoted"]

const GENERIC := [
	"The latest transfer update has been recorded in the club's official files.",
	"The details of the move are held in the saved transfer record for later review.",
	"The next club update will show how the transfer picture develops from here.",
]

const FAMILIES := {
	"deal": {
		"heads": [
			"{player} JOINS {to} FROM {from}",
			"{to} COMPLETE SIGNING OF {player}",
			"{player} COMPLETES {to} TRANSFER",
			"{player} SEALS MOVE TO {to}",
			"{to} COMPLETE TRANSFER SIGNING",
		],
		"decks": [
			"{player} has completed a move from {from} to {to} in a deal now marked {status}.",
			"{to} have completed the signing of {player} for {fee}, with the move now marked {status}.",
			"{player} has joined {to}, with the move from {from} confirmed as {status}.",
			"{to} have wrapped up a deal for {player} with the transfer now recorded.",
		],
		"paras": [
			[
				"{player} has completed a move from {from} to {to}, giving {to} a new addition ahead of the next matchday.",
				"{to} have completed the signing of {player}, with the deal from {from} now recorded as {status}.",
				"{player} has joined {to} in a transfer confirmed on the latest club update.",
			],
			[
				"The move carries a fee of {fee} and stands with the status {status} in the club's records.",
				"{to} agreed terms worth {fee} with {from}, and the deal now carries the status {status}.",
				"The transfer terms are recorded with status {status}, with the paperwork now moving toward registration.",
			],
			[
				"The transfer saga now stands at {stages} recorded stages, and the focus shifts to settling {player} into the squad at {to}.",
				"With the deal in place, supporters will look to the next squad list for confirmation that {player} is registered for {to}.",
				"The next step is registration and integration at {to} as the club plans around its new arrival.",
				"The club will now prepare its squad for the next fixture with the new arrival in place.",
			],
		],
		"shorts": [
			["The club confirmed the completed transfer in a short update."],
			["The terms of the move have been recorded as a completed deal."],
			["The signing is now part of the club's registered transfer record."],
		],
	},
	"bid": {
		"heads": [
			"{to} ENTER RACE FOR {player}",
			"{player} DRAWS {to} INTEREST",
			"{to} MAKE MOVE FOR {player}",
			"{player} LINKED WITH {to} SWITCH",
			"{to} STEP UP PURSUIT OF {player}",
		],
		"decks": [
			"{to} have opened the bidding for {player} as the race for the player gathers pace.",
			"{player} is attracting firm interest from {to} according to the latest transfer record.",
			"{to} have raised their offer for {player}, with the pursuit now at status {status}.",
			"The race for {player} has moved on, with {to} now at status {status}.",
		],
		"paras": [
			[
				"{to} have opened their pursuit of {player}, with the bidding now marked {status}.",
				"{to} are pushing for {player}, and the club's bid is currently recorded as {status}.",
				"{player} is at the centre of a transfer race involving {to}.",
			],
			[
				"The current offer from {to} stands at {bid} against an asking price of {ask}.",
				"{to} have made their position clear with a bid recorded at {bid} while {from} weigh up the offer.",
				"Talks between the clubs centre on a move worth {bid}, with the asking price set at {ask}.",
				"The bidding stands at {status} and the clubs remain in talks over the player.",
			],
			[
				"One more step in the race for {player} would bring the file to {stages} recorded stages.",
				"The next development will show whether {to} can turn their interest in {player} into a completed deal.",
				"Both the buying club and the selling club are still working toward an agreement.",
			],
		],
		"shorts": [
			["A fresh bid update has been added to the transfer record."],
			["The terms remain under discussion between the clubs."],
			["The next step is a decision on whether the move can be completed."],
		],
	},
	"withdrawn": {
		"heads": [
			"{to} WITHDRAW FROM {player} RACE",
			"{player} CHASE ENDS AS {to} WITHDRAW",
			"{to} END INTEREST IN {player}",
			"{to} PULL OUT OF {player} PURSUIT",
			"{player} BID WITHDRAWN BY {to}",
			"{to} STEP BACK FROM {player} DEAL",
		],
		"decks": [
			"{to} have withdrawn their bid for {player}, with the race now marked {status}.",
			"{to} have ended their pursuit of {player}, leaving the move at status {status}.",
			"The chase for {player} has cooled after {to} withdrew from the race.",
			"{to} are no longer pursuing {player}, with the transfer record now showing {status}.",
			"{to} have withdrawn from talks for {player}, with the move now listed as {status}.",
		],
		"paras": [
			[
				"{to} have withdrawn from the race for {player}, with the record now marked {status}.",
				"{to} have ended their pursuit of {player}, stepping back from the bidding.",
				"The chase for {player} is over for now after {to} pulled out of the race.",
			],
			[
				"The record shows the move at {status}, with {from} still holding the player.",
				"The bidding had stood at {bid} against an asking price of {ask}, with the record now marked {status}.",
				"Talks between the clubs are off for now, with the move recorded as {status}.",
				"The transfer file now stands at {status} between {from} and {to}.",
			],
			[
				"The saga now has {stages} recorded stages, and the move is off unless {to} return to the table.",
				"The next development will show whether {to} revive their interest in {player}.",
				"Both clubs remain at their current positions after the bid was withdrawn.",
			],
		],
		"shorts": [
			["The pursuit has been withdrawn and the transfer record updated."],
			["The buying club has stepped back from the negotiation."],
			["The next update will show whether the move is revived."],
		],
	},
	"fail": {
		"heads": [
			"{player} MOVE TO {to} BLOCKED",
			"{player} DEAL WITH {to} FALLS THROUGH",
			"{from} DENY {to} MOVE FOR {player}",
			"{player} TRANSFER HITS THE ROCKS",
			"{to} LEFT FRUSTRATED IN {player} CHASE",
		],
		"decks": [
			"The move taking {player} from {from} to {to} did not go through, with the reason recorded as {reason}.",
			"{to} have seen their pursuit of {player} halted by the move failing on {reason}.",
			"A transfer involving {player} and {to} has been blocked after {reason}.",
			"The proposed move for {player} has failed to clear the final checks.",
		],
		"paras": [
			[
				"The proposed move that would have taken {player} from {from} to {to} has failed to go through.",
				"{to} have been left frustrated after their approach for {player} failed to clear the transfer rules.",
				"A transfer involving {player} has been stopped before it could be completed.",
			],
			[
				"Records show the deal failed because of {reason}, leaving the transfer without a completed status.",
				"The blocking reason is recorded as {reason}, and the clubs must now decide their next step.",
				"The move did not clear the checks, with the plain reason recorded as {reason}.",
			],
			[
				"The saga now has {stages} recorded stages, and {player} remains with {from} for the time being.",
				"For now {player} stays where they are, and any revived move would need to satisfy the same rules.",
				"Attention turns to whether the clubs will return to the table with a fresh approach.",
			],
		],
		"shorts": [
			["The proposed transfer has failed to go through."],
			["The move did not clear the transfer rules."],
			["The player remains with the selling club for now."],
		],
	},
	"unregistered": {
		"heads": [
			"{player} SIGNS FOR {to} BUT REGISTRATION BLOCKED",
			"{to} SIGNING OF {player} HITS REGISTRATION BLOCK",
			"{player} JOINS {to} WITH REGISTRATION BLOCKED",
			"{to} WAIT ON REGISTRATION FOR {player}",
			"{player} REGISTRATION BLOCKED AFTER {to} MOVE",
			"{to} CONFIRM {player} SIGNING AWAITS REGISTRATION",
		],
		"decks": [
			"{player} has signed for {to}, but the registration was blocked after {reason}.",
			"{to} have signed {player}, with the registration on hold after {reason}.",
			"The signing of {player} by {to} hit a registration block after {reason}.",
			"{player} has completed the move to {to}, with the record now marked {status}.",
			"{to} have completed the signing of {player}, pending a resolution of the registration block.",
		],
		"paras": [
			[
				"{player} has signed for {to}, but the registration has been blocked, with the record now marked {status}.",
				"{to} have signed {player} from {from}, but the registration was blocked.",
				"{player} has completed the move to {to}, though the registration is still blocked.",
			],
			[
				"The registration was blocked after {reason}, leaving the signing awaiting clearance.",
				"The record shows the registration blocked, with the plain reason given as {reason}.",
				"The club's file notes the registration block after {reason}.",
			],
			[
				"The saga now has {stages} recorded stages, and the focus is on resolving the registration block for {player}.",
				"The signing stands, and {to} will now work to clear the registration issue.",
				"The next update will show whether the registration is cleared for {player}.",
				"The club will now look to resolve the registration before the next fixture.",
			],
		],
		"shorts": [
			["The signing was completed but the registration was blocked."],
			["The club's file now holds the registration block."],
			["The next step is to resolve the registration issue."],
		],
	},
	"other": {
		"heads": [
			"{club} CONFIRM LATEST TRANSFER UPDATE",
			"{player} AT CENTRE OF {club} UPDATE",
			"{club} MAKE SQUAD MOVE",
			"{club} TRANSFER RECORD UPDATED",
			"{club} FILE FRESH TRANSFER ENTRY",
		],
		"decks": [
			"{club} have confirmed the latest development in their transfer records, now marked {status}.",
			"The club's latest transfer update is recorded as {status} and is now part of the official record.",
			"{club} have made a fresh squad or club update, with the file now marked {status}.",
			"The latest entry from {club} is now recorded with status {status}.",
		],
		"paras": [
			[
				"{club} have recorded a new transfer update as {status}, with the details now held in the club's official file.",
				"The latest move from {club} is marked {status}, covering an action recorded as {detail}.",
				"{club} have added a fresh entry to their transfer records, and the item stands as {status}.",
			],
			[
				"The entry covers {player}, with the club's record showing the status {status}.",
				"Further details show the action as {detail}, and the file remains listed under {status}.",
				"The file was opened by {club} and now carries the status {status}.",
			],
			[
				"With {stages} recorded stages in this file, the next update will show how the club's plans develop.",
				"The club's squad and paperwork situation will be reviewed again when the next window update arrives.",
				"The record stands as the current position until a later update changes it.",
			],
		],
		"shorts": [
			["A fresh transfer record entry has been added."],
			["The club's file now carries the latest status."],
			["The record will be reviewed again after the next window update."],
		],
	},
}


static func family_of(kind: String) -> String:
	if DEAL_KINDS.has(kind):
		return "deal"
	if WITHDRAWN_KINDS.has(kind):
		return "withdrawn"
	if BID_KINDS.has(kind):
		return "bid"
	if UNREGISTERED_KINDS.has(kind):
		return "unregistered"
	if FAIL_KINDS.has(kind):
		return "fail"
	if OTHER_KINDS.has(kind):
		return "other"
	return "other"


static func slots(facts: Dictionary, kind: String, stage_count: int = 0) -> Dictionary:
	var fee := int(facts.get("fee", 0))
	var ask := int(facts.get("ask", 0))
	var bid := int(facts.get("bid", 0))
	return {
		"player": NewsCopyText.clean(facts.get("player_name", "")),
		"from": NewsCopyText.clean(facts.get("from_club_name", "")),
		"to": NewsCopyFacts.buyer(facts),
		"club": NewsCopyText.clean(facts.get("club_name", "")),
		"fee": MarketCurrency.format(fee) if fee > 0 else "",
		"ask": MarketCurrency.format(ask) if ask > 0 else "",
		"bid": MarketCurrency.format(bid) if bid > 0 else "",
		"reason": NewsCopyText.reason_for(facts, kind),
		"status": NewsCopyText.status_label(kind, facts.get("state", "")),
		"detail": NewsCopyText.detail_for(facts, kind),
		"stages": str(stage_count) if stage_count > 0 else "",
	}


static func compose(rng: RandomNumberGenerator, article: Dictionary, facts: Dictionary,
		stage_count: int = 0) -> Dictionary:
	var kind := NewsCopyText.clean(article.get("kind", "")).to_lower()
	var table: Dictionary = FAMILIES[family_of(kind)]
	var data := slots(facts, kind, stage_count)
	var headline := NewsCopyText.choose_headline(rng, table["heads"], data)
	var deck := NewsCopyText.choose_deck(rng, table["decks"], data)
	var body: Array = []
	var paras: Array = table["paras"]
	var shorts: Array = table["shorts"]
	for role in range(3):
		body.append(NewsCopyText.paragraph(rng, paras[role], shorts[role], GENERIC[role], data))
	return {"headline": headline, "deck": deck, "body": body}
